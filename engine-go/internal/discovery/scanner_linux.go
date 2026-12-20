//go:build linux

package discovery

import (
	"context"
	"net/netip"
	"runtime"
	"time"
)

// ValidateScanOptions validates scan parameters and guardrails on Linux without active probes.
func ValidateScanOptions(opts ScanOptions) error {
	_, err := BuildScanPlan(netip.Addr{}, 24, nil, opts)
	return err
}

// RunBasicScan provides a Linux build-compatible stub for cross-compile.
// Full Linux netlink/ICMP discovery is scheduled for v2.0.
func RunBasicScan(opts ScanOptions) (BasicScanReport, error) {
	return RunBasicScanContext(context.Background(), opts)
}

// RunBasicScanContext validates scan options/guardrails identically on Linux
// and returns a honest empty stub report (no synthetic devices).
func RunBasicScanContext(ctx context.Context, opts ScanOptions) (BasicScanReport, error) {
	started := time.Now()
	if err := ctx.Err(); err != nil {
		return BasicScanReport{Cancelled: true}, err
	}
	plan, err := BuildScanPlan(netip.Addr{}, 24, nil, opts)
	if err != nil {
		return BasicScanReport{
			Platform:           runtime.GOOS,
			NoSyntheticDevices: true,
			Stage:              StageFailed,
			DurationMs:         time.Since(started).Milliseconds(),
		}, err
	}
	if opts.OnProgress != nil {
		opts.OnProgress(ScanProgressSnapshot{
			Active:             false,
			ScanID:             opts.ScanID,
			ScanMode:           plan.Mode,
			RateProfile:        plan.RateConfig.Profile,
			Stage:              StageCompleted,
			BlocksCompleted:    len(plan.Blocks),
			BlocksTotal:        len(plan.Blocks),
			HostsTotalEstimate: plan.EstimatedHosts,
			ElapsedMs:          time.Since(started).Milliseconds(),
		})
	}
	return BasicScanReport{
		Platform:           runtime.GOOS,
		ScanMode:           plan.Mode,
		RateProfile:        plan.RateConfig.Profile,
		Stage:              StageCompleted,
		BlocksCompleted:    len(plan.Blocks),
		BlocksTotal:        len(plan.Blocks),
		HostsTotalEstimate: plan.EstimatedHosts,
		NoSyntheticDevices: true,
		DurationMs:         time.Since(started).Milliseconds(),
		WlanAccess: WlanAccessReport{
			WifiSSIDAccess: "not_required",
		},
		NetworkIdentity: NetworkIdentityInputs{
			ConnectionType:     "unknown",
			WifiSSIDAccess:     "not_required",
			IdentityConfidence: "low",
		},
	}, nil
}
