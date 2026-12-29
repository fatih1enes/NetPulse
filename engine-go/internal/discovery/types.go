package discovery

import (
	"crypto/rand"
	"errors"
	"net/netip"
	"strings"
	"sync"
)

var (
	ssidHMACKeyMu     sync.RWMutex
	ssidHMACKey       []byte
	ephemeralKeyOnce  sync.Once
	ephemeralHMACKey  []byte
)

// SetSSIDHMACKey installs the per-installation 32-byte random key loaded from local SQLite
// meta table. Historical profiles hashed under the pre-v1.0 static key remain intact as past rows.
func SetSSIDHMACKey(key []byte) {
	ssidHMACKeyMu.Lock()
	defer ssidHMACKeyMu.Unlock()
	if len(key) == 0 {
		ssidHMACKey = nil
		return
	}
	cp := make([]byte, len(key))
	copy(cp, key)
	ssidHMACKey = cp
}

// EffectiveSSIDHMACKey returns the installed per-installation 32-byte key, or a per-process
// cryptographically random fallback when invoked via standalone CLI without a SQLite DB.
func EffectiveSSIDHMACKey() []byte {
	ssidHMACKeyMu.RLock()
	if len(ssidHMACKey) >= 32 {
		cp := make([]byte, len(ssidHMACKey))
		copy(cp, ssidHMACKey)
		ssidHMACKeyMu.RUnlock()
		return cp
	}
	ssidHMACKeyMu.RUnlock()

	ephemeralKeyOnce.Do(func() {
		buf := make([]byte, 32)
		_, _ = rand.Read(buf)
		ephemeralHMACKey = buf
	})
	cp := make([]byte, len(ephemeralHMACKey))
	copy(cp, ephemeralHMACKey)
	return cp
}

const (
	// DefaultSendARPWorkers stays strictly within the spec's 16-32 cap.
	DefaultSendARPWorkers = 24
	// MaxSafeSampleTargets caps active probes on shared subnets larger than /24.
	MaxSafeSampleTargets = 16
	// MaxAutoSweepPrefixBits forbids unapproved active sweeps larger than /24.
	MaxAutoSweepPrefixBits = 24

	// IfType constants from Windows IPHLPAPI / IANA.
	IfTypeEthernet   = 6
	IfTypeLoopback   = 24
	IfTypeIEEE80211 = 71
	IfOperStatusUp   = 1
)

// ErrExplicitApprovalRequired is returned when an IPv4 subnet is larger than /24.
var ErrExplicitApprovalRequired = errors.New("subnet is larger than /24; explicit approval required for full sweep")

// PrefixInfo represents an assigned on-link IPv4/IPv6 prefix on an interface.
type PrefixInfo struct {
	IP           string `json:"ip"`
	PrefixLength uint8  `json:"prefix_length"`
	Scope        string `json:"scope"` // on_link, link_local, ula, global
	Family       string `json:"family"`
}

// AdapterInfo describes a network interface and why it was selected or excluded.
type AdapterInfo struct {
	Name            string       `json:"name"`
	Description     string       `json:"description"`
	FriendlyName    string       `json:"friendly_name"`
	GUID            string       `json:"guid"`
	DNSSuffix       string       `json:"dns_suffix"`
	IfIndex         uint32       `json:"if_index"`
	IfType          uint32       `json:"if_type"`
	OperUp          bool         `json:"oper_up"`
	ConnectionType  string       `json:"connection_type"` // wifi, ethernet, unknown
	MAC             string       `json:"mac,omitempty"`
	Prefixes        []PrefixInfo `json:"prefixes"`
	Gateways        []string     `json:"gateways"`
	Excluded        bool         `json:"excluded"`
	ExclusionReason string       `json:"exclusion_reason,omitempty"`
}

// ServiceInfo describes a discovered LAN service attached to a host observation.
type ServiceInfo struct {
	Protocol    string  `json:"protocol"` // mdns, ssdp, onvif_ws_discovery, rtsp, http
	ServiceType string  `json:"service_type"`
	Port        int     `json:"port"`
	Name        *string `json:"name,omitempty"`
}

// OpenPortInfo describes a verified open port attached to a host observation.
type OpenPortInfo struct {
	Port        int     `json:"port"`
	Transport   string  `json:"transport"` // tcp, udp
	ServiceHint *string `json:"service_hint,omitempty"`
	Banner      *string `json:"banner,omitempty"`
}

