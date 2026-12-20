package traceroute

import (
	"context"
	"fmt"
	"net/netip"
	"time"
)

const (
	// ControlPlaneNote documents ICMP rate-limiting caveats required by spec.
	ControlPlaneNote = "Kontrol düzlemi ICMP hız sınırlaması ara hop yanıtlarını geciktirebilir veya düşürebilir."
	// DefaultMaxHops bounds default traceroute depth.
	DefaultMaxHops = 20
	// HardMaxHops enforces an upper limit.
	HardMaxHops = 30
)

// Hop represents a single TTL probe result.
type Hop struct {
	TTL         uint8    `json:"ttl"`
	Responder   *string  `json:"responder"`
	RTTMs       *float64 `json:"rtt_ms"`
	TimedOut    bool     `json:"timed_out"`
	ReachedDest bool     `json:"reached_dest"`
}

// HopProbeResult holds one platform hop response.
type HopProbeResult struct {
	Responder   netip.Addr
	RTTMs       float64
	ReachedDest bool
	TimedOut    bool
}

// HopProbeFunc performs a single TTL probe.
type HopProbeFunc func(ctx context.Context, dst netip.Addr, ttl uint8, timeout time.Duration) (HopProbeResult, error)

// Options configures a cancellable, hop-bounded traceroute.
type Options struct {
	MaxHops int
	Timeout    time.Duration
	Probe      HopProbeFunc
	OnProgress func(stage string, completed, total, found int, liveItem string)
}

// Report captures traceroute hops, active mode, and ICMP rate-limit caveat.
type Report struct {
	Target           string `json:"target"`
	TracerouteMode   string `json:"traceroute_mode"` // icmp_ttl, tcp_fallback, unavailable
	Reached          bool   `json:"reached"`
	Hops             []Hop  `json:"hops"`
	ControlPlaneNote string `json:"control_plane_note"`
}

// Run executes a cancellable, bounded traceroute against dst.
func Run(ctx context.Context, dst netip.Addr, opts Options) (Report, error) {
	maxHops := opts.MaxHops
	if maxHops <= 0 {
		maxHops = DefaultMaxHops
	}
	if maxHops > HardMaxHops {
		maxHops = HardMaxHops
	}
	timeout := opts.Timeout
	if timeout <= 0 {
		timeout = 700 * time.Millisecond
	}

	mode := defaultMode()
	probeFn := opts.Probe
	if probeFn == nil {
		probeFn = defaultProbe
	}

	rep := Report{
		Target:           dst.String(),
		TracerouteMode:   mode,
		Hops:             make([]Hop, 0, maxHops),
		ControlPlaneNote: ControlPlaneNote,
	}
	if mode == "unavailable" && opts.Probe == nil {
		return rep, nil
	}

	found := 0
	for ttl := 1; ttl <= maxHops; ttl++ {
		if err := ctx.Err(); err != nil {
			return rep, err
		}
		res, err := probeFn(ctx, dst, uint8(ttl), timeout)
		if err != nil {
			if ctx.Err() != nil {
				return rep, ctx.Err()
			}
			rep.Hops = append(rep.Hops, Hop{TTL: uint8(ttl), TimedOut: true})
			if opts.OnProgress != nil {
				opts.OnProgress("tracing", ttl, maxHops, found, fmt.Sprintf("Hop %d: *", ttl))
			}
			continue
		}
		if res.TimedOut || !res.Responder.IsValid() {
			rep.Hops = append(rep.Hops, Hop{TTL: uint8(ttl), TimedOut: true})
			if opts.OnProgress != nil {
				opts.OnProgress("tracing", ttl, maxHops, found, fmt.Sprintf("Hop %d: *", ttl))
			}
			continue
		}
		ipStr := res.Responder.String()
		rtt := res.RTTMs
		found++
		rep.Hops = append(rep.Hops, Hop{
			TTL:         uint8(ttl),
			Responder:   &ipStr,
			RTTMs:       &rtt,
			TimedOut:    false,
			ReachedDest: res.ReachedDest,
		})
		if opts.OnProgress != nil {
			opts.OnProgress("tracing", ttl, maxHops, found, fmt.Sprintf("Hop %d: %s (%.1f ms)", ttl, ipStr, rtt))
		}
		if res.ReachedDest {
			rep.Reached = true
			break
		}
	}
	return rep, nil
}
