package discovery

import (
	"context"
	"net/netip"
	"strings"
	"sync"
	"time"
)

const (
	// MaxEnrichHostnameTargets caps per-scan rDNS/NBNS lookups so large subnets stay fast.
	MaxEnrichHostnameTargets = 64
	// MaxSSDPXMLFetches caps how many UPnP LOCATION URLs are fetched per scan enrichment pass.
	MaxSSDPXMLFetches = 16
)

// EnrichmentBudget defines bounded timeouts and concurrency for post-scan enrichment.
type EnrichmentBudget struct {
	TotalTimeout     time.Duration
	MulticastTimeout time.Duration
	RDNSTimeout      time.Duration
	NBNSTimeout      time.Duration
	XMLFetchTimeout  time.Duration
	HostnameWorkers  int
}

// EnrichmentBudgetForProfile maps scan rate profiles to strict, short enrichment budgets.
func EnrichmentBudgetForProfile(rateProfile string) EnrichmentBudget {
	switch strings.ToLower(strings.TrimSpace(rateProfile)) {
	case RateProfileFastLAN:
		return EnrichmentBudget{
			TotalTimeout:     5 * time.Second,
			MulticastTimeout: 2500 * time.Millisecond,
			RDNSTimeout:      500 * time.Millisecond,
			NBNSTimeout:      400 * time.Millisecond,
			XMLFetchTimeout:  1200 * time.Millisecond,
			HostnameWorkers:  16,
		}
	case RateProfileBalanced:
		return EnrichmentBudget{
			TotalTimeout:     4 * time.Second,
			MulticastTimeout: 2000 * time.Millisecond,
			RDNSTimeout:      500 * time.Millisecond,
			NBNSTimeout:      350 * time.Millisecond,
			XMLFetchTimeout:  1000 * time.Millisecond,
			HostnameWorkers:  12,
		}
	default: // gentle
		return EnrichmentBudget{
			TotalTimeout:     3 * time.Second,
			MulticastTimeout: 1800 * time.Millisecond,
			RDNSTimeout:      500 * time.Millisecond,
			NBNSTimeout:      350 * time.Millisecond,
			XMLFetchTimeout:  1000 * time.Millisecond,
			HostnameWorkers:  8,
		}
	}
}

// EnrichOptions configures a cancellable, bounded post-scan enrichment pass.
type EnrichOptions struct {
	InterfaceName  string
	RateProfile    string
	OnLinkPrefixes []netip.Prefix
	// Optional loopback overrides used exclusively by unit/simulator tests.
	SSDPTargetAddr       string
	ONVIFTargetAddr      string
	AllowLoopbackForTest bool
	SkipMDNS             bool
	SkipNBNS             bool
	SkipRDNS             bool
	// Optional pre-supplied mDNS entries for deterministic tests.
	MDNSEntries []MDNSServiceEntry
}

// EnrichResult captures non-fatal errors and counts from enrichment.
type EnrichResult struct {
	MDNSCount  int
	SSDPCount  int
	ONVIFCount int
	Errors     []string
}

