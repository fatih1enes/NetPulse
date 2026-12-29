package storage

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"time"
)

const (
	// DefaultRetentionDays is the locked 30-day default retention window.
	DefaultRetentionDays = 30
	// DefaultRandomMACRetentionDays applies a stricter TTL to ephemeral LAA unknown devices.
	DefaultRandomMACRetentionDays = 7
)

// expiredRandomDevice selects anonymous randomized-MAC devices past their TTL. Devices the
// user named are kept, as are devices other records were merged into.
const expiredRandomDevice = `mac_is_laa = 1
	AND trust_state = 'unknown'
	AND COALESCE(custom_name, '') = ''
	AND merged_into IS NULL
	AND last_seen_at < ?
	AND NOT EXISTS (SELECT 1 FROM devices AS child WHERE child.merged_into = devices.device_id)`

// RetentionPolicy configures data retention and purge windows.
type RetentionPolicy struct {
	StandardDays  int
	RandomMACDays int
}

// DefaultRetentionPolicy returns the spec's 30-day standard / 7-day LAA policy.
func DefaultRetentionPolicy() RetentionPolicy {
	return RetentionPolicy{
		StandardDays:  DefaultRetentionDays,
		RandomMACDays: DefaultRandomMACRetentionDays,
	}
}

// ExportBundle is a single-call JSON export of stored NetPulse state.
type ExportBundle struct {
	ExportedAt      string           `json:"exported_at"`
	SchemaVersion   int              `json:"schema_version"`
	NetworkProfiles []map[string]any `json:"network_profiles"`
	Devices         []map[string]any `json:"devices"`
	DeviceAddresses []map[string]any `json:"device_addresses"`
	Events          []map[string]any `json:"events"`
	ScanRuns        []map[string]any `json:"scan_runs"`
	CameraFindings  []map[string]any `json:"camera_findings"`
}

// PurgeReport explicitly lists deleted records/backups and retained copies.
type PurgeReport struct {
	ExecutedAt            string   `json:"executed_at"`
	StandardCutoff        string   `json:"standard_cutoff"`
	RandomMACCutoff       string   `json:"random_mac_cutoff"`
	DeletedEvents         int64    `json:"deleted_events"`
	DeletedObservations   int64    `json:"deleted_observations"`
	DeletedScanRuns       int64    `json:"deleted_scan_runs"`
	DeletedCameraFindings int64    `json:"deleted_camera_findings"`
	DeletedRandomDevices  int64    `json:"deleted_random_devices"`
	DeletedBackupFiles    []string `json:"deleted_backup_files"`
	RetainedBackupFiles   []string `json:"retained_backup_files"`
	RetainedTablesNote    string   `json:"retained_tables_note"`
}

// ExportJSON returns a complete JSON snapshot of the database using the reader pool.
func (s *Store) ExportJSON(ctx context.Context) ([]byte, error) {
	ver, err := s.SchemaVersion(ctx)
	if err != nil {
		return nil, err
	}
	queryTable := func(q string) ([]map[string]any, error) {
		rows, err := s.reader.QueryContext(ctx, q)
		if err != nil {
			return nil, err
		}
		defer func() { _ = rows.Close() }()
		cols, err := rows.Columns()
		if err != nil {
			return nil, err
		}
		out := make([]map[string]any, 0)
		for rows.Next() {
			vals := make([]any, len(cols))
			ptrs := make([]any, len(cols))
			for i := range vals {
				ptrs[i] = &vals[i]
			}
			if err := rows.Scan(ptrs...); err != nil {
				return nil, err
			}
			m := make(map[string]any, len(cols))
			for i, c := range cols {
				if b, ok := vals[i].([]byte); ok {
					m[c] = string(b)
				} else {
					m[c] = vals[i]
				}
			}
			out = append(out, m)
		}
		return out, rows.Err()
	}

	profiles, err := queryTable("SELECT * FROM network_profiles ORDER BY network_id")
	if err != nil {
		return nil, err
	}
	devices, err := queryTable("SELECT * FROM devices ORDER BY device_id")
	if err != nil {
		return nil, err
	}
	addrs, err := queryTable("SELECT * FROM device_addresses ORDER BY id")
	if err != nil {
		return nil, err
	}
	events, err := queryTable("SELECT * FROM events ORDER BY seq")
	if err != nil {
		return nil, err
	}
	scans, err := queryTable("SELECT * FROM scan_runs ORDER BY started_at")
	if err != nil {
		return nil, err
	}
	cameraFindings, err := queryTable("SELECT * FROM camera_findings ORDER BY observed_at, finding_id")
	if err != nil {
		return nil, err
	}

	bundle := ExportBundle{
		ExportedAt:      time.Now().UTC().Format(time.RFC3339),
		SchemaVersion:   ver,
		NetworkProfiles: profiles,
		Devices:         devices,
		DeviceAddresses: addrs,
		Events:          events,
		ScanRuns:        scans,
		CameraFindings:  cameraFindings,
	}
	return json.MarshalIndent(bundle, "", "  ")
}

