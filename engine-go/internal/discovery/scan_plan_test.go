package discovery_test

import (
	"errors"
	"net/netip"
	"testing"

	"netpulse/engine/internal/discovery"
)

func TestBuildScanPlanLargeSubnetGuardsAndModes(t *testing.T) {
	hostIP := netip.MustParseAddr("172.19.25.42")
	onLink := []netip.Prefix{netip.MustParsePrefix("10.20.0.0/22")}

	// 1. > /24 without explicit_approval MUST fail for active modes.
	for _, mode := range []string{"", discovery.ScanModeOwn24, discovery.ScanModeSample, discovery.ScanModeFull} {
		_, err := discovery.BuildScanPlan(hostIP, 22, onLink, discovery.ScanOptions{
			ScanMode:         mode,
			ExplicitApproval: false,
		})
		if !errors.Is(err, discovery.ErrExplicitApprovalRequired) {
			t.Fatalf("mode=%q expected ErrExplicitApprovalRequired, got %v", mode, err)
		}
	}

	// 2. passive_only has zero active probe targets and is allowed immediately.
	pPassive, err := discovery.BuildScanPlan(hostIP, 22, onLink, discovery.ScanOptions{
		ScanMode: discovery.ScanModePassiveOnly,
	})
	if err != nil || len(pPassive.Blocks) != 0 || pPassive.EstimatedHosts != 0 {
		t.Fatalf("unexpected passive_only plan: err=%v plan=%+v", err, pPassive)
	}

	// 3. own_24 with explicit_approval targets only host's /24 (253 peers excl. self/.0/.255).
	pOwn, err := discovery.BuildScanPlan(hostIP, 22, onLink, discovery.ScanOptions{
		ScanMode:         discovery.ScanModeOwn24,
		ExplicitApproval: true,
		RateProfile:      discovery.RateProfileGentle,
	})
	if err != nil || len(pOwn.Blocks) != 1 || pOwn.Blocks[0].Prefix.String() != "172.19.25.0/24" || pOwn.EstimatedHosts != 253 {
		t.Fatalf("unexpected own_24 plan: err=%v plan=%+v", err, pOwn)
	}

	// 4. sample with explicit_approval stays capped at <= 16 targets.
	pSample, err := discovery.BuildScanPlan(hostIP, 22, onLink, discovery.ScanOptions{
		ScanMode:         discovery.ScanModeSample,
		ExplicitApproval: true,
	})
	if err != nil || len(pSample.Blocks) != 1 || pSample.EstimatedHosts == 0 || pSample.EstimatedHosts > discovery.MaxSafeSampleTargets {
		t.Fatalf("unexpected sample plan: err=%v plan=%+v", err, pSample)
	}

	// 5. full on /22 splits into 4 sequential /24 blocks with host's own /24 FIRST.
	pFull, err := discovery.BuildScanPlan(hostIP, 22, onLink, discovery.ScanOptions{
		ScanMode:         discovery.ScanModeFull,
		ExplicitApproval: true,
		RateProfile:      discovery.RateProfileGentle,
	})
	if err != nil || len(pFull.Blocks) != 4 {
		t.Fatalf("expected 4 sequential /24 blocks for /22 full, err=%v blocks=%d", err, len(pFull.Blocks))
	}
	if pFull.Blocks[0].Prefix.String() != "172.19.25.0/24" || pFull.Blocks[0].Stage != discovery.StageOwn24 {
		t.Fatalf("expected host's /24 block first as stage_2_own_24, got %s (%s)", pFull.Blocks[0].Prefix, pFull.Blocks[0].Stage)
	}
	if pFull.Blocks[1].Stage != discovery.StageRemainingBlocks {
		t.Fatalf("expected remaining blocks marked stage_3_remaining_blocks, got %s", pFull.Blocks[1].Stage)
	}
	if pFull.RateConfig.Profile != discovery.RateProfileGentle || pFull.RateConfig.Concurrency != 8 || pFull.RateConfig.InterProbeDelay <= 0 {
		t.Fatalf("unexpected gentle rate config: %+v", pFull.RateConfig)
	}

	// 6. full + fast_lan requires high_risk_confirmed=true (even on /24).
	if _, err := discovery.BuildScanPlan(hostIP, 24, onLink, discovery.ScanOptions{
		ScanMode:          discovery.ScanModeFull,
		ExplicitApproval:  true,
		RateProfile:       discovery.RateProfileFastLAN,
		HighRiskConfirmed: false,
	}); !errors.Is(err, discovery.ErrHighRiskConfirmationRequired) {
		t.Fatalf("expected ErrHighRiskConfirmationRequired for full+fast_lan, got %v", err)
	}
	if _, err := discovery.BuildScanPlan(hostIP, 24, onLink, discovery.ScanOptions{
		ScanMode:          discovery.ScanModeFull,
		ExplicitApproval:  true,
		RateProfile:       discovery.RateProfileFastLAN,
		HighRiskConfirmed: true,
	}); err != nil {
		t.Fatalf("expected full+fast_lan allowed when high_risk_confirmed=true, got %v", err)
	}

	// 7. /20+ requires high_risk_confirmed=true.
	if _, err := discovery.BuildScanPlan(netip.MustParseAddr("10.20.1.5"), 20, []netip.Prefix{netip.MustParsePrefix("10.20.0.0/20")}, discovery.ScanOptions{
		ScanMode:          discovery.ScanModeFull,
		ExplicitApproval:  true,
		RateProfile:       discovery.RateProfileGentle,
		HighRiskConfirmed: false,
	}); !errors.Is(err, discovery.ErrHighRiskConfirmationRequired) {
		t.Fatalf("expected ErrHighRiskConfirmationRequired for /20 full, got %v", err)
	}
	p20, err := discovery.BuildScanPlan(netip.MustParseAddr("10.20.1.5"), 20, []netip.Prefix{netip.MustParsePrefix("10.20.0.0/20")}, discovery.ScanOptions{
		ScanMode:          discovery.ScanModeFull,
		ExplicitApproval:  true,
		RateProfile:       discovery.RateProfileGentle,
		HighRiskConfirmed: true,
	})
	if err != nil || len(p20.Blocks) != 16 {
		t.Fatalf("expected 16 blocks for /20 when confirmed, err=%v len=%d", err, len(p20.Blocks))
	}

	// 8. full mode enforces /16 upper bound (rejects /15 or larger).
	if _, err := discovery.BuildScanPlan(netip.MustParseAddr("10.0.1.5"), 15, []netip.Prefix{netip.MustParsePrefix("10.0.0.0/15")}, discovery.ScanOptions{
		ScanMode:          discovery.ScanModeFull,
		ExplicitApproval:  true,
		HighRiskConfirmed: true,
	}); !errors.Is(err, discovery.ErrInvalidTargetCIDR) {
		t.Fatalf("expected ErrInvalidTargetCIDR for /15 full scan, got %v", err)
	}
}

