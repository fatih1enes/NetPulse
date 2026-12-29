//go:build windows

package discovery

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"net"
	"net/netip"
	"sort"
	"strconv"
	"sync"
	"sync/atomic"
	"time"

	win "netpulse/engine/internal/adapters/windows"
)

const (
	probeTimeoutICMPv6 = 300 * time.Millisecond
	progressThrottle   = 150 * time.Millisecond
)

var (
	sendARPPoolOnce sync.Once
	sendARPSem      chan struct{}
)

func getSendARPSemaphore(workers int) chan struct{} {
	if workers < 16 {
		workers = 16
	}
	if workers > 32 {
		workers = 32
	}
	sendARPPoolOnce.Do(func() {
		sendARPSem = make(chan struct{}, workers)
	})
	return sendARPSem
}

// ValidateScanOptions passively validates scan parameters and guardrails
// against the active adapter without sending any active probes.
func ValidateScanOptions(opts ScanOptions) error {
	primary, _ := loadPrimaryAdapterPassive()
	var primaryIPv4 netip.Addr
	var primaryPrefixLen uint8
	var onLinkPrefixes []netip.Prefix
	if primary != nil {
		for _, p := range primary.Prefixes {
			addr, err := netip.ParseAddr(p.IP)
			if err != nil || !addr.Is4() {
				continue
			}
			pref := netip.PrefixFrom(addr, int(p.PrefixLength)).Masked()
			onLinkPrefixes = append(onLinkPrefixes, pref)
			if !primaryIPv4.IsValid() {
				primaryIPv4 = addr
				primaryPrefixLen = p.PrefixLength
			}
		}
	}
	_, err := BuildScanPlan(primaryIPv4, primaryPrefixLen, onLinkPrefixes, opts)
	return err
}

// RunBasicScan performs a read-only Windows IPv4/IPv6 + passive WLAN discovery pass.
// It NEVER triggers WlanScan, NEVER opens multicast listeners, and NEVER scans ff02::1 or /64.
func RunBasicScan(opts ScanOptions) (BasicScanReport, error) {
	return RunBasicScanContext(context.Background(), opts)
}

