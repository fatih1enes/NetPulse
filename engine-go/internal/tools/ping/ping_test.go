package ping_test

import (
	"context"
	"errors"
	"math"
	"net/netip"
	"strings"
	"testing"
	"time"

	"netpulse/engine/internal/tools/ping"
)

func TestPingStatsJitterAndSafetyNotice(t *testing.T) {
	samples := []ping.EchoResult{
		{OK: true, RTTMs: 10},
		{OK: false},
		{OK: true, RTTMs: 20},
		{OK: true, RTTMs: 14},
	}
	idx := 0
	rep, err := ping.Run(context.Background(), netip.MustParseAddr("127.0.0.1"), ping.Options{
		Count: 4,
		Echo: func(_ context.Context, _ netip.Addr, _ uint32, _ time.Duration) ping.EchoResult {
			r := samples[idx]
			idx++
			return r
		},
	})
	if err != nil {
		t.Fatalf("Run: %v", err)
	}
	if rep.Sent != 4 || rep.Received != 3 || math.Abs(rep.PacketLossPct-25) > 0.01 {
		t.Fatalf("unexpected counts/loss: %+v", rep)
	}
	if *rep.MinMs != 10 || *rep.MaxMs != 20 || *rep.P50Ms != 14 {
		t.Fatalf("unexpected RTT stats: min=%v max=%v p50=%v", *rep.MinMs, *rep.MaxMs, *rep.P50Ms)
	}
	// Consecutive diffs over [10, 20, 14] => (|20-10| + |14-20|) / 2 = 8.0
	if rep.JitterMs == nil || math.Abs(*rep.JitterMs-8.0) > 0.001 {
		t.Fatalf("expected jitter 8.0, got %v", rep.JitterMs)
	}
	if rep.JitterFormula != ping.JitterFormula {
		t.Fatalf("missing jitter formula")
	}
	if !strings.Contains(rep.Notice, "Ping yanıtı yok") {
		t.Fatalf("missing safety notice: %q", rep.Notice)
	}
}

func TestPingCancellation(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	calls := 0
	_, err := ping.Run(ctx, netip.MustParseAddr("127.0.0.1"), ping.Options{
		Count: 10,
		Echo: func(_ context.Context, _ netip.Addr, _ uint32, _ time.Duration) ping.EchoResult {
			calls++
			if calls == 2 {
				cancel()
			}
			return ping.EchoResult{OK: true, RTTMs: 1}
		},
	})
	if !errors.Is(err, context.Canceled) {
		t.Fatalf("expected context.Canceled, got %v", err)
	}
	if calls != 2 {
		t.Fatalf("expected cancellation after 2 calls, got %d", calls)
	}
}