// DiscoveredHost represents a single real discovered neighbor or responsive host.
type DiscoveredHost struct {
	IP               string         `json:"ip"`
	Family           string         `json:"family"`
	Scope            string         `json:"scope"`
	InterfaceIndex   uint32         `json:"interface_index"`
	MAC              *string        `json:"mac"`
	MACSource        *string        `json:"mac_source"`
	Source           string         `json:"source"` // icmp_echo, tcp_probe, arp_neighbor, ndp_neighbor, gateway
	RTTMs            *float64       `json:"rtt_ms"`
	Responded        bool           `json:"responded"`
	IsGateway        bool           `json:"is_gateway"`
	Hostname         *string        `json:"hostname,omitempty"`
	MDNSName         *string        `json:"mdns_name,omitempty"`
	MDNSServices     []string       `json:"mdns_services,omitempty"`
	SSDPFriendlyName *string        `json:"ssdp_friendly_name,omitempty"`
	SSDPDeclaredText *string        `json:"ssdp_declared_text,omitempty"`
	SSDPUDN          *string        `json:"ssdp_udn,omitempty"`
	ONVIFModel       *string        `json:"onvif_model,omitempty"`
	ONVIFProbeMatch  bool           `json:"onvif_probe_match,omitempty"`
	ONVIFScopes      []string       `json:"onvif_scopes,omitempty"`
	Services         []ServiceInfo  `json:"services,omitempty"`
	OpenPorts        []OpenPortInfo `json:"open_ports,omitempty"`
}

// WlanAccessReport captures Windows 24H2+ passive WLAN permission status (S-04).
type WlanAccessReport struct {
	OSVersion             string  `json:"os_version"`
	WifiSSIDAccess        string  `json:"wifi_ssid_access"` // granted, denied, not_required
	HasWifiInterface      bool    `json:"has_wifi_interface"`
	InterfaceDescription  string  `json:"interface_description,omitempty"`
	Connected             bool    `json:"connected"`
	SSIDPresent           bool    `json:"ssid_present"`
	BSSIDPresent          bool    `json:"bssid_present"`
	SignalQuality         *uint32 `json:"signal_quality"`
	QueryInterfaceCode    uint32  `json:"query_interface_code"`
	AvailableNetworksCode uint32  `json:"available_networks_code"`
	AvailableNetworkCount uint32  `json:"available_network_count"`
	BssListCode           uint32  `json:"bss_list_code"`
	BssEntryCount         uint32  `json:"bss_entry_count"`
	LocationFallbackNote  string  `json:"location_fallback_note,omitempty"`
}

// NetworkIdentityInputs holds privacy-preserving inputs used to derive network_id.
type NetworkIdentityInputs struct {
	ConnectionType     string  `json:"connection_type"`
	WifiSSIDAccess     string  `json:"wifi_ssid_access"`
	SSIDHMAC           *string `json:"ssid_hmac"`
	InterfaceGUID      *string `json:"interface_guid"`
	DNSSuffix          *string `json:"dns_suffix"`
	Subnet             *string `json:"subnet"`
	GatewayIP          *string `json:"gateway_ip"`
	GatewayIPv6        *string `json:"gateway_ipv6"`
	IdentityConfidence string  `json:"identity_confidence"` // high, low
}

// BasicScanReport is the structured JSON output of `netpulse-engine scan-basic`.
type BasicScanReport struct {
	Platform                 string                `json:"platform"`
	OSVersion                string                `json:"os_version"`
	ActiveAdapters           []AdapterInfo         `json:"active_adapters"`
	ExcludedAdapters         []AdapterInfo         `json:"excluded_adapters"`
	WlanAccess               WlanAccessReport      `json:"wlan_access"`
	NetworkIdentity          NetworkIdentityInputs `json:"network_identity"`
	LargeSubnetGuardActive        bool                  `json:"large_subnet_guard_active"`
	ExplicitApprovalRequired      bool                  `json:"explicit_approval_required"`
	ScanMode                      string                `json:"scan_mode,omitempty"`
	RateProfile                   string                `json:"rate_profile,omitempty"`
	Stage                         string                `json:"stage,omitempty"`
	BlocksCompleted               int                   `json:"blocks_completed,omitempty"`
	BlocksTotal                   int                   `json:"blocks_total,omitempty"`
	HostsProcessed                int                   `json:"hosts_processed,omitempty"`
	HostsTotalEstimate            int                   `json:"hosts_total_estimate,omitempty"`
	Cancelled                     bool                  `json:"cancelled,omitempty"`
	ProbeTargetsSampled           int                   `json:"probe_targets_sampled"`
	// ProbedTargets lists the IPv4 addresses actively probed in this run. Only these can be
	// judged missing; it is internal and never serialized.
	ProbedTargets []netip.Addr `json:"-"`
	SendARPWorkers           int                   `json:"sendarp_workers"`
	SendARPFallbackAttempts  int                   `json:"sendarp_fallback_attempts"`
	IPv4NeighborsRead             int                   `json:"ipv4_neighbors_read"`
	IPv6NeighborsRead             int                   `json:"ipv6_neighbors_read"`
	FilteredMulticastBroadcast    int                   `json:"filtered_multicast_broadcast"`
	FilteredIncompleteUnreachable int                   `json:"filtered_incomplete_unreachable"`
	FilteredOfflink               int                   `json:"filtered_offlink"`
	Hosts                         []DiscoveredHost      `json:"hosts"`
	NoSyntheticDevices       bool                  `json:"no_synthetic_devices"`
	ScanContinuedAfterDenied bool                  `json:"scan_continued_after_denied"`
	DurationMs               int64                 `json:"duration_ms"`
}

