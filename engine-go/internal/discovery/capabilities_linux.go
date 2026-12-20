//go:build linux

package discovery

import "runtime"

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