// EnrichHosts runs bounded, parallel, ctx-cancellable hostname (rDNS + NBNS) and
// multicast (mDNS, SSDP+XML, ONVIF WS-Discovery) enrichment on discovered hosts.
// Failures are non-fatal and returned in EnrichResult.Errors.
func EnrichHosts(ctx context.Context, hosts []DiscoveredHost, opts EnrichOptions) EnrichResult {
	var res EnrichResult
	if len(hosts) == 0 || ctx.Err() != nil {
		return res
	}
	budget := EnrichmentBudgetForProfile(opts.RateProfile)
	enrichCtx, cancel := context.WithTimeout(ctx, budget.TotalTimeout)
	defer cancel()

	var (
		mu         sync.Mutex
		mdnsList   []MDNSServiceEntry
		ssdpList   []SSDPAnnouncement
		ssdpDescs  = make(map[string]SSDPDeviceDescription)
		onvifList  []ONVIFProbeMatch
		wg         sync.WaitGroup
	)

	// 1. mDNS browse (uses brutella/dnssd filtered by InterfaceName).
	if len(opts.MDNSEntries) > 0 {
		mdnsList = opts.MDNSEntries
	} else if !opts.SkipMDNS {
		wg.Add(1)
		go func() {
			defer wg.Done()
			found, err := BrowseMDNS(enrichCtx, opts.InterfaceName, nil, budget.MulticastTimeout)
			mu.Lock()
			if err != nil {
				res.Errors = append(res.Errors, "mdns: "+err.Error())
			}
			mdnsList = found
			mu.Unlock()
		}()
	}

	// 2. SSDP M-SEARCH + SSRF-safe UPnP XML fetch.
	wg.Add(1)
	go func() {
		defer wg.Done()
		found, err := DiscoverSSDP(enrichCtx, opts.InterfaceName, budget.MulticastTimeout, opts.SSDPTargetAddr)
		if err != nil {
			mu.Lock()
			res.Errors = append(res.Errors, "ssdp: "+err.Error())
			mu.Unlock()
			return
		}
		policy := SSRFPolicy{
			AllowedOnLinkPrefixes: opts.OnLinkPrefixes,
			AllowLoopbackForTest:  opts.AllowLoopbackForTest,
			Timeout:               budget.XMLFetchTimeout,
		}
		fetched := 0
		localDescs := make(map[string]SSDPDeviceDescription)
		for _, ann := range found {
			if enrichCtx.Err() != nil || fetched >= MaxSSDPXMLFetches {
				break
			}
			if ann.Location == "" {
				continue
			}
			if _, ok := localDescs[ann.Location]; ok {
				continue
			}
			if _, vErr := policy.ValidateDiscoveryURL(ann.Location); vErr != nil {
				continue
			}
			fetched++
			body, fErr := FetchDiscoveryXML(enrichCtx, policy, ann.Location)
			if fErr != nil {
				continue
			}
			desc, pErr := ParseSSDPDeviceXML(body)
			if pErr != nil {
				continue
			}
			localDescs[ann.Location] = desc
		}
		mu.Lock()
		ssdpList = found
		for k, v := range localDescs {
			ssdpDescs[k] = v
		}
		mu.Unlock()
	}()

	// 3. ONVIF WS-Discovery (UDP 3702).
	wg.Add(1)
	go func() {
		defer wg.Done()
		found, err := DiscoverONVIF(enrichCtx, opts.InterfaceName, budget.MulticastTimeout, opts.ONVIFTargetAddr)
		mu.Lock()
		if err != nil {
			res.Errors = append(res.Errors, "onvif: "+err.Error())
		}
		onvifList = found
		mu.Unlock()
	}()

	// 4. Bounded parallel rDNS (PTR) + NetBIOS (NBNS UDP 137) hostname resolution.
	if !opts.SkipRDNS || !opts.SkipNBNS {
		wg.Add(1)
		go func() {
			defer wg.Done()
			limit := len(hosts)
			if limit > MaxEnrichHostnameTargets {
				limit = MaxEnrichHostnameTargets
			}
			sem := make(chan struct{}, budget.HostnameWorkers)
			var hwg sync.WaitGroup
			for i := 0; i < limit; i++ {
				if enrichCtx.Err() != nil {
					break
				}
				if hosts[i].Family != "ipv4" || (hosts[i].Hostname != nil && *hosts[i].Hostname != "") {
					continue
				}
				hwg.Add(1)
				sem <- struct{}{}
				go func(idx int, ip string) {
					defer hwg.Done()
					defer func() { <-sem }()
					if enrichCtx.Err() != nil {
						return
					}
					var name string
					if !opts.SkipRDNS {
						name = ResolveHostnamePTR(enrichCtx, ip, budget.RDNSTimeout)
					}
					if name == "" && !opts.SkipNBNS && enrichCtx.Err() == nil {
						name = QueryNBNS(enrichCtx, ip, budget.NBNSTimeout)
					}
					if name != "" {
						mu.Lock()
						nCopy := name
						hosts[idx].Hostname = &nCopy
						mu.Unlock()
					}
				}(i, hosts[i].IP)
			}
			hwg.Wait()
		}()
	}

	wg.Wait()

	res.MDNSCount = len(mdnsList)
	res.SSDPCount = len(ssdpList)
	res.ONVIFCount = len(onvifList)

	idxByIP := make(map[string]int, len(hosts))
	for i := range hosts {
		idxByIP[hosts[i].IP] = i
	}

	// Merge mDNS entries into matching hosts.
	for _, entry := range mdnsList {
		ips := append(append([]string(nil), entry.IPv4...), entry.IPv6...)
		for _, ip := range ips {
			idx, ok := idxByIP[ip]
			if !ok {
				continue
			}
			h := &hosts[idx]
			if h.MDNSName == nil && strings.TrimSpace(entry.Name) != "" {
				n := strings.TrimSpace(entry.Name)
				h.MDNSName = &n
			}
			if h.Hostname == nil && strings.TrimSpace(entry.Host) != "" {
				hn := strings.TrimSuffix(strings.TrimSpace(entry.Host), ".")
				if hn != "" {
					h.Hostname = &hn
				}
			}
			if entry.Type != "" {
				h.MDNSServices = appendUniqueString(h.MDNSServices, entry.Type)
			}
			if entry.Port >= 1 && entry.Port <= 65535 {
				var namePtr *string
				if strings.TrimSpace(entry.Name) != "" {
					n := strings.TrimSpace(entry.Name)
					namePtr = &n
				}
				h.Services = appendUniqueService(h.Services, ServiceInfo{
					Protocol:    "mdns",
					ServiceType: entry.Type,
					Port:        entry.Port,
					Name:        namePtr,
				})
			}
		}
	}

	// Merge SSDP announcements + parsed UPnP XML descriptions into matching hosts.
	for _, ann := range ssdpList {
		idx, ok := idxByIP[ann.FromIP]
		if !ok {
			continue
		}
		h := &hosts[idx]
		// Only populate MAC from SSDP UDN when host has no MAC yet AND ExtractSSDPUDNMAC accepted it
		// (already rejects random UUID v4, multicast bit, and LAA bit).
		if (h.MAC == nil || *h.MAC == "") && ann.ExtractedMAC != "" {
			m := ann.ExtractedMAC
			s := "ssdp"
			h.MAC = &m
			h.MACSource = &s
		}
		if h.SSDPUDN == nil && strings.HasPrefix(strings.ToLower(ann.USN), "uuid:") {
			udn := ann.USN
			if cut := strings.Index(udn, "::"); cut > 0 {
				udn = strings.TrimSpace(udn[:cut])
			}
			if udn != "" {
				h.SSDPUDN = &udn
			}
		}
		var friendlyName string
		var declaredParts []string
		if desc, hasDesc := ssdpDescs[ann.Location]; hasDesc {
			if desc.FriendlyName != "" {
				friendlyName = desc.FriendlyName
				if h.SSDPFriendlyName == nil {
					fn := desc.FriendlyName
					h.SSDPFriendlyName = &fn
				}
			}
			if h.SSDPUDN == nil && desc.UDN != "" {
				u := desc.UDN
				h.SSDPUDN = &u
			}
			for _, part := range []string{desc.Manufacturer, desc.ModelName, desc.ModelDescription, desc.DeviceType} {
				if part != "" {
					declaredParts = append(declaredParts, part)
				}
			}
		}
		if len(declaredParts) > 0 {
			joined := strings.Join(declaredParts, " ")
			if h.SSDPDeclaredText == nil {
				h.SSDPDeclaredText = &joined
			} else if !strings.Contains(*h.SSDPDeclaredText, joined) {
				merged := *h.SSDPDeclaredText + " " + joined
				h.SSDPDeclaredText = &merged
			}
		}
		if ann.ST != "" {
			var namePtr *string
			if friendlyName != "" {
				n := friendlyName
				namePtr = &n
			}
			h.Services = appendUniqueService(h.Services, ServiceInfo{
				Protocol:    "ssdp",
				ServiceType: ann.ST,
				Port:        1900,
				Name:        namePtr,
			})
		}
	}

	// Merge ONVIF WS-Discovery matches into matching hosts.
	for _, pm := range onvifList {
		idx, ok := idxByIP[pm.FromIP]
		if !ok {
			continue
		}
		h := &hosts[idx]
		h.ONVIFProbeMatch = true
		for _, sc := range pm.Scopes {
			h.ONVIFScopes = appendUniqueString(h.ONVIFScopes, sc)
			if h.ONVIFModel == nil && strings.HasPrefix(strings.ToLower(sc), "onvif://www.onvif.org/name/") {
				model := strings.TrimSpace(sc[len("onvif://www.onvif.org/name/"):])
				if model != "" {
					h.ONVIFModel = &model
				}
			}
		}
		svcType := pm.Types
		if svcType == "" {
			svcType = "onvif:NetworkVideoTransmitter"
		}
		h.Services = appendUniqueService(h.Services, ServiceInfo{
			Protocol:    "onvif_ws_discovery",
			ServiceType: svcType,
			Port:        3702,
			Name:        h.ONVIFModel,
		})
	}

	return res
}

