//go:build windows

package traceroute

import (
	"context"
	"net/netip"
	"time"

	win "netpulse/engine/internal/adapters/windows"
)

func defaultMode() string { return "icmp_ttl" }

func defaultProbe(ctx context.Context, dst netip.Addr, ttl uint8, timeout time.Duration) (HopProbeResult, error) {
	if err := ctx.Err(); err != nil {
		return HopProbeResult{}, err
	}
	if !dst.Is4() {
		return HopProbeResult{TimedOut: true}, nil
	}
	res, err := win.ICMPEchoV4WithTTL(dst, ttl, timeout)
	if err != nil {
		return HopProbeResult{}, err
	}
	if !res.Responder.IsValid() || (!res.ReachedDest && !res.TTLExpired) {
		return HopProbeResult{TimedOut: true}, nil
	}
	return HopProbeResult{
		Responder:   res.Responder,
		RTTMs:       res.RTTMs,
		ReachedDest: res.ReachedDest,
	}, nil
}
