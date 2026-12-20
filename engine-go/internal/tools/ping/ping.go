package ping

import (
	"context"
	"fmt"
	"math"
	"net/netip"
	"sort"
	"time"
)

const (
	// JitterFormula documents the exact jitter calculation emitted in every PingReport.
	JitterFormula = "mean(|RTT_i - RTT_{i-1}|) over consecutive successful replies"
	// NoReplyNotice enforces the spec §2.E UI safety language.
	NoReplyNotice = "Ping yanıtı yok ≠ cihaz kapalı"
)

// EchoResult represents a single probe attempt.
type EchoResult struct {
	OK    bool
	RTTMs float64
	Err   error
}

// EchoFunc executes one cancellable ICMP/TCP probe against target.
type EchoFunc func(ctx context.Context, target netip.Addr, scopeID uint32, timeout time.Duration) EchoResult

// Options configures a bounded, cancellable ping run.
type Options struct {
	Count    int
	Timeout  time.Duration
	Interval time.Duration
	ScopeID    uint32
	Echo       EchoFunc
	OnProgress func(stage string, completed, total, found int, liveItem string)
}

// Report contains latency statistics, loss, explicit jitter formula, and safety notice.
type Report struct {
	Target        string    `json:"target"`
	Sent          int       `json:"sent"`
	Received      int       `json:"received"`
	PacketLossPct float64   `json:"packet_loss_pct"`
	MinMs         *float64  `json:"min_ms"`
	AvgMs         *float64  `json:"avg_ms"`
	MaxMs         *float64  `json:"max_ms"`
	P50Ms         *float64  `json:"p50_ms"`
	P95Ms         *float64  `json:"p95_ms"`
	JitterMs      *float64  `json:"jitter_ms"`
	JitterFormula string    `json:"jitter_formula"`
	RTTsMs        []float64 `json:"rtts_ms"`
	Notice        string    `json:"notice"`
}

// Run executes a cancellable ping series against target.
func Run(ctx context.Context, target netip.Addr, opts Options) (Report, error) {
	if opts.Count <= 0 {
		opts.Count = 4
	}
	if opts.Count > 50 {
		opts.Count = 50
	}
	if opts.Timeout <= 0 {
		opts.Timeout = 1 * time.Second
	}
	echoFn := opts.Echo
	if echoFn == nil {
		echoFn = defaultEcho
	}

	rtts := make([]float64, 0, opts.Count)
	sent := 0
	for i := 0; i < opts.Count; i++ {
		if err := ctx.Err(); err != nil {
			return buildReport(target, sent, rtts), err
		}
		sent++
		res := echoFn(ctx, target, opts.ScopeID, opts.Timeout)
		if res.OK {
			rtts = append(rtts, res.RTTMs)
		}
		if opts.OnProgress != nil {
			item := fmt.Sprintf("%d/%d: zaman aşımı", sent, opts.Count)
			if res.OK {
				item = fmt.Sprintf("%d/%d: %.1f ms", sent, opts.Count, res.RTTMs)
			}
			opts.OnProgress("probing", sent, opts.Count, len(rtts), item)
		}
		if i+1 < opts.Count && opts.Interval > 0 {
			timer := time.NewTimer(opts.Interval)
			select {
			case <-ctx.Done():
				timer.Stop()
				return buildReport(target, sent, rtts), ctx.Err()
			case <-timer.C:
			}
		}
	}
	return buildReport(target, sent, rtts), nil
}

func buildReport(target netip.Addr, sent int, rtts []float64) Report {
	loss := 0.0
	if sent > 0 {
		loss = math.Round((float64(sent-len(rtts))/float64(sent))*10000) / 100
	}
	rep := Report{
		Target:        target.String(),
		Sent:          sent,
		Received:      len(rtts),
		PacketLossPct: loss,
		JitterFormula: JitterFormula,
		RTTsMs:        append([]float64(nil), rtts...),
		Notice:        NoReplyNotice,
	}
	if len(rtts) == 0 {
		return rep
	}

	sorted := append([]float64(nil), rtts...)
	sort.Float64s(sorted)

	sum := 0.0
	for _, v := range sorted {
		sum += v
	}
	minV := sorted[0]
	maxV := sorted[len(sorted)-1]
	avgV := sum / float64(len(sorted))
	p50 := percentile(sorted, 50)
	p95 := percentile(sorted, 95)

	rep.MinMs = &minV
	rep.AvgMs = &avgV
	rep.MaxMs = &maxV
	rep.P50Ms = &p50
	rep.P95Ms = &p95

	if len(rtts) >= 2 {
		jSum := 0.0
		for i := 1; i < len(rtts); i++ {
			jSum += math.Abs(rtts[i] - rtts[i-1])
		}
		j := jSum / float64(len(rtts)-1)
		rep.JitterMs = &j
	}
	return rep
}

func percentile(sorted []float64, pct float64) float64 {
	if len(sorted) == 0 {
		return 0
	}
	idx := int(math.Ceil((pct/100.0)*float64(len(sorted)))) - 1
	if idx < 0 {
		idx = 0
	}
	if idx >= len(sorted) {
		idx = len(sorted) - 1
	}
	return sorted[idx]
}