// CapabilitiesReport describes real v1.0 platform discovery capabilities.
type CapabilitiesReport struct {
	Engine                string `json:"engine"`
	PlatformVersion       string `json:"platform_version"`
	LocalNetworkAccess    string `json:"local_network_access"`
	WifiSSIDAccess        string `json:"wifi_ssid_access"`
	HasWifiInterface      bool   `json:"has_wifi_interface"`
	MacDiscovery          bool   `json:"mac_discovery"`
	MDNS                  bool   `json:"mdns"`
	SSDP                  bool   `json:"ssdp"`
	ONVIFDiscovery        bool   `json:"onvif_discovery"`
	RawARP                bool   `json:"raw_arp"`
	PassiveARPMonitor     bool   `json:"passive_arp_monitor"`
	NeighborTableMonitor  bool   `json:"neighbor_table_monitor"`
	TCPScan               bool   `json:"tcp_scan"`
	ICMPProbe             bool   `json:"icmp_probe"`
	ICMPViaSystemPing     bool   `json:"icmp_via_system_ping"`
	TracerouteMode        string `json:"traceroute_mode"`
	WOLAvailable          bool   `json:"wol_available"`
	WifiConnectedLinkInfo bool   `json:"wifi_connected_link_info"`
	WifiNearbyChannelScan bool   `json:"wifi_nearby_channel_scan"`
}

// ScanOptions configures a read-only LAN discovery pass.
type ScanOptions struct {
	ScanID                 string
	SendARPWorkers         int
	AllowSampleCap         bool // Legacy alias for ExplicitApproval on > /24 subnets.
	MaxSampleTarget        int
	ScanMode               string // passive_only, own_24, sample, full, custom_cidr
	RateProfile            string // gentle, balanced, fast_lan
	TargetCIDR             string
	ExplicitApproval       bool
	ExplicitExternalTarget bool
	HighRiskConfirmed      bool
	OnProgress             ProgressCallback
}

// ClassifyIPv6Scope maps an IPv6 address to contract scope labels.
func ClassifyAddressScope(addr netip.Addr) string {
	if addr.Is4() {
		return "on_link"
	}
	if addr.IsLinkLocalUnicast() {
		return "link_local"
	}
	ulaPrefix := netip.MustParsePrefix("fc00::/7")
	if ulaPrefix.Contains(addr) {
		return "ula"
	}
	return "global"
}

// FilterAdapters classifies active physical adapters vs excluded virtual/loopback/down interfaces.
func FilterAdapters(adapters []AdapterInfo) (active []AdapterInfo, excluded []AdapterInfo) {
	for _, a := range adapters {
		reason := adapterExclusionReason(a)
		if reason != "" {
			a.Excluded = true
			a.ExclusionReason = reason
			excluded = append(excluded, a)
			continue
		}
		a.Excluded = false
		a.ExclusionReason = ""
		active = append(active, a)
	}
	return active, excluded
}