// RunBasicScanContext performs a cancellable read-only Windows IPv4/IPv6 + passive WLAN discovery pass.
// When opts.AllowSampleCap is false and a subnet is larger than /24, it returns ErrExplicitApprovalRequired
// before issuing any active probes.
func RunBasicScanContext(ctx context.Context, opts ScanOptions) (BasicScanReport, error) {
	if err := ctx.Err(); err != nil {
		return BasicScanReport{}, err
	}
	started := time.Now()
	osVer := win.GetWindowsVersion()

	workers := opts.SendARPWorkers
	if workers < 16 || workers > 32 {
		workers = DefaultSendARPWorkers
	}

	rawAdapters, err := win.EnumAdaptersSafe()
	if err != nil {
		return BasicScanReport{}, fmt.Errorf("GetAdaptersAddresses: %w", err)
	}

	all := make([]AdapterInfo, 0, len(rawAdapters))
	for _, ra := range rawAdapters {
		connType := "unknown"
		switch ra.IfType {
		case IfTypeIEEE80211:
			connType = "wifi"
		case IfTypeEthernet:
			connType = "ethernet"
		}
		prefixes := make([]PrefixInfo, 0, len(ra.Addresses))
		for _, a := range ra.Addresses {
			fam := "ipv4"
			if a.IP.Is6() {
				fam = "ipv6"
			}
			prefixes = append(prefixes, PrefixInfo{
				IP:           a.IP.String(),
				PrefixLength: a.PrefixLength,
				Scope:        ClassifyAddressScope(a.IP),
				Family:       fam,
			})
		}
		gws := make([]string, 0, len(ra.Gateways))
		for _, gw := range ra.Gateways {
			gws = append(gws, gw.String())
		}
		all = append(all, AdapterInfo{
			Name:           ra.Name,
			Description:    ra.Description,
			FriendlyName:   ra.Friendly,
			GUID:           ra.GUID,
			DNSSuffix:      ra.DNSSuffix,
			IfIndex:        ra.IfIndex,
			IfType:         ra.IfType,
			OperUp:         ra.OperStatus == IfOperStatusUp,
			ConnectionType: connType,
			MAC:            ra.MAC,
			Prefixes:       prefixes,
			Gateways:       gws,
		})
	}

	active, excluded := FilterAdapters(all)
	primary := pickPrimaryAdapter(active)

	// Passive WLAN probe (S-04). ERROR_ACCESS_DENIED MUST NOT stop LAN scanning.
	wlanReport, rawSSID := probeWlanAccess(osVer, primary)
	netIDInputs := buildNetworkIdentityInputs(primary, wlanReport, rawSSID)

	// Collect on-link IPv4 prefixes and primary IPv4 address.
	var primaryIPv4 netip.Addr
	var primaryPrefixLen uint8
	var onLinkPrefixes []netip.Prefix
	gatewaySet := make(map[string]bool)

	if primary != nil {
		for _, gwStr := range primary.Gateways {
			if gw, err := netip.ParseAddr(gwStr); err == nil {
				gatewaySet[gw.String()] = true
			}
		}
		for _, p := range primary.Prefixes {
			addr, err := netip.ParseAddr(p.IP)
			if err != nil || !addr.Is4() {
				continue
			}
			pref := netip.PrefixFrom(addr, int(p.PrefixLength)).Masked()
			onLinkPrefixes = append(onLinkPrefixes, pref)
			if !primaryIPv4.IsValid() {
				primaryIPv4 = addr
				primaryPrefixLen = p.PrefixLength
			}
		}
	}

	plan, planErr := BuildScanPlan(primaryIPv4, primaryPrefixLen, onLinkPrefixes, opts)
	if planErr != nil {
		rep := BasicScanReport{
			Platform:                 "windows",
			OSVersion:                osVer.String(),
			ActiveAdapters:           active,
			ExcludedAdapters:         excluded,
			WlanAccess:               wlanReport,
			NetworkIdentity:          netIDInputs,
			LargeSubnetGuardActive:   errors.Is(planErr, ErrExplicitApprovalRequired),
			ExplicitApprovalRequired: errors.Is(planErr, ErrExplicitApprovalRequired),
			ScanMode:                 opts.ScanMode,
			RateProfile:              opts.RateProfile,
			Stage:                    StageFailed,
			NoSyntheticDevices:       true,
			DurationMs:               time.Since(started).Milliseconds(),
		}
		return rep, planErr
	}

	largeGuard := primaryPrefixLen > 0 && primaryPrefixLen < MaxAutoSweepPrefixBits
	workers = plan.RateConfig.SendARPWorkers
	blocksTotal := len(plan.Blocks)
	blocksCompleted := 0
	hostsProcessed := 0
	hostsFoundEst := 0
	var prMu sync.Mutex
	var lastEmitNs atomic.Int64
	emitProgress := func(activeFlag bool, stage string, cancelled bool) {
		if opts.OnProgress == nil {
			return
		}
		prMu.Lock()
		processed, foundEst := hostsProcessed, hostsFoundEst
		prMu.Unlock()
		lastEmitNs.Store(time.Now().UnixNano())
		opts.OnProgress(ScanProgressSnapshot{
			Active:             activeFlag,
			ScanID:             opts.ScanID,
			ScanMode:           plan.Mode,
			RateProfile:        plan.RateConfig.Profile,
			Stage:              stage,
			BlocksCompleted:    blocksCompleted,
			BlocksTotal:        blocksTotal,
			HostsProcessed:     processed,
			HostsTotalEstimate: plan.EstimatedHosts,
			HostsFound:         foundEst,
			ElapsedMs:          time.Since(started).Milliseconds(),
			Cancelled:          cancelled,
		})
	}

	// Stage 1: passive neighbor table / gateway snapshot first.
	emitProgress(true, StagePassive, false)

	type probeResult struct {
		icmpOK bool
		rttMs  float64
		tcpOK  bool
	}
	probeResults := make(map[string]probeResult)
	var allProbedTargets []netip.Addr
	cancelled := false

	// Stages 2 & 3: execute validated /24 blocks sequentially with rate profile controls.
	for _, blk := range plan.Blocks {
		if ctx.Err() != nil {
			cancelled = true
			break
		}
		emitProgress(true, blk.Stage, false)
		targets := make([]netip.Addr, 0, len(blk.Targets)+1)
		targets = append(targets, blk.Targets...)
		if blk.Stage == StageOwn24 && primary != nil {
			for _, gwStr := range primary.Gateways {
				if gw, err := netip.ParseAddr(gwStr); err == nil && gw.Is4() {
					targets = appendUniqueAddr(targets, gw)
				}
			}
		}

		pSem := make(chan struct{}, plan.RateConfig.Concurrency)
		var pWG sync.WaitGroup
		for idx, target := range targets {
			if ctx.Err() != nil {
				cancelled = true
				break
			}
			if idx > 0 && plan.RateConfig.InterProbeDelay > 0 {
				t := time.NewTimer(plan.RateConfig.InterProbeDelay)
				select {
				case <-ctx.Done():
					t.Stop()
					cancelled = true
				case <-t.C:
				}
				if cancelled {
					break
				}
			}
			allProbedTargets = append(allProbedTargets, target)
			pWG.Add(1)
			pSem <- struct{}{}
			go func(ip netip.Addr, stage string) {
				defer pWG.Done()
				defer func() { <-pSem }()
				if ctx.Err() != nil {
					return
				}
				rtt, ok, _ := win.ICMPEchoV4(ip, plan.RateConfig.ICMPTimeout)
				tcpOK := false
				if !ok && ctx.Err() == nil {
					tcpOK = probeCommonTCP(ctx, ip, plan.RateConfig.TCPTimeout)
				}
				prMu.Lock()
				probeResults[ip.String()] = probeResult{icmpOK: ok, rttMs: rtt, tcpOK: tcpOK}
				if ok || tcpOK {
					hostsFoundEst++
				}
				hostsProcessed++
				prMu.Unlock()
				// Throttled live progress so the UI never looks frozen mid-block.
				if time.Now().UnixNano()-lastEmitNs.Load() >= progressThrottle.Nanoseconds() {
					emitProgress(true, stage, false)
				}
			}(target, blk.Stage)
		}
		pWG.Wait()
		if ctx.Err() != nil {
			cancelled = true
			break
		}
		blocksCompleted++
		emitProgress(true, blk.Stage, false)
	}

	probeTargets := allProbedTargets

	// 2. Single GetIpNetTable2(AF_INET) read (preserves partial/neighbor findings even after cancel).
	v4Neighbors, err := win.GetIpNetTable2Rows(2 /* AF_INET */)
	if err != nil && !cancelled {
		return BasicScanReport{}, fmt.Errorf("GetIpNetTable2(AF_INET): %w", err)
	}

	activeIdx := make(map[uint32]bool, len(active))
	for _, a := range active {
		activeIdx[a.IfIndex] = true
	}

	hostsByIP := make(map[string]DiscoveredHost)
	v4Read := 0
	filteredMcastBcast := 0
	filteredIncomplete := 0
	filteredOfflink := 0
	for _, row := range v4Neighbors {
		if !activeIdx[row.InterfaceIndex] {
			filteredOfflink++
			continue
		}
		if row.IP.IsMulticast() || row.IP.IsUnspecified() || row.IP.String() == "255.255.255.255" {
			filteredMcastBcast++
			continue
		}
		if row.IsUnreachable {
			filteredIncomplete++
			continue
		}
		v4Read++
		if row.MAC == "" || row.MAC == "00:00:00:00:00:00" || row.MAC == "FF:FF:FF:FF:FF:FF" {
			if row.MAC == "FF:FF:FF:FF:FF:FF" {
				filteredMcastBcast++
			} else {
				filteredIncomplete++
			}
			continue
		}
		mac := row.MAC
		macSrc := "arp"
		h := DiscoveredHost{
			IP:             row.IP.String(),
			Family:         "ipv4",
			Scope:          ClassifyAddressScope(row.IP),
			InterfaceIndex: row.InterfaceIndex,
			MAC:            &mac,
			MACSource:      &macSrc,
			Source:         "arp_neighbor",
			IsGateway:      gatewaySet[row.IP.String()] || row.IsRouter,
		}
		if pr, ok := probeResults[h.IP]; ok {
			h = MergeNeighborWithProbe(h, pr.icmpOK, pr.rttMs, pr.tcpOK)
		}
		hostsByIP[h.IP] = h
	}

	// 3. Single engine-wide bounded SendARP pool ONLY for responsive IPs missing from ARP table.
	var missingARP []netip.Addr
	if !cancelled && primaryIPv4.IsValid() {
		for _, target := range probeTargets {
			if _, exists := hostsByIP[target.String()]; exists {
				continue
			}
			pr := probeResults[target.String()]
			if pr.icmpOK || pr.tcpOK || gatewaySet[target.String()] {
				missingARP = append(missingARP, target)
			}
		}
	}
	arpSem := getSendARPSemaphore(workers)
	var arpWG sync.WaitGroup
	var arpMu sync.Mutex
	arpAttempts := len(missingARP)
	for _, target := range missingARP {
		if ctx.Err() != nil {
			cancelled = true
			break
		}
		arpWG.Add(1)
		arpSem <- struct{}{}
		go func(ip netip.Addr) {
			defer arpWG.Done()
			defer func() { <-arpSem }()
			if ctx.Err() != nil {
				return
			}
			mac, err := win.SendARPQuery(ip, primaryIPv4)
			if err != nil || mac == "" {
				return
			}
			macCopy := mac
			macSrc := "arp"
			pr := probeResults[ip.String()]
			ifIdx := uint32(0)
			if primary != nil {
				ifIdx = primary.IfIndex
			}
			h := DiscoveredHost{
				IP:             ip.String(),
				Family:         "ipv4",
				Scope:          "on_link",
				InterfaceIndex: ifIdx,
				MAC:            &macCopy,
				MACSource:      &macSrc,
				Source:         "arp_neighbor",
				IsGateway:      gatewaySet[ip.String()],
			}
			h = MergeNeighborWithProbe(h, pr.icmpOK, pr.rttMs, pr.tcpOK)
			arpMu.Lock()
			hostsByIP[h.IP] = h
			arpMu.Unlock()
		}(target)
	}
	arpWG.Wait()

	// 4. IPv6 NDP neighbor table + strictly synchronous Scope-ID Icmp6SendEcho2 on unicast only.
	v6Read := 0
	if !cancelled {
		v6Neighbors, err := win.GetIpNetTable2Rows(23 /* AF_INET6 */)
		if err == nil {
			var v6Targets []win.NeighborRow
			for _, row := range v6Neighbors {
				if !activeIdx[row.InterfaceIndex] {
					filteredOfflink++
					continue
				}
				if !row.IP.Is6() || row.IP.IsMulticast() || row.IP.IsUnspecified() || row.IP.IsLoopback() {
					filteredMcastBcast++
					continue
				}
				if row.IsUnreachable {
					filteredIncomplete++
					continue
				}
				v6Read++
				v6Targets = append(v6Targets, row)
			}
			if len(v6Targets) > MaxSafeSampleTargets {
				v6Targets = v6Targets[:MaxSafeSampleTargets]
			}
			for _, row := range v6Targets {
				if ctx.Err() != nil {
					cancelled = true
					break
				}
				rtt, ok, _ := win.ICMPEchoV6Sync(row.IP, row.InterfaceIndex, probeTimeoutICMPv6)
				var macPtr, macSrcPtr *string
				if row.MAC != "" && row.MAC != "00:00:00:00:00:00" {
					m := row.MAC
					s := "ndp"
					macPtr = &m
					macSrcPtr = &s
				}
				var rttPtr *float64
				src := "ndp_neighbor"
				if ok {
					r := rtt
					rttPtr = &r
					src = "icmp6_echo"
				}
				hostsByIP[row.IP.String()] = DiscoveredHost{
					IP:             row.IP.String(),
					Family:         "ipv6",
					Scope:          ClassifyAddressScope(row.IP),
					InterfaceIndex: row.InterfaceIndex,
					MAC:            macPtr,
					MACSource:      macSrcPtr,
					Source:         src,
					RTTMs:          rttPtr,
					Responded:      ok,
					IsGateway:      gatewaySet[row.IP.String()] || row.IsRouter,
				}
			}
		}
	}

	hosts := make([]DiscoveredHost, 0, len(hostsByIP))
	for _, h := range hostsByIP {
		hosts = append(hosts, h)
	}
	sort.Slice(hosts, func(i, j int) bool {
		if hosts[i].Family != hosts[j].Family {
			return hosts[i].Family < hosts[j].Family
		}
		return hosts[i].IP < hosts[j].IP
	})

	// 5. Bounded, parallel, ctx-cancellable enrichment (rDNS, NBNS, mDNS, SSDP+XML, ONVIF).
	// Failures are non-fatal and never discard discovered neighbors.
	if !cancelled && ctx.Err() == nil && len(hosts) > 0 {
		ifaceName := ""
		if primary != nil {
			ifaceName = primary.FriendlyName
		}
		_ = EnrichHosts(ctx, hosts, EnrichOptions{
			InterfaceName:  ifaceName,
			RateProfile:    plan.RateConfig.Profile,
			OnLinkPrefixes: onLinkPrefixes,
		})
	}

	finalStage := StageCompleted
	if cancelled || ctx.Err() != nil {
		cancelled = true
		finalStage = StageCancelled
	}
	hostsFoundEst = len(hosts)
	emitProgress(false, finalStage, cancelled)

	return BasicScanReport{
		Platform:                      "windows",
		OSVersion:                     osVer.String(),
		ActiveAdapters:                active,
		ExcludedAdapters:              excluded,
		WlanAccess:                    wlanReport,
		NetworkIdentity:               netIDInputs,
		LargeSubnetGuardActive:        largeGuard,
		ExplicitApprovalRequired:      false,
		ScanMode:                      plan.Mode,
		RateProfile:                   plan.RateConfig.Profile,
		Stage:                         finalStage,
		BlocksCompleted:               blocksCompleted,
		BlocksTotal:                   blocksTotal,
		HostsProcessed:                hostsProcessed,
		HostsTotalEstimate:            plan.EstimatedHosts,
		Cancelled:                     cancelled,
		ProbeTargetsSampled:           len(probeTargets),
		ProbedTargets:                 probeTargets,
		SendARPWorkers:                workers,
		SendARPFallbackAttempts:       arpAttempts,
		IPv4NeighborsRead:             v4Read,
		IPv6NeighborsRead:             v6Read,
		FilteredMulticastBroadcast:    filteredMcastBcast,
		FilteredIncompleteUnreachable: filteredIncomplete,
		FilteredOfflink:               filteredOfflink,
		Hosts:                         hosts,
		NoSyntheticDevices:            true,
		ScanContinuedAfterDenied:      wlanReport.WifiSSIDAccess == "denied",
		DurationMs:                    time.Since(started).Milliseconds(),
	}, nil
}

