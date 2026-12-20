package api

import (
	"context"
	"net/http"
	"sync"
	"sync/atomic"
	"time"

	"netpulse/engine/internal/api/generated"
)

const maxLiveItems = 12

type activityReporterKey struct{}

// ActivityReporter records incremental live progress for the active diagnostic tool or camera audit.
type ActivityReporter func(stage string, completed, total, found int, liveItem string)

// ReportActivity forwards a progress update to the active tool tracker attached to ctx (if any).
func ReportActivity(ctx context.Context, stage string, completed, total, found int, liveItem string) {
	if fn, ok := ctx.Value(activityReporterKey{}).(ActivityReporter); ok && fn != nil {
		fn(stage, completed, total, found, liveItem)
	}
}

type activityTracker struct {
	mu         sync.Mutex
	active     bool
	cancel     context.CancelFunc
	startedAt  time.Time
	lastEmitNs atomic.Int64
	progress   generated.ActivityProgress
}

func newActivityTracker() *activityTracker {
	return &activityTracker{
		progress: generated.ActivityProgress{
			Active:    false,
			Kind:      generated.None,
			Stage:     "idle",
			LiveItems: []string{},
		},
	}
}

func (a *activityTracker) begin(parent context.Context, kind generated.ActivityKind, stage string, total int, estMinMs, estMaxMs int64) (context.Context, ActivityReporter, func(cancelled bool, message string)) {
	ctx, cancel := context.WithCancel(parent)
	now := time.Now()
	a.mu.Lock()
	// Cancel any stale prior activity defensively so only one cancel hook is live.
	if a.cancel != nil {
		a.cancel()
	}
	a.active = true
	a.cancel = cancel
	a.startedAt = now
	a.lastEmitNs.Store(now.UnixNano())
	a.progress = generated.ActivityProgress{
		Active:         true,
		Kind:           kind,
		Stage:          stage,
		Completed:      0,
		Total:          total,
		Found:          0,
		ElapsedMs:      0,
		EstimatedMinMs: estMinMs,
		EstimatedMaxMs: estMaxMs,
		LiveItems:      []string{},
		Cancelled:      false,
		Message:        nil,
	}
	a.mu.Unlock()

	reporter := func(st string, completed, tot, found int, liveItem string) {
		a.mu.Lock()
		defer a.mu.Unlock()
		if !a.active || a.progress.Kind != kind {
			return
		}
		if st != "" {
			a.progress.Stage = st
		}
		if completed >= 0 {
			a.progress.Completed = completed
		}
		if tot >= 0 {
			a.progress.Total = tot
		}
		if found >= 0 {
			a.progress.Found = found
		}
		if liveItem != "" {
			a.progress.LiveItems = append(a.progress.LiveItems, liveItem)
			if len(a.progress.LiveItems) > maxLiveItems {
				a.progress.LiveItems = append([]string(nil), a.progress.LiveItems[len(a.progress.LiveItems)-maxLiveItems:]...)
			}
		}
		a.progress.ElapsedMs = time.Since(a.startedAt).Milliseconds()
		a.lastEmitNs.Store(time.Now().UnixNano())
	}

	ctx = context.WithValue(ctx, activityReporterKey{}, ActivityReporter(reporter))

	finish := func(cancelled bool, message string) {
		cancel()
		a.mu.Lock()
		defer a.mu.Unlock()
		if a.progress.Kind != kind {
			return
		}
		elapsed := time.Since(a.startedAt).Milliseconds()
		a.active = false
		a.cancel = nil
		a.progress.Active = false
		a.progress.ElapsedMs = elapsed
		a.progress.Cancelled = cancelled || a.progress.Cancelled
		if a.progress.Cancelled {
			a.progress.Stage = "cancelled"
		} else if message != "" && a.progress.Stage == "failed" {
			a.progress.Stage = "failed"
		} else {
			a.progress.Stage = "completed"
			if a.progress.Total > 0 && a.progress.Completed < a.progress.Total {
				a.progress.Completed = a.progress.Total
			}
		}
		if message != "" {
			m := message
			a.progress.Message = &m
		}
	}

	return ctx, reporter, finish
}

func (a *activityTracker) snapshot() generated.ActivityProgress {
	a.mu.Lock()
	defer a.mu.Unlock()
	cp := a.progress
	if cp.LiveItems == nil {
		cp.LiveItems = []string{}
	} else {
		cp.LiveItems = append([]string(nil), cp.LiveItems...)
	}
	if a.active && !a.startedAt.IsZero() {
		if live := time.Since(a.startedAt).Milliseconds(); live > cp.ElapsedMs {
			cp.ElapsedMs = live
		}
	}
	return cp
}

func (a *activityTracker) cancelActive() generated.ActivityProgress {
	a.mu.Lock()
	cancel := a.cancel
	if a.active {
		a.progress.Cancelled = true
		a.progress.Stage = "cancelled"
		if !a.startedAt.IsZero() {
			a.progress.ElapsedMs = time.Since(a.startedAt).Milliseconds()
		}
	}
	cp := a.progress
	if cp.LiveItems == nil {
		cp.LiveItems = []string{}
	} else {
		cp.LiveItems = append([]string(nil), cp.LiveItems...)
	}
	a.mu.Unlock()
	if cancel != nil {
		cancel()
	}
	return cp
}

func (s *Server) handleActivityProgress(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, s.activity.snapshot())
}

func (s *Server) handleCancelActivity(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, s.activity.cancelActive())
}
