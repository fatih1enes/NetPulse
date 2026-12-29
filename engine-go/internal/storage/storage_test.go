package storage_test

import (
	"bytes"
	"context"
	"database/sql"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"netpulse/engine/internal/storage"
)

func TestWALConcurrentReadWriteAndNonUniqueDedupKey(t *testing.T) {
	ctx := context.Background()
	tmp := t.TempDir()
	dbPath := filepath.Join(tmp, "netpulse.db")
	st, err := storage.Open(ctx, dbPath, filepath.Join(tmp, "backups"))
	if err != nil {
		t.Fatalf("Open: %v", err)
	}
	defer func() { _ = st.Close() }()

	if _, err := st.Migrate(ctx, storage.DefaultMigrations); err != nil {
		t.Fatalf("Migrate: %v", err)
	}

	// Reader must reject writes (query_only = ON).
	if _, err := st.Reader().ExecContext(ctx, "DELETE FROM events"); err == nil {
		t.Fatal("expected reader pool with query_only=ON to reject write")
	}

	// Concurrent writes + reads under WAL.
	var wg sync.WaitGroup
	wg.Add(2)
	go func() {
		defer wg.Done()
		// Repeated dedup_key (A->B->A->B) must all persist (non-unique index).
		for i := 0; i < 20; i++ {
			evType := "device_joined"
			if i%2 == 1 {
				evType = "device_left"
			}
			_, err := st.Writer().ExecContext(ctx,
				`INSERT INTO events (event_id, dedup_key, network_id, device_id, event_type, severity, summary, details_json, observed_at)
				 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
				fmt.Sprintf("evt-%d", i),
				"same-dedup-key",
				"net-1",
				"dev-1",
				evType,
				"info",
				"transition",
				"{}",
				time.Now().UTC().Format(time.RFC3339Nano),
			)
			if err != nil {
				t.Errorf("insert %d failed: %v", i, err)
			}
		}
	}()
	go func() {
		defer wg.Done()
		for i := 0; i < 20; i++ {
			var cnt int
			if err := st.Reader().QueryRowContext(ctx, "SELECT COUNT(*) FROM events").Scan(&cnt); err != nil {
				t.Errorf("reader count failed: %v", err)
			}
		}
	}()
	wg.Wait()

	var total int
	if err := st.Reader().QueryRowContext(ctx, "SELECT COUNT(*) FROM events WHERE dedup_key = 'same-dedup-key'").Scan(&total); err != nil {
		t.Fatalf("count events: %v", err)
	}
	if total != 20 {
		t.Fatalf("expected all 20 events with shared dedup_key preserved, got %d", total)
	}
}

func TestOnlineBackupAndFailedMigrationRecovery(t *testing.T) {
	ctx := context.Background()
	tmp := t.TempDir()
	dbPath := filepath.Join(tmp, "netpulse.db")
	backupDir := filepath.Join(tmp, "backups")
	st, err := storage.Open(ctx, dbPath, backupDir)
	if err != nil {
		t.Fatalf("Open: %v", err)
	}
	defer func() { _ = st.Close() }()

	if _, err := st.Migrate(ctx, storage.DefaultMigrations); err != nil {
		t.Fatalf("Migrate v1: %v", err)
	}

	_, err = st.Writer().ExecContext(ctx,
		`INSERT INTO network_profiles (network_id, connection_type, identity_confidence, subnet, wifi_ssid_access, first_seen_at, last_seen_at)
		 VALUES ('net-keep', 'ethernet', 'high', '192.0.2.0/24', 'not_required', '2026-12-20T00:00:00Z', '2026-12-20T00:00:00Z')`)
	if err != nil {
		t.Fatalf("seed network profile: %v", err)
	}

	// Standalone live backup test (must open/produce DELETE journal mode without -wal sidecar).
	manualPath := filepath.Join(backupDir, "manual.db")
	bRes, err := st.OnlineBackup(ctx, manualPath)
	if err != nil {
		t.Fatalf("OnlineBackup: %v", err)
	}
	if bRes.Method != "sqlite_online_backup_api" || bRes.Integrity != "ok" || bRes.SizeBytes == 0 {
		t.Fatalf("unexpected backup result: %+v", bRes)
	}
	if _, statErr := os.Stat(manualPath + "-wal"); !os.IsNotExist(statErr) {
		t.Fatalf("expected backup in DELETE journal mode with no -wal sidecar, statErr=%v", statErr)
	}
	rawCheckDB, err := sql.Open("sqlite", manualPath)
	if err != nil {
		t.Fatalf("open manual backup raw: %v", err)
	}
	var jMode string
	if err := rawCheckDB.QueryRowContext(ctx, "PRAGMA journal_mode").Scan(&jMode); err != nil {
		_ = rawCheckDB.Close()
		t.Fatalf("PRAGMA journal_mode on backup: %v", err)
	}
	_ = rawCheckDB.Close()
	if !strings.EqualFold(jMode, "delete") {
		t.Fatalf("expected backup journal_mode=delete, got %q", jMode)
	}
	t.Logf("Online backup method=%s bytes=%d integrity=%s journal_mode=%s", bRes.Method, bRes.SizeBytes, bRes.Integrity, jMode)

	// Simulate failing v4 migration; MUST produce pre-migration backup and keep v3 intact.
	badMigrations := append(append([]storage.Migration{}, storage.DefaultMigrations...), storage.Migration{
		Version: 4,
		Name:    "broken_migration",
		SQL:     "CREATE TABLE bad_tbl (id INT); THIS IS INVALID SQL;",
	})
	preBackup, migErr := st.Migrate(ctx, badMigrations)
	if migErr == nil {
		t.Fatal("expected broken v4 migration to fail")
	}
	if preBackup == nil || preBackup.Method != "sqlite_online_backup_api" {
		t.Fatalf("expected pre-migration online backup, got %+v", preBackup)
	}

	// Verify restored backup opens cleanly with v3 data intact.
	restored, err := storage.Open(ctx, preBackup.Path, backupDir)
	if err != nil {
		t.Fatalf("open backup db: %v", err)
	}
	defer func() { _ = restored.Close() }()
	ver, err := restored.SchemaVersion(ctx)
	if err != nil || ver != 3 {
		t.Fatalf("expected backup schema version 3, got %d err=%v", ver, err)
	}
	var netID string
	if err := restored.Reader().QueryRowContext(ctx, "SELECT network_id FROM network_profiles").Scan(&netID); err != nil || netID != "net-keep" {
		t.Fatalf("expected net-keep in backup, got %q err=%v", netID, err)
	}
}

func TestMigrationV1ToV2PreservesDataAndTakesOnlineBackup(t *testing.T) {
	ctx := context.Background()
	tmp := t.TempDir()
	dbPath := filepath.Join(tmp, "netpulse_v1v2.db")
	backupDir := filepath.Join(tmp, "backups")
	st, err := storage.Open(ctx, dbPath, backupDir)
	if err != nil {
		t.Fatalf("Open: %v", err)
	}
	defer func() { _ = st.Close() }()

	// Apply ONLY v1 first.
	if _, err := st.Migrate(ctx, storage.DefaultMigrations[:1]); err != nil {
		t.Fatalf("Migrate v1: %v", err)
	}
	now := "2026-12-20T00:00:00Z"
	if _, err := st.Writer().ExecContext(ctx,
		`INSERT INTO devices (device_id, network_id, trust_state, status, missed_scans, first_seen_at, last_seen_at)
		 VALUES ('dev-v1', 'net-1', 'unknown', 'online', 0, ?, ?)`, now, now); err != nil {
		t.Fatalf("seed v1 device: %v", err)
	}
	if _, err := st.Writer().ExecContext(ctx,
		`INSERT INTO device_addresses (device_id, ip, family, scope, mac, mac_source, is_primary, last_seen_at)
		 VALUES ('dev-v1', '192.168.1.10', 'ipv4', 'on_link', 'AA:BB:CC:11:22:10', 'arp', 1, ?)`, now); err != nil {
		t.Fatalf("seed v1 addr: %v", err)
	}
	if _, err := st.Writer().ExecContext(ctx,
		`INSERT INTO scan_runs (scan_id, network_id, mode, status, started_at, host_count)
		 VALUES ('scan-v1', 'net-1', 'quick', 'completed', ?, 1)`, now); err != nil {
		t.Fatalf("seed v1 scan_run: %v", err)
	}
	if _, err := st.Writer().ExecContext(ctx,
		`INSERT INTO device_observations (device_id, scan_run_id, source, observed_at)
		 VALUES ('dev-v1', 'scan-v1', 'arp', ?)`, now); err != nil {
		t.Fatalf("seed v1 observation referencing scan_runs: %v", err)
	}
	// v1 CHECK must reject mdns_txt and cancelled scan status.
	if _, err := st.Writer().ExecContext(ctx,
		`INSERT INTO device_addresses (device_id, ip, family, scope, mac, mac_source, is_primary, last_seen_at)
		 VALUES ('dev-v1', '192.168.1.11', 'ipv4', 'on_link', 'AA:BB:CC:11:22:11', 'mdns_txt', 0, ?)`, now); err == nil {
		t.Fatal("expected v1 CHECK constraint to reject mdns_txt")
	}
	if _, err := st.Writer().ExecContext(ctx,
		`INSERT INTO scan_runs (scan_id, network_id, mode, status, started_at, host_count)
		 VALUES ('scan-v1-bad', 'net-1', 'quick', 'cancelled', ?, 0)`, now); err == nil {
		t.Fatal("expected v1 CHECK constraint to reject cancelled scan status")
	}

	// Now migrate v1 -> v3 (MUST take pre-migration Online Backup and preserve scan_runs FK references).
	bkp, err := st.Migrate(ctx, storage.DefaultMigrations)
	if err != nil {
		t.Fatalf("Migrate v1->v3: %v", err)
	}
	if bkp == nil || bkp.Method != "sqlite_online_backup_api" || bkp.Integrity != "ok" {
		t.Fatalf("expected verified pre-migration online backup on v1->v3, got %+v", bkp)
	}
	ver, err := st.SchemaVersion(ctx)
	if err != nil || ver != 3 {
		t.Fatalf("expected schema version 3, got %d err=%v", ver, err)
	}

	// Existing v1 rows and FK reference to scan_runs must survive intact, and v3 allows 'cancelled'.
	var obsScanID string
	if err := st.Reader().QueryRowContext(ctx, "SELECT scan_run_id FROM device_observations WHERE device_id='dev-v1'").Scan(&obsScanID); err != nil || obsScanID != "scan-v1" {
		t.Fatalf("expected device_observations.scan_run_id='scan-v1' preserved across v3 rebuild, got %q err=%v", obsScanID, err)
	}
	if _, err := st.Writer().ExecContext(ctx,
		`INSERT INTO scan_runs (scan_id, network_id, mode, status, started_at, host_count)
		 VALUES ('scan-v3-cancelled', 'net-1', 'quick', 'cancelled', ?, 0)`, now); err != nil {
		t.Fatalf("expected v3 scan_runs CHECK to accept cancelled status, got %v", err)
	}
	key1, err := st.GetOrCreateHMACKey(ctx)
	if err != nil || len(key1) != 32 {
		t.Fatalf("GetOrCreateHMACKey first call failed: len=%d err=%v", len(key1), err)
	}
	key2, err := st.GetOrCreateHMACKey(ctx)
	if err != nil || !bytes.Equal(key1, key2) {
		t.Fatalf("GetOrCreateHMACKey must return identical persisted key across calls: err=%v", err)
	}

	// Existing v1 row must be preserved AND new MacSource values must succeed.
	var oldIP string
	if err := st.Reader().QueryRowContext(ctx, "SELECT ip FROM device_addresses WHERE device_id='dev-v1' AND ip='192.168.1.10'").Scan(&oldIP); err != nil {
		t.Fatalf("existing v1 address lost after v2 migration: %v", err)
	}
	if _, err := st.Writer().ExecContext(ctx,
		`INSERT INTO device_addresses (device_id, ip, family, scope, mac, mac_source, is_primary, last_seen_at)
		 VALUES ('dev-v1', '192.168.1.12', 'ipv4', 'on_link', 'AA:BB:CC:11:22:12', 'mdns_txt', 0, ?)`, now); err != nil {
		t.Fatalf("expected v2 CHECK constraint to accept mdns_txt, got %v", err)
	}
	if _, err := st.Writer().ExecContext(ctx, "UPDATE devices SET custom_name = 'Kapi Kamera' WHERE device_id = 'dev-v1'"); err != nil {
		t.Fatalf("expected v2 custom_name column: %v", err)
	}
}

func TestRetentionExportAndPurgeReport(t *testing.T) {
	ctx := context.Background()
	tmp := t.TempDir()
	dbPath := filepath.Join(tmp, "netpulse.db")
	backupDir := filepath.Join(tmp, "backups")
	st, err := storage.Open(ctx, dbPath, backupDir)
	if err != nil {
		t.Fatalf("Open: %v", err)
	}
	defer func() { _ = st.Close() }()
	if _, err := st.Migrate(ctx, storage.DefaultMigrations); err != nil {
		t.Fatalf("Migrate: %v", err)
	}

	now := time.Date(2026, 12, 20, 12, 0, 0, 0, time.UTC)
	oldStd := now.AddDate(0, 0, -45).Format(time.RFC3339)
	oldLAA := now.AddDate(0, 0, -10).Format(time.RFC3339)
	recent := now.AddDate(0, 0, -1).Format(time.RFC3339)

	// Insert old event + recent event.
	_, _ = st.Writer().ExecContext(ctx, `INSERT INTO events (event_id, dedup_key, network_id, event_type, severity, summary, details_json, observed_at) VALUES ('e-old', 'k', 'n', 'device_joined', 'info', 'old', '{}', ?)`, oldStd)
	_, _ = st.Writer().ExecContext(ctx, `INSERT INTO events (event_id, dedup_key, network_id, event_type, severity, summary, details_json, observed_at) VALUES ('e-new', 'k', 'n', 'device_joined', 'info', 'new', '{}', ?)`, recent)
	// Insert expired unknown LAA device (10d > 7d TTL) and known device (45d old -> retained).
	_, _ = st.Writer().ExecContext(ctx, `INSERT INTO devices (device_id, network_id, trust_state, mac_is_laa, first_seen_at, last_seen_at) VALUES ('d-laa-old', 'n', 'unknown', 1, ?, ?)`, oldLAA, oldLAA)
	_, _ = st.Writer().ExecContext(ctx, `INSERT INTO devices (device_id, network_id, trust_state, mac_is_laa, first_seen_at, last_seen_at) VALUES ('d-known-old', 'n', 'known', 1, ?, ?)`, oldStd, oldStd)
	// An anonymous-looking device the user named is kept, however old.
	_, _ = st.Writer().ExecContext(ctx, `INSERT INTO devices (device_id, network_id, trust_state, custom_name, mac_is_laa, first_seen_at, last_seen_at) VALUES ('d-named-old', 'n', 'unknown', 'My phone', 1, ?, ?)`, oldStd, oldStd)
	// Insert expired camera_findings row and recent camera_findings row (KVKK audit).
	_, _ = st.Writer().ExecContext(ctx, `INSERT INTO camera_findings (finding_id, network_id, fingerprint_key, source_layer, risk_level, heuristic_score, ip, evidence_json, observed_at) VALUES ('cf-old', 'n', 'lan:192.0.2.10', 'lan', 'high', 0.8, '192.0.2.10', '[]', ?)`, oldStd)
	_, _ = st.Writer().ExecContext(ctx, `INSERT INTO camera_findings (finding_id, network_id, fingerprint_key, source_layer, risk_level, heuristic_score, ip, evidence_json, observed_at) VALUES ('cf-new', 'n', 'lan:192.0.2.11', 'lan', 'low', 0.1, '192.0.2.11', '[]', ?)`, recent)

	// Create one old backup file and one recent backup file.
	if err := os.MkdirAll(backupDir, 0o700); err != nil {
		t.Fatalf("mkdir backups: %v", err)
	}
	oldBkp := filepath.Join(backupDir, "old.db")
	newBkp := filepath.Join(backupDir, "new.db")
	_, _ = st.OnlineBackup(ctx, oldBkp)
	_, _ = st.OnlineBackup(ctx, newBkp)
	_ = os.Chtimes(oldBkp, now.AddDate(0, 0, -45), now.AddDate(0, 0, -45))

	// JSON export check.
	exported, err := st.ExportJSON(ctx)
	if err != nil {
		t.Fatalf("ExportJSON: %v", err)
	}
	var bundle storage.ExportBundle
	if err := json.Unmarshal(exported, &bundle); err != nil {
		t.Fatalf("unmarshal ExportBundle: %v", err)
	}
	if len(bundle.Events) != 2 || len(bundle.Devices) != 3 || len(bundle.CameraFindings) != 2 {
		t.Fatalf("unexpected export counts: events=%d devices=%d camera_findings=%d", len(bundle.Events), len(bundle.Devices), len(bundle.CameraFindings))
	}

	// PreviewPurge must expose basename-only backup filenames (never full OS path).
	prev, err := st.PreviewPurge(ctx, now, storage.DefaultRetentionPolicy())
	if err != nil {
		t.Fatalf("PreviewPurge: %v", err)
	}
	if len(prev.ExpiredBackupFiles) != 1 || prev.ExpiredBackupFiles[0] != "old.db" {
		t.Fatalf("expected basename-only expired backup [old.db], got %+v", prev.ExpiredBackupFiles)
	}
	if len(prev.RetainedBackupFiles) != 1 || prev.RetainedBackupFiles[0] != "new.db" {
		t.Fatalf("expected basename-only retained backup [new.db], got %+v", prev.RetainedBackupFiles)
	}

	// Purge report check (basename-only filenames + WAL checkpoint truncate).
	rep, err := st.Purge(ctx, now, storage.DefaultRetentionPolicy(), true)
	if err != nil {
		t.Fatalf("Purge: %v", err)
	}
	if rep.DeletedEvents != 1 || rep.DeletedRandomDevices != 1 || rep.DeletedCameraFindings != 1 {
		t.Fatalf("unexpected purge row counts: %+v", rep)
	}
	if len(rep.DeletedBackupFiles) != 1 || rep.DeletedBackupFiles[0] != "old.db" ||
		len(rep.RetainedBackupFiles) != 1 || rep.RetainedBackupFiles[0] != "new.db" {
		t.Fatalf("unexpected basename-only purge backup report: %+v", rep)
	}

	// Unreadable backup directory (non-ErrNotExist: regular file instead of directory) must return error.
	badBackupPath := filepath.Join(tmp, "not_a_dir")
	if err := os.WriteFile(badBackupPath, []byte("x"), 0o600); err != nil {
		t.Fatalf("write bad backup file: %v", err)
	}
	stBad, err := storage.Open(ctx, filepath.Join(tmp, "bad_bkp.db"), badBackupPath)
	if err != nil {
		t.Fatalf("open stBad: %v", err)
	}
	defer func() { _ = stBad.Close() }()
	if _, err := stBad.Migrate(ctx, storage.DefaultMigrations); err != nil {
		t.Fatalf("migrate stBad: %v", err)
	}
	if _, err := stBad.PreviewPurge(ctx, now, storage.DefaultRetentionPolicy()); err == nil {
		t.Fatal("expected PreviewPurge to return error when backupDir is not a readable directory")
	}
	if _, err := stBad.Purge(ctx, now, storage.DefaultRetentionPolicy(), false); err == nil {
		t.Fatal("expected Purge to return error when backupDir is not a readable directory")
	}
}
