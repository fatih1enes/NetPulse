package monitor_test

import (
	"context"
	"errors"
	"fmt"
	"path/filepath"
	"testing"
	"time"

	"netpulse/engine/internal/api/generated"
	"netpulse/engine/internal/monitor"
	"netpulse/engine/internal/storage"
)

func newTestMonitor(t *testing.T) (*storage.Store, *monitor.Engine) {
	t.Helper()
	ctx := context.Background()
	tmp := t.TempDir()
	st, err := storage.Open(ctx, filepath.Join(tmp, "netpulse.db"), filepath.Join(tmp, "backups"))
	if err != nil {
		t.Fatalf("Open: %v", err)
	}
	if _, err := st.Migrate(ctx, storage.DefaultMigrations); err != nil {
		t.Fatalf("Migrate: %v", err)
	}
	t.Cleanup(func() { _ = st.Close() })
	return st, monitor.New(st)
}

func seedOnlineDevice(t *testing.T, st *storage.Store, id, networkID string, now time.Time) {
	t.Helper()
	ts := now.UTC().Format(time.RFC3339Nano)
	_, err := st.Writer().ExecContext(context.Background(),
		`INSERT INTO devices (device_id, network_id, trust_state, status, missed_scans, first_seen_at, last_seen_at)
		 VALUES (?, ?, 'unknown', 'online', 0, ?, ?)`,
		id, networkID, ts, ts,
	)
	if err != nil {
		t.Fatalf("seed device %s: %v", id, err)
	}
}

func TestThreeScanHysteresisAndABABPreserved(t *testing.T) {
	ctx := context.Background()
	st, eng := newTestMonitor(t)
	t0 := time.Date(2026, 12, 20, 9, 0, 0, 0, time.UTC)

	// 4 online devices; only 1 drops (25% <= 30% so no bulk-flap).
	for i := 1; i <= 4; i++ {
		seedOnlineDevice(t, st, fmt.Sprintf("dev-%d", i), "net-1", t0)
	}
	presentExcept1 := map[string]bool{"dev-2": true, "dev-3": true, "dev-4": true}

	// Miss 1 -> stale (no device_left).
	evs1, err := eng.ProcessScanPresence(ctx, "net-1", presentExcept1, false, t0.Add(time.Minute))
	if err != nil || len(evs1) != 0 {
		t.Fatalf("miss 1 should emit 0 events, got %+v err=%v", evs1, err)
	}
	// Miss 2 -> still stale (no device_left).
	evs2, err := eng.ProcessScanPresence(ctx, "net-1", presentExcept1, false, t0.Add(2*time.Minute))
	if err != nil || len(evs2) != 0 {
		t.Fatalf("miss 2 should emit 0 events, got %+v err=%v", evs2, err)
	}
	// Miss 3 -> offline + device_left!
	evs3, err := eng.ProcessScanPresence(ctx, "net-1", presentExcept1, false, t0.Add(3*time.Minute))
	if err != nil || len(evs3) != 1 || evs3[0].EventType != generated.DeviceLeft {
		t.Fatalf("miss 3 should emit device_left, got %+v err=%v", evs3, err)
	}

	// Rejoin -> device_joined (A -> B -> A transition preserved even on same dedup_key!).
	evs4, err := eng.ProcessScanPresence(ctx, "net-1", map[string]bool{"dev-1": true, "dev-2": true, "dev-3": true, "dev-4": true}, false, t0.Add(4*time.Minute))
	if err != nil || len(evs4) != 1 || evs4[0].EventType != generated.DeviceJoined {
		t.Fatalf("rejoin should emit device_joined, got %+v err=%v", evs4, err)
	}

	// Explicit shared dedup_key A->B->A->B preservation check with >5m spacing.
	for i := 0; i < 4; i++ {
		et := generated.DeviceJoined
		if i%2 == 1 {
			et = generated.DeviceLeft
		}
		if _, ok, err := eng.AppendEvent(ctx, monitor.EventInput{
			NetworkID:  "net-1",
			DedupKey:   "shared-abab",
			EventType:  et,
			Severity:   generated.Info,
			Summary:    "abab",
			ObservedAt: t0.Add(time.Duration(i*10) * time.Minute),
		}); err != nil || !ok {
			t.Fatalf("abab[%d] failed: ok=%v err=%v", i, ok, err)
		}
	}
}

