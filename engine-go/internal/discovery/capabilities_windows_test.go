//go:build windows

package discovery

import "testing"

func TestProbeCapabilitiesReportsICMPTTLTracerouteMode(t *testing.T) {
	caps := ProbeCapabilities()
	if caps.TracerouteMode != "icmp_ttl" {
		t.Fatalf("expected Windows traceroute_mode=icmp_ttl, got %q", caps.TracerouteMode)
	}
	if caps.LocalNetworkAccess != "not_required" {
		t.Fatalf("expected local_network_access=not_required, got %q", caps.LocalNetworkAccess)
	}
}