func adapterExclusionReason(a AdapterInfo) string {
	if a.IfType == IfTypeLoopback || strings.Contains(strings.ToLower(a.FriendlyName), "loopback") {
		return "loopback"
	}
	if !a.OperUp {
		return "oper_down"
	}
	combined := strings.ToLower(a.FriendlyName + " " + a.Description + " " + a.Name)
	virtualMatchers := []struct {
		needle string
		reason string
	}{
		{"wsl", "virtual_wsl"},
		{"hyper-v", "virtual_hyperv"},
		{"vethernet", "virtual_hyperv"},
		{"docker", "virtual_docker"},
		{"wireguard", "virtual_vpn"},
		{"wintun", "virtual_vpn"},
		{"openvpn", "virtual_vpn"},
		{"tap-windows", "virtual_vpn"},
		{"nordlynx", "virtual_vpn"},
		{"cloudflare warp", "virtual_vpn"},
		{"tailscale", "virtual_vpn"},
		{"vpn", "virtual_vpn"},
		{"vmware", "virtual_vmware"},
		{"virtualbox", "virtual_virtualbox"},
		{"bluetooth", "bluetooth_pan"},
		{"teredo", "virtual_tunnel"},
		{"isatap", "virtual_tunnel"},
	}
	for _, m := range virtualMatchers {
		if strings.Contains(combined, m.needle) {
			return m.reason
		}
	}
	hasOnLinkIP := false
	for _, p := range a.Prefixes {
		if addr, err := netip.ParseAddr(p.IP); err == nil && !addr.IsLoopback() && !addr.IsUnspecified() {
			hasOnLinkIP = true
			break
		}
	}
	if !hasOnLinkIP {
		return "no_on_link_address"
	}
	return ""
}

// ComputeIPv4Targets enforces the /24 auto-sweep guard.
// For prefixLen >= 24, returns all usable host IPs in the subnet.
// For prefixLen < 24, returns ErrExplicitApprovalRequired and, when sampleCap > 0,
// returns a bounded rate-limited sample around the host IP (at most sampleCap).
func ComputeIPv4Targets(hostIP netip.Addr, prefixLen uint8, sampleCap int) ([]netip.Addr, error) {
	if !hostIP.Is4() {
		return nil, errors.New("IPv4 address required")
	}
	if prefixLen >= MaxAutoSweepPrefixBits {
		prefix := netip.PrefixFrom(hostIP, int(prefixLen)).Masked()
		if prefixLen >= 31 {
			return []netip.Addr{hostIP}, nil
		}
		var out []netip.Addr
		for cur := prefix.Addr().Next(); prefix.Contains(cur); cur = cur.Next() {
			if cur.Next() == cur || !prefix.Contains(cur.Next()) {
				// Skip broadcast address on <= /30 subnets.
				break
			}
			if cur == hostIP {
				continue
			}
			out = append(out, cur)
		}
		return out, nil
	}

	// Large subnet (> /24): NEVER sweep the full subnet automatically.
	var sample []netip.Addr
	if sampleCap > 0 {
		if sampleCap > MaxSafeSampleTargets {
			sampleCap = MaxSafeSampleTargets
		}
		prefix := netip.PrefixFrom(hostIP, int(prefixLen)).Masked()
		// Probe only a tiny deterministic /24-adjacent window around hostIP.
		down, up := hostIP.Prev(), hostIP.Next()
		for len(sample) < sampleCap && (prefix.Contains(down) || prefix.Contains(up)) {
			if prefix.Contains(up) && up != hostIP {
				sample = append(sample, up)
				up = up.Next()
			}
			if len(sample) < sampleCap && prefix.Contains(down) && down != hostIP {
				sample = append(sample, down)
				down = down.Prev()
			}
		}
	}
	return sample, ErrExplicitApprovalRequired
}

// MergeNeighborWithProbe preserves `arp_neighbor` records even when ICMP/TCP time out.
func MergeNeighborWithProbe(neighborHost DiscoveredHost, icmpOK bool, rttMs float64, openPorts []OpenPortInfo) DiscoveredHost {
	neighborHost.OpenPorts = openPorts
	if icmpOK {
		r := rttMs
		neighborHost.RTTMs = &r
		neighborHost.Responded = true
		neighborHost.Source = "icmp_echo"
		return neighborHost
	}
	if len(openPorts) > 0 {
		neighborHost.Responded = true
		neighborHost.Source = "tcp_probe"
		return neighborHost
	}
	// Timeout MUST NOT drop the ARP neighbor record.
	neighborHost.Responded = false
	neighborHost.Source = "arp_neighbor"
	return neighborHost
}

// ClassifyWifiSSIDAccess maps passive wlanapi return codes to contract access flags.
// ERROR_ACCESS_DENIED (5) yields "denied" without aborting LAN discovery.
func ClassifyWifiSSIDAccess(connType string, hasWifiInterface bool, queryCode, availCode, bssCode uint32) (access string, note string) {
	const errAccessDenied = 5
	if connType == "ethernet" || !hasWifiInterface {
		return "not_required", ""
	}
	if queryCode == errAccessDenied || availCode == errAccessDenied || bssCode == errAccessDenied {
		return "denied", "ERROR_ACCESS_DENIED on wlanapi (Windows 11 24H2+ location consent); LAN scan continues using adapter/neighbor APIs."
	}
	if queryCode == 0 {
		return "granted", ""
	}
	return "not_required", ""
}