func TestBulkFlapWakeAndCriticalExemption(t *testing.T) {
	ctx := context.Background()
	st, eng := newTestMonitor(t)
	t0 := time.Date(2026, 12, 20, 9, 0, 0, 0, time.UTC)

	for i := 1; i <= 5; i++ {
		seedOnlineDevice(t, st, fmt.Sprintf("d-%d", i), "net-1", t0)
	}

	// 2 of 5 drop (40% > 30%) => single monitor_suspended, NO device_left storm.
	evs, err := eng.ProcessScanPresence(ctx, "net-1", map[string]bool{"d-1": true, "d-2": true, "d-3": true}, false, t0.Add(time.Minute))
	if err != nil || len(evs) != 1 || evs[0].EventType != generated.MonitorSuspended {
		t.Fatalf("expected single monitor_suspended on >30%% drop, got %+v err=%v", evs, err)
	}

	// Interface down/wake => monitor_suspended.
	evsWake, err := eng.ProcessScanPresence(ctx, "net-1", map[string]bool{"d-1": true}, true, t0.Add(10*time.Minute))
	if err != nil || len(evsWake) != 1 || evsWake[0].EventType != generated.MonitorSuspended {
		t.Fatalf("expected monitor_suspended on wake, got %+v err=%v", evsWake, err)
	}

	// Non-critical duplicate within 5 minutes MUST be suppressed.
	_, ok1, _ := eng.AppendEvent(ctx, monitor.EventInput{
		NetworkID: "net-1", DedupKey: "warn-dup", EventType: generated.NewUnknownDevice, Severity: generated.Warning, Summary: "first", ObservedAt: t0,
	})
	_, ok2, _ := eng.AppendEvent(ctx, monitor.EventInput{
		NetworkID: "net-1", DedupKey: "warn-dup", EventType: generated.NewUnknownDevice, Severity: generated.Warning, Summary: "dup", ObservedAt: t0.Add(time.Minute),
	})
	if !ok1 || ok2 {
		t.Fatalf("expected non-critical dup suppressed within 5m: ok1=%v ok2=%v", ok1, ok2)
	}

	// Critical mac_conflict MUST bypass the 5-minute suppression window.
	c1, cok1, err := eng.EmitMACConflict(ctx, "net-1", "d-1", "192.0.2.1", "00:11:22:33:44:55", "00:66:77:88:99:AA", false, false, t0)
	c2, cok2, err2 := eng.EmitMACConflict(ctx, "net-1", "d-1", "192.0.2.1", "00:11:22:33:44:55", "00:66:77:88:99:AA", true, false, t0.Add(30*time.Second))
	if err != nil || err2 != nil || !cok1 || !cok2 || c1.Severity != generated.Critical || c2.Details["proxy_arp_label"] != true {
		t.Fatalf("critical mac_conflict must bypass 5m suppression: cok1=%v cok2=%v", cok1, cok2)
	}
}

func TestGatewayCeilingCameraPolicyAndCursorGap(t *testing.T) {
	ctx := context.Background()
	st, eng := newTestMonitor(t)
	t0 := time.Date(2026, 12, 20, 9, 0, 0, 0, time.UTC)

	// identity_confidence == "low" MUST cap gateway_mac_changed at warning.
	gw, ok, err := eng.EmitGatewayMACChanged(ctx, "net-low", "low", "AA:BB:CC:00:00:01", "AA:BB:CC:00:00:02", t0)
	if err != nil || !ok || gw.Severity != generated.Warning {
		t.Fatalf("expected warning severity for low-confidence gateway change, got %+v ok=%v err=%v", gw, ok, err)
	}

	// Camera policy: known/ignored suppressed; unknown emits; null device_id honors muted fingerprint_key.
	if _, ok, _ := eng.EmitCameraDetected(ctx, "net-1", "d-known", "known", "", "high", t0); ok {
		t.Fatal("known device must not emit camera_device_detected")
	}
	if _, ok, _ := eng.EmitCameraDetected(ctx, "net-1", "d-ign", "ignored", "", "high", t0); ok {
		t.Fatal("ignored device must not emit camera_device_detected")
	}
	if _, ok, _ := eng.EmitCameraDetected(ctx, "net-1", "", "unknown", "lan:192.0.2.99", "medium", t0); !ok {
		t.Fatal("expected unknown unmuted fingerprint to emit camera_device_detected")
	}
	if err := eng.MuteFingerprint(ctx, "lan:192.0.2.99", "user_muted", t0); err != nil {
		t.Fatalf("MuteFingerprint: %v", err)
	}
	if _, ok, _ := eng.EmitCameraDetected(ctx, "net-1", "", "unknown", "lan:192.0.2.99", "medium", t0.Add(10*time.Minute)); ok {
		t.Fatal("muted fingerprint_key must suppress camera_device_detected")
	}

	// Simulate cursor gap by inserting a high seq directly (> cursor + 1 after deleting older rows).
	_, _ = st.Writer().ExecContext(ctx, "DELETE FROM events")
	_, _ = st.Writer().ExecContext(ctx,
		`INSERT INTO events (seq, event_id, dedup_key, network_id, event_type, severity, summary, details_json, observed_at)
		 VALUES (50, 'evt-50', 'k', 'net-1', 'network_reconnected', 'info', 'resumed', '{}', ?)`,
		t0.Format(time.RFC3339Nano),
	)
	oldest, latest, _, err := eng.ListEventsSince(ctx, 10, 100)
	if !errors.Is(err, monitor.ErrCursorGap) || oldest != 50 || latest != 50 {
		t.Fatalf("expected ErrCursorGap oldest=50 latest=50, got oldest=%d latest=%d err=%v", oldest, latest, err)
	}
	_, _, list, err := eng.ListEventsSince(ctx, 49, 100)
	if err != nil || len(list) != 1 || list[0].Seq != 50 {
		t.Fatalf("expected seq 50 when cursor=49, got len=%d err=%v", len(list), err)
	}
}