func pickPrimaryAdapter(active []AdapterInfo) *AdapterInfo {
	for i := range active {
		if len(active[i].Gateways) > 0 && active[i].ConnectionType == "wifi" {
			return &active[i]
		}
	}
	for i := range active {
		if len(active[i].Gateways) > 0 {
			return &active[i]
		}
	}
	if len(active) > 0 {
		return &active[0]
	}
	return nil
}

func probeCommonTCP(ctx context.Context, ip netip.Addr, timeout time.Duration) bool {
	dialer := net.Dialer{Timeout: timeout}
	for _, port := range []int{80, 443, 554} {
		if ctx.Err() != nil {
			return false
		}
		conn, err := dialer.DialContext(ctx, "tcp4", net.JoinHostPort(ip.String(), strconv.Itoa(port)))
		if err == nil {
			_ = conn.Close()
			return true
		}
	}
	return false
}

func appendUniqueAddr(list []netip.Addr, addr netip.Addr) []netip.Addr {
	for _, existing := range list {
		if existing == addr {
			return list
		}
	}
	return append(list, addr)
}

func probeWlanAccess(osVer win.OSVersion, primary *AdapterInfo) (WlanAccessReport, string) {
	raw := win.ProbeWlanPassive()
	rep := WlanAccessReport{
		OSVersion:             osVer.String(),
		HasWifiInterface:      raw.HasInterface,
		InterfaceDescription:  raw.InterfaceDescription,
		Connected:             raw.Connected,
		SSIDPresent:           raw.SSID != "",
		BSSIDPresent:          raw.BSSID != "",
		QueryInterfaceCode:    raw.QueryInterfaceCode,
		AvailableNetworksCode: raw.AvailableNetworksCode,
		AvailableNetworkCount: raw.AvailableNetworkCount,
		BssListCode:           raw.BssListCode,
		BssEntryCount:         raw.BssEntryCount,
	}
	if raw.QueryInterfaceCode == 0 && raw.Connected {
		sig := raw.SignalQuality
		rep.SignalQuality = &sig
	}

	connType := "unknown"
	if primary != nil {
		connType = primary.ConnectionType
	}
	rep.WifiSSIDAccess, rep.LocationFallbackNote = ClassifyWifiSSIDAccess(
		connType,
		raw.HasInterface,
		raw.QueryInterfaceCode,
		raw.AvailableNetworksCode,
		raw.BssListCode,
	)
	return rep, raw.SSID
}