func TestCustomCIDRValidationAndExternalGuard(t *testing.T) {
	hostIP := netip.MustParseAddr("192.168.10.10")
	onLink := []netip.Prefix{netip.MustParsePrefix("192.168.10.0/24")}

	invalid := []string{
		"",
		"not-a-cidr",
		"127.0.0.0/24",
		"224.0.0.0/24",
		"0.0.0.0/24",
		"fe80::/64",
		"2001:db8::/64",
		"10.0.0.0/8",
		"10.0.0.0/15",
		"255.255.255.255/32",
	}
	for _, raw := range invalid {
		if _, err := discovery.ValidateCustomIPv4CIDR(raw); !errors.Is(err, discovery.ErrInvalidTargetCIDR) {
			t.Fatalf("CIDR %q expected ErrInvalidTargetCIDR, got %v", raw, err)
		}
	}

	// Valid on-link sub-range passes cleanly.
	pOk, err := discovery.BuildScanPlan(hostIP, 24, onLink, discovery.ScanOptions{
		ScanMode:   discovery.ScanModeCustomCIDR,
		TargetCIDR: "192.168.10.128/26",
	})
	if err != nil || pOk.IsExternal || pOk.EstimatedHosts != 62 {
		t.Fatalf("unexpected on-link custom_cidr plan: err=%v plan=%+v", err, pOk)
	}

	// Fail-closed: custom_cidr when onLinkPrefixes is empty MUST be treated as external.
	if _, err := discovery.BuildScanPlan(hostIP, 24, nil, discovery.ScanOptions{
		ScanMode:               discovery.ScanModeCustomCIDR,
		TargetCIDR:             "192.168.10.0/24",
		ExplicitExternalTarget: false,
		HighRiskConfirmed:      true,
	}); !errors.Is(err, discovery.ErrExternalTargetApprovalRequired) {
		t.Fatalf("expected fail-closed ErrExternalTargetApprovalRequired when onLinkPrefixes is empty, got %v", err)
	}

	// Off-link / public CIDR rejected unless explicit_external_target=true AND high_risk_confirmed=true.
	if _, err := discovery.BuildScanPlan(hostIP, 24, onLink, discovery.ScanOptions{
		ScanMode:               discovery.ScanModeCustomCIDR,
		TargetCIDR:             "198.51.100.0/24",
		ExplicitExternalTarget: false,
		HighRiskConfirmed:      true,
	}); !errors.Is(err, discovery.ErrExternalTargetApprovalRequired) {
		t.Fatalf("expected ErrExternalTargetApprovalRequired, got %v", err)
	}
	if _, err := discovery.BuildScanPlan(hostIP, 24, onLink, discovery.ScanOptions{
		ScanMode:               discovery.ScanModeCustomCIDR,
		TargetCIDR:             "198.51.100.0/24",
		ExplicitExternalTarget: true,
		HighRiskConfirmed:      false,
	}); !errors.Is(err, discovery.ErrHighRiskConfirmationRequired) {
		t.Fatalf("expected ErrHighRiskConfirmationRequired for external custom_cidr, got %v", err)
	}
	pExt, err := discovery.BuildScanPlan(hostIP, 24, onLink, discovery.ScanOptions{
		ScanMode:               discovery.ScanModeCustomCIDR,
		TargetCIDR:             "198.51.100.0/24",
		ExplicitExternalTarget: true,
		HighRiskConfirmed:      true,
	})
	if err != nil || !pExt.IsExternal || !pExt.IsHighRisk {
		t.Fatalf("expected external custom_cidr allowed when both flags true: err=%v plan=%+v", err, pExt)
	}
}
