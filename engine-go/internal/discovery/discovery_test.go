package discovery_test

import (
	"errors"
	"net/netip"
	"testing"

	"netpulse/engine/internal/discovery"
)

func TestFilterAdaptersExcludesVirtualAndLoopback(t *testing.T) {
	input := []discovery.AdapterInfo{
		{
			Name:           "{1}",
			FriendlyName:   "Wi-Fi",
			IfType:         discovery.IfTypeIEEE80211,
			OperUp:         true,
			ConnectionType: "wifi",
			Prefixes:       []discovery.PrefixInfo{{IP: "192.0.2.10", PrefixLength: 24, Family: "ipv4", Scope: "on_link"}},
		},
		{
			Name:         "{2}",
			FriendlyName: "vEthernet (WSL)",
			IfType:       discovery.IfTypeEthernet,
			OperUp:       true,
			Prefixes:     []discovery.PrefixInfo{{IP: "172.29.160.1", PrefixLength: 20, Family: "ipv4", Scope: "on_link"}},
		},
		{
			Name:         "{3}",
			FriendlyName: "vEthernet (Default Switch)",
			Description:  "Hyper-V Virtual Ethernet Adapter",
			IfType:       discovery.IfTypeEthernet,
			OperUp:       true,
			Prefixes:     []discovery.PrefixInfo{{IP: "172.21.96.1", PrefixLength: 20, Family: "ipv4", Scope: "on_link"}},
		},
		{
			Name:         "{4}",
			FriendlyName: "WireGuard VPN",
			IfType:       discovery.IfTypeEthernet,
			OperUp:       true,
			Prefixes:     []discovery.PrefixInfo{{IP: "10.66.66.2", PrefixLength: 24, Family: "ipv4", Scope: "on_link"}},
		},
		{
			Name:         "{5}",
			FriendlyName: "Loopback Pseudo-Interface 1",
			IfType:       discovery.IfTypeLoopback,
			OperUp:       true,
			Prefixes:     []discovery.PrefixInfo{{IP: "127.0.0.1", PrefixLength: 8, Family: "ipv4", Scope: "on_link"}},
		},
		{
			Name:         "{6}",
			FriendlyName: "Ethernet",
			IfType:       discovery.IfTypeEthernet,
			OperUp:       false,
			Prefixes:     []discovery.PrefixInfo{{IP: "192.0.2.11", PrefixLength: 24, Family: "ipv4", Scope: "on_link"}},
		},
	}

	active, excluded := discovery.FilterAdapters(input)
	if len(active) != 1 || active[0].FriendlyName != "Wi-Fi" {
		t.Fatalf("expected only Wi-Fi active, got %+v", active)
	}
	if len(excluded) != 5 {
		t.Fatalf("expected 5 excluded adapters, got %d (%+v)", len(excluded), excluded)
	}
}

func TestComputeIPv4TargetsGuardsLargeSubnets(t *testing.T) {
	// /24 produces 253 peers (excluding network, broadcast, self).
	targets24, err := discovery.ComputeIPv4Targets(netip.MustParseAddr("192.0.2.10"), 24, 16)
	if err != nil {
		t.Fatalf("unexpected error for /24: %v", err)
	}
	if len(targets24) != 253 {
		t.Fatalf("expected 253 targets for /24, got %d", len(targets24))
	}

	// /22 (> /24) MUST return ErrExplicitApprovalRequired and cap sample at <= 16.
	targets22, err := discovery.ComputeIPv4Targets(netip.MustParseAddr("10.10.2.10"), 22, 64)
	if !errors.Is(err, discovery.ErrExplicitApprovalRequired) {
		t.Fatalf("expected ErrExplicitApprovalRequired for /22, got %v", err)
	}
	if len(targets22) > discovery.MaxSafeSampleTargets || len(targets22) == 0 {
		t.Fatalf("expected bounded sample in [1..%d], got %d", discovery.MaxSafeSampleTargets, len(targets22))
	}
}

func TestMergeNeighborPreservesARPOnTimeout(t *testing.T) {
	mac := "AA:BB:CC:DD:EE:01"
	src := "arp"
	base := discovery.DiscoveredHost{
		IP:        "192.0.2.25",
		Family:    "ipv4",
		Scope:     "on_link",
		MAC:       &mac,
		MACSource: &src,
		Source:    "arp_neighbor",
	}

	// Both ICMP and TCP timed out => MUST keep arp_neighbor record intact.
	kept := discovery.MergeNeighborWithProbe(base, false, 0, nil)
	if kept.Source != "arp_neighbor" || kept.Responded || kept.MAC == nil || *kept.MAC != mac {
		t.Fatalf("expected arp_neighbor preserved on timeout, got %+v", kept)
	}

	icmp := discovery.MergeNeighborWithProbe(base, true, 3.5, nil)
	if icmp.Source != "icmp_echo" || !icmp.Responded || icmp.RTTMs == nil || *icmp.RTTMs != 3.5 {
		t.Fatalf("unexpected icmp merge result: %+v", icmp)
	}

	tcp := discovery.MergeNeighborWithProbe(base, false, 0, []discovery.OpenPortInfo{{Port: 80, Transport: "tcp"}})
	if tcp.Source != "tcp_probe" || !tcp.Responded {
		t.Fatalf("unexpected tcp merge result: %+v", tcp)
	}
}

func TestClassifyWifiSSIDAccessDeniedAndEthernet(t *testing.T) {
	acc, note := discovery.ClassifyWifiSSIDAccess("wifi", true, 5, 5, 5)
	if acc != "denied" || note == "" {
		t.Fatalf("expected denied with fallback note on ERROR_ACCESS_DENIED, got %q %q", acc, note)
	}
	accEth, _ := discovery.ClassifyWifiSSIDAccess("ethernet", true, 5, 5, 5)
	if accEth != "not_required" {
		t.Fatalf("expected not_required for ethernet, got %q", accEth)
	}
	accOK, _ := discovery.ClassifyWifiSSIDAccess("wifi", true, 0, 0, 0)
	if accOK != "granted" {
		t.Fatalf("expected granted when query succeeds, got %q", accOK)
	}
}