func buildNetworkIdentityInputs(primary *AdapterInfo, wlan WlanAccessReport, rawSSID string) NetworkIdentityInputs {
	out := NetworkIdentityInputs{
		ConnectionType:     "unknown",
		WifiSSIDAccess:     wlan.WifiSSIDAccess,
		IdentityConfidence: "low",
	}
	if primary == nil {
		return out
	}
	out.ConnectionType = primary.ConnectionType
	if primary.GUID != "" {
		g := primary.GUID
		out.InterfaceGUID = &g
	}
	if primary.DNSSuffix != "" {
		d := primary.DNSSuffix
		out.DNSSuffix = &d
	}
	for _, p := range primary.Prefixes {
		if p.Family == "ipv4" {
			if addr, err := netip.ParseAddr(p.IP); err == nil {
				s := netip.PrefixFrom(addr, int(p.PrefixLength)).Masked().String()
				out.Subnet = &s
				break
			}
		}
	}
	for _, gwStr := range primary.Gateways {
		if gw, err := netip.ParseAddr(gwStr); err == nil {
			if gw.Is4() && out.GatewayIP == nil {
				g := gw.String()
				out.GatewayIP = &g
			} else if gw.Is6() && out.GatewayIPv6 == nil {
				g := gw.String()
				out.GatewayIPv6 = &g
			}
		}
	}
	if primary.ConnectionType == "ethernet" {
		out.IdentityConfidence = "high"
	} else if primary.ConnectionType == "wifi" && wlan.WifiSSIDAccess == "granted" && rawSSID != "" {
		// Derive installation-local HMAC over the real SSID using the 32-byte random key
		// persisted in SQLite meta.ssid_hmac_key (never prints or stores raw SSID).
		mac := hmac.New(sha256.New, EffectiveSSIDHMACKey())
		mac.Write([]byte(rawSSID))
		h := hex.EncodeToString(mac.Sum(nil))
		out.SSIDHMAC = &h
		out.IdentityConfidence = "high"
	} else {
		out.SSIDHMAC = nil
		out.IdentityConfidence = "low"
	}
	return out
}
