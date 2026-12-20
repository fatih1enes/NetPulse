//go:build linux

package discovery

import (
	"net"
	"net/netip"
	"runtime"
)

// ActiveOnLinkIPv4Prefixes returns verified on-link IPv4 prefixes from active
// non-loopback Linux interfaces, restricted to RFC1918 and link-local (169.254.0.0/16).
func ActiveOnLinkIPv4Prefixes() []netip.Prefix {
	ifaces, err := net.Interfaces()
	if err != nil {
		return nil
	}
	seen := make(map[netip.Prefix]bool)
	var out []netip.Prefix
	for _, iface := range ifaces {
		if iface.Flags&net.FlagUp == 0 || iface.Flags&net.FlagLoopback != 0 {
			continue
		}
		addrs, err := iface.Addrs()
		if err != nil {
			continue
		}
		for _, a := range addrs {
			ipNet, ok := a.(*net.IPNet)
			if !ok {
				continue
			}
			ip4 := ipNet.IP.To4()
			if ip4 == nil {
				continue
			}
			ones, bits := ipNet.Mask.Size()
			if bits != 32 || ones == 0 || ones > 32 {
				continue
			}
			addr, ok := netip.AddrFromSlice(ip4)
			if !ok {
				continue
			}
			pref := netip.PrefixFrom(addr, ones).Masked()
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

// ProbeCurrentNetworkIdentity returns an empty identity stub on Linux v1.0.
func ProbeCurrentNetworkIdentity() NetworkIdentityInputs {
	return NetworkIdentityInputs{
		ConnectionType:     "unknown",
		WifiSSIDAccess:     "not_required",
		IdentityConfidence: "low",
	}
}

// ProbeCapabilities returns honest v1.0 Linux stub capabilities.
// Full Linux netlink/ICMP discovery is scheduled for v2.0.
func ProbeCapabilities() CapabilitiesReport {
	return CapabilitiesReport{
		Engine:                "linux-" + runtime.GOARCH,
		PlatformVersion:       runtime.GOOS,
		LocalNetworkAccess:    "not_required",
		WifiSSIDAccess:        "not_required",
		HasWifiInterface:      false,
		MacDiscovery:          false,
		MDNS:                  true,
		SSDP:                  true,
		ONVIFDiscovery:        true,
		RawARP:                false,
		PassiveARPMonitor:     false,
		NeighborTableMonitor:  false,
		TCPScan:               false,
		ICMPProbe:             false,
		ICMPViaSystemPing:     false,
		TracerouteMode:        "unavailable",
		WOLAvailable:          false,
		WifiConnectedLinkInfo: false,
		WifiNearbyChannelScan: false,
	}
}
