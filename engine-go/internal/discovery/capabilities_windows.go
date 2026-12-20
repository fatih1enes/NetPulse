//go:build windows

package discovery

import (
	"runtime"

	win "netpulse/engine/internal/adapters/windows"
)

func loadPrimaryAdapterPassive() (*AdapterInfo, win.OSVersion) {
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
	return pickPrimaryAdapter(active), osVer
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
