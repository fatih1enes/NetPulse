package traceroute_test

import (
	"context"
	"errors"
	"net/netip"
	"strings"
	"testing"
	"time"

	"netpulse/engine/internal/tools/traceroute"
)

func TestTracerouteStopsAtDestinationAndNotesControlPlane(t *testing.T) {
	dst := netip.MustParseAddr("192.0.2.50")
	rep, err := traceroute.Run(context.Background(), dst, traceroute.Options{
		MaxHops: 10,
		Probe: func(_ context.Context, _ netip.Addr, ttl uint8, _ time.Duration) (traceroute.HopProbeResult, error) {
			switch ttl {
			case 1:
				return traceroute.HopProbeResult{Responder: netip.MustParseAddr("192.0.2.1"), RTTMs: 1.5}, nil
			case 2:
				return traceroute.HopProbeResult{TimedOut: true}, nil
			case 3:
				return traceroute.HopProbeResult{Responder: dst, RTTMs: 4.2, ReachedDest: true}, nil
			default:
				return traceroute.HopProbeResult{TimedOut: true}, nil
			}
		},
	})
	if err != nil {
		t.Fatalf("Run: %v", err)
	}
	if !rep.Reached || len(rep.Hops) != 3 {
		t.Fatalf("expected reached in 3 hops, got reached=%v len=%d", rep.Reached, len(rep.Hops))
	}
	if !rep.Hops[1].TimedOut {
		t.Fatalf("expected hop 2 timed out")
	}
	if !strings.Contains(rep.ControlPlaneNote, "ICMP") {
		t.Fatalf("missing control-plane caveat: %q", rep.ControlPlaneNote)
	}
}

func TestTracerouteCancellation(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	_, err := traceroute.Run(ctx, netip.MustParseAddr("192.0.2.50"), traceroute.Options{
		MaxHops: 10,
		Probe: func(_ context.Context, _ netip.Addr, ttl uint8, _ time.Duration) (traceroute.HopProbeResult, error) {
			if ttl == 2 {
				cancel()
			}
			return traceroute.HopProbeResult{TimedOut: true}, nil
		},
	})
	if !errors.Is(err, context.Canceled) {
		t.Fatalf("expected context.Canceled, got %v", err)
	}
}
