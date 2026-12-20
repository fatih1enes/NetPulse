//go:build !windows

package traceroute

import (
	"context"
	"net/netip"
	"time"
)

// defaultMode reports unavailable on Linux stub (full raw/ICMP traceroute arrives in v2.0).
func defaultMode() string { return "unavailable" }

func defaultProbe(_ context.Context, _ netip.Addr, _ uint8, _ time.Duration) (HopProbeResult, error) {
	return HopProbeResult{TimedOut: true}, nil
}