// CategoryInput holds evidence used for deterministic device category classification.
type CategoryInput struct {
	IsGateway       bool
	Vendor          string
	Hostname        string
	MDNSName        string
	MDNSServices    []string
	SSDPText        string
	ONVIFProbeMatch bool
	ONVIFScopes     []string
	OpenPorts       []int
}

// InferDeviceCategory maps verified discovery metadata strictly onto OpenAPI 3.1
// DeviceClassification.category enum values without fabricating certainty.
func InferDeviceCategory(in CategoryInput) string {
	if in.IsGateway {
		return "router_gateway"
	}
	hasCamPort := false
	for _, p := range in.OpenPorts {
		if p == 554 || p == 8554 || p == 37777 || p == 34567 {
			hasCamPort = true
			break
		}
	}
	combined := strings.ToLower(strings.Join([]string{
		in.Vendor, in.Hostname, in.MDNSName, in.SSDPText,
		strings.Join(in.MDNSServices, " "),
		strings.Join(in.ONVIFScopes, " "),
	}, " "))

	if in.ONVIFProbeMatch {
		return "network_camera"
	}
	camVendors := []string{"hikvision", "dahua", "reolink", "axis", "ezviz", "wyze", "tapo", "amcrest", "hanwha", "uniview", "foscam"}
	camKeywords := []string{"ipc-", "ip camera", "network camera", "nvr", "dvr", "_axis-video."}
	isCamVendor := containsAny(combined, camVendors)
	isCamDeclared := containsAny(combined, camKeywords)
	if (isCamVendor || isCamDeclared) && hasCamPort {
		return "network_camera"
	}
	if containsAny(strings.ToLower(in.Vendor), []string{"espressif", "tuya", "beken"}) {
		return "generic_iot_soc"
	}
	mediaHints := []string{"_airplay.", "_googlecast.", "_raop.", "_spotify-connect.", "apple tv", "chromecast", "smart tv", "roku", "sonos", "vlc", "gstreamer", "kodi", "plex"}
	if containsAny(combined, mediaHints) {
		return "media_device"
	}
	phoneHints := []string{"iphone", "ipad", "android", "pixel-", "galaxy-", "xiaomi", "oneplus", "redmi"}
	if containsAny(combined, phoneHints) {
		return "phone"
	}
	computerHints := []string{"macbook", "imac", "thinkpad", "desktop-", "laptop-", "dell", "lenovo", "intel corporate", "hewlett", "microsoft", "surface"}
	if containsAny(combined, computerHints) {
		return "computer"
	}
	return "unknown"
}

func containsAny(haystack string, needles []string) bool {
	for _, n := range needles {
		if n != "" && strings.Contains(haystack, n) {
			return true
		}
	}
	return false
}

func appendUniqueString(list []string, val string) []string {
	for _, existing := range list {
		if strings.EqualFold(existing, val) {
			return list
		}
	}
	return append(list, val)
}

func appendUniqueService(list []ServiceInfo, svc ServiceInfo) []ServiceInfo {
	for _, existing := range list {
		if existing.Protocol == svc.Protocol && existing.ServiceType == svc.ServiceType && existing.Port == svc.Port {
			return list
		}
	}
	return append(list, svc)
}