// PurgePreview reports how many expired records and backups would be deleted by Purge.
type PurgePreview struct {
	StandardCutoff        string   `json:"standard_cutoff"`
	RandomMACCutoff       string   `json:"random_mac_cutoff"`
	ExpiredEvents         int64    `json:"expired_events"`
	ExpiredObservations   int64    `json:"expired_observations"`
	ExpiredScanRuns       int64    `json:"expired_scan_runs"`
	ExpiredCameraFindings int64    `json:"expired_camera_findings"`
	ExpiredRandomDevices  int64    `json:"expired_random_devices"`
	ExpiredBackupFiles    []string `json:"expired_backup_files"`
	RetainedBackupFiles   []string `json:"retained_backup_files"`
	RetainedTablesNote    string   `json:"retained_tables_note"`
}

// PreviewPurge counts expired records using the read-only reader pool without deleting anything.
func (s *Store) PreviewPurge(ctx context.Context, now time.Time, policy RetentionPolicy) (PurgePreview, error) {
	if policy.StandardDays <= 0 {
		policy.StandardDays = DefaultRetentionDays
	}
	if policy.RandomMACDays <= 0 {
		policy.RandomMACDays = DefaultRandomMACRetentionDays
	}
	stdCutoff := now.UTC().AddDate(0, 0, -policy.StandardDays)
	laaCutoff := now.UTC().AddDate(0, 0, -policy.RandomMACDays)
	stdStr := stdCutoff.Format(time.RFC3339Nano)
	laaStr := laaCutoff.Format(time.RFC3339Nano)

	prev := PurgePreview{
		StandardCutoff:      stdStr,
		RandomMACCutoff:     laaStr,
		ExpiredBackupFiles:  []string{},
		RetainedBackupFiles: []string{},
		RetainedTablesNote:  "known/ignored devices, network_profiles, and active merged tombstones are retained unless explicitly erased",
	}
	queryCount := func(query string, args ...any) (int64, error) {
		var c int64
		if err := s.reader.QueryRowContext(ctx, query, args...).Scan(&c); err != nil {
			return 0, err
		}
		return c, nil
	}
	var err error
	if prev.ExpiredEvents, err = queryCount("SELECT COUNT(*) FROM events WHERE observed_at < ?", stdStr); err != nil {
		return prev, err
	}
	if prev.ExpiredObservations, err = queryCount("SELECT COUNT(*) FROM device_observations WHERE observed_at < ?", stdStr); err != nil {
		return prev, err
	}
	if prev.ExpiredScanRuns, err = queryCount("SELECT COUNT(*) FROM scan_runs WHERE started_at < ?", stdStr); err != nil {
		return prev, err
	}
	if prev.ExpiredCameraFindings, err = queryCount("SELECT COUNT(*) FROM camera_findings WHERE observed_at < ?", stdStr); err != nil {
		return prev, err
	}
	if prev.ExpiredRandomDevices, err = queryCount(
		"SELECT COUNT(*) FROM devices WHERE "+expiredRandomDevice,
		laaStr,
	); err != nil {
		return prev, err
	}
	entries, err := readBackupDirEntries(s.backupDir)
	if err != nil {
		return prev, err
	}
	for _, e := range entries {
		if e.IsDir() || !strings.HasSuffix(e.Name(), ".db") {
			continue
		}
		name := e.Name()
		info, statErr := e.Info()
		if statErr != nil {
			prev.RetainedBackupFiles = append(prev.RetainedBackupFiles, name)
			continue
		}
		if info.ModTime().UTC().Before(stdCutoff) {
			prev.ExpiredBackupFiles = append(prev.ExpiredBackupFiles, name)
		} else {
			prev.RetainedBackupFiles = append(prev.RetainedBackupFiles, name)
		}
	}
	return prev, nil
}

