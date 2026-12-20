//go:build windows

package discovery

import (
	"net/netip"
	"runtime"

	win "netpulse/engine/internal/adapters/windows"
)

func loadActiveAdaptersPassive() ([]AdapterInfo, win.OSVersion) {
	osVer := win.GetWindowsVersion()
	rawAdapters, err := win.EnumAdaptersSafe()
	if err != nil {
		return nil, osVer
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
	active, _ := FilterAdapters(all)
	return active, osVer
}

func loadPrimaryAdapterPassive() (*AdapterInfo, win.OSVersion) {
	active, osVer := loadActiveAdaptersPassive()
	return pickPrimaryAdapter(active), osVer
}

// ActiveOnLinkIPv4Prefixes returns verified on-link IPv4 prefixes from currently
// active non-virtual Windows adapters, restricted to RFC1918 and link-local (169.254.0.0/16).
func ActiveOnLinkIPv4Prefixes() []netip.Prefix {
	active, _ := loadActiveAdaptersPassive()
	seen := make(map[netip.Prefix]bool)
	var out []netip.Prefix
	for _, ad := range active {
		for _, p := range ad.Prefixes {
			if p.Family != "ipv4" || p.PrefixLength == 0 || p.PrefixLength > 32 {
				continue
			}
			addr, err := netip.ParseAddr(p.IP)
			if err != nil || !addr.Is4() {
				continue
			}
			pref := netip.PrefixFrom(addr, int(p.PrefixLength)).Masked()
			if !IsPrivateOrLinkLocalPrefix(pref) {
				continue
			}
			if !seen[pref] {
				seen[pref] = true
				out = append(out, pref)
			}
		}
	}
	return out
}

// ProbeCurrentNetworkIdentity reads the active primary adapter and passive WLAN state
// without triggering WlanScan or any active LAN/multicast traffic.
func ProbeCurrentNetworkIdentity() NetworkIdentityInputs {
	primary, osVer := loadPrimaryAdapterPassive()
	wlanRep, rawSSID := probeWlanAccess(osVer, primary)
	return buildNetworkIdentityInputs(primary, wlanRep, rawSSID)
}

// ProbeCapabilities queries platform and passive wlanapi access status WITHOUT
// invoking WlanScan or opening multicast listeners.
func ProbeCapabilities() CapabilitiesReport {
	primary, osVer := loadPrimaryAdapterPassive()
	wlanRep, _ := probeWlanAccess(osVer, primary)
	return CapabilitiesReport{
		Engine:                "windows-" + runtime.GOARCH,
		PlatformVersion:       osVer.String(),
		LocalNetworkAccess:    "not_required",
		WifiSSIDAccess:        wlanRep.WifiSSIDAccess,
		HasWifiInterface:      wlanRep.HasWifiInterface,
		MacDiscovery:          true,
		MDNS:                  true,
		SSDP:                  true,
		ONVIFDiscovery:        true,
		RawARP:                false,
		PassiveARPMonitor:     false,
		NeighborTableMonitor:  true,
		TCPScan:               true,
		ICMPProbe:             true,
		ICMPViaSystemPing:     false,
		TracerouteMode:        "icmp_ttl",
		WOLAvailable:          true,
		WifiConnectedLinkInfo: wlanRep.WifiSSIDAccess == "granted",
		WifiNearbyChannelScan: false,
	}
}