// Purge deletes expired records and expired backup files, reporting both deleted and retained items.
func (s *Store) Purge(ctx context.Context, now time.Time, policy RetentionPolicy, deleteBackups bool) (PurgeReport, error) {
	if policy.StandardDays <= 0 {
		policy.StandardDays = DefaultRetentionDays
	}
	if policy.RandomMACDays <= 0 {
		policy.RandomMACDays = DefaultRandomMACRetentionDays
	}
	stdCutoff := now.UTC().AddDate(0, 0, -policy.StandardDays)
	laaCutoff := now.UTC().AddDate(0, 0, -policy.RandomMACDays)
	stdStr := stdCutoff.Format(time.RFC3339Nano)
	laaStr := laaCutoff.Format(time.RFC3339Nano)

	report := PurgeReport{
		ExecutedAt:         now.UTC().Format(time.RFC3339),
		StandardCutoff:     stdStr,
		RandomMACCutoff:    laaStr,
		DeletedBackupFiles: []string{},
		RetainedBackupFiles: []string{},
		RetainedTablesNote: "known/ignored devices, network_profiles, and active merged tombstones are retained unless explicitly erased",
	}

	tx, err := s.writer.BeginTx(ctx, nil)
	if err != nil {
		return report, err
	}
	execCount := func(query string, args ...any) (int64, error) {
		res, err := tx.ExecContext(ctx, query, args...)
		if err != nil {
			return 0, err
		}
		return res.RowsAffected()
	}

	if report.DeletedEvents, err = execCount("DELETE FROM events WHERE observed_at < ?", stdStr); err != nil {
		_ = tx.Rollback()
		return report, err
	}
	if report.DeletedObservations, err = execCount("DELETE FROM device_observations WHERE observed_at < ?", stdStr); err != nil {
		_ = tx.Rollback()
		return report, err
	}
	if report.DeletedScanRuns, err = execCount("DELETE FROM scan_runs WHERE started_at < ?", stdStr); err != nil {
		_ = tx.Rollback()
		return report, err
	}
	if report.DeletedCameraFindings, err = execCount("DELETE FROM camera_findings WHERE observed_at < ?", stdStr); err != nil {
		_ = tx.Rollback()
		return report, err
	}
	// Aggressive TTL for ephemeral unknown randomized-MAC devices not referenced by merge.
	if report.DeletedRandomDevices, err = execCount(
		"DELETE FROM devices WHERE "+expiredRandomDevice,
		laaStr,
	); err != nil {
		_ = tx.Rollback()
		return report, err
	}
	if err := tx.Commit(); err != nil {
		return report, err
	}

	// Report backup file retention explicitly (basename only — never leak full OS paths).
	entries, err := readBackupDirEntries(s.backupDir)
	if err != nil {
		return report, err
	}
	for _, e := range entries {
		if e.IsDir() || !strings.HasSuffix(e.Name(), ".db") {
			continue
		}
		name := e.Name()
		full := filepath.Join(s.backupDir, name)
		info, statErr := e.Info()
		if statErr != nil {
			report.RetainedBackupFiles = append(report.RetainedBackupFiles, name)
			continue
		}
		if deleteBackups && info.ModTime().UTC().Before(stdCutoff) {
			if err := os.Remove(full); err != nil {
				return report, fmt.Errorf("remove expired backup %s: %w", name, err)
			}
			report.DeletedBackupFiles = append(report.DeletedBackupFiles, name)
		} else {
			report.RetainedBackupFiles = append(report.RetainedBackupFiles, name)
		}
	}

	// Truncate the WAL after deleting expired records so purged data does not linger in -wal.
	if _, err := s.writer.ExecContext(ctx, "PRAGMA wal_checkpoint(TRUNCATE)"); err != nil {
		return report, fmt.Errorf("wal_checkpoint(TRUNCATE): %w", err)
	}
	return report, nil
}

func readBackupDirEntries(dir string) ([]os.DirEntry, error) {
	info, err := os.Stat(dir)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return nil, nil
		}
		return nil, fmt.Errorf("stat backup directory: %w", err)
	}
	if !info.IsDir() {
		return nil, fmt.Errorf("backup directory path %q is not a directory", filepath.Base(dir))
	}
	entries, err := os.ReadDir(dir)
	if err != nil {
		return nil, fmt.Errorf("read backup directory: %w", err)
	}
	return entries, nil
}
