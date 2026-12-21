package storage

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"time"
)

var (
	// ErrDeviceProtected is returned when attempting to delete a known device or
	// a device still referenced as merged_into by another record.
	ErrDeviceProtected = errors.New("device is protected and cannot be deleted")
)

// CleanupStaleDevicesReport summarizes removed unknown stale/offline devices.
type CleanupStaleDevicesReport struct {
	ExecutedAt                string `json:"executed_at"`
	DeletedDevices            int64  `json:"deleted_devices"`
	DeletedAddresses          int64  `json:"deleted_addresses"`
	DeletedObservations       int64  `json:"deleted_observations"`
	RetainedKnownOrNamedNote  string `json:"retained_known_or_named_note"`
}

// DeleteNetworkReport summarizes deletion of one network profile and its history.
type DeleteNetworkReport struct {
	ExecutedAt            string `json:"executed_at"`
	NetworkID             string `json:"network_id"`
	DeletedDevices        int64  `json:"deleted_devices"`
	DeletedScanRuns       int64  `json:"deleted_scan_runs"`
	DeletedEvents         int64  `json:"deleted_events"`
	DeletedCameraFindings int64  `json:"deleted_camera_findings"`
}

// ResetStorageReport summarizes a full erase of scan data and optional backup/export files.
type ResetStorageReport struct {
	ExecutedAt            string   `json:"executed_at"`
	DeletedNetworks       int64    `json:"deleted_networks"`
	DeletedDevices        int64    `json:"deleted_devices"`
	DeletedScanRuns       int64    `json:"deleted_scan_runs"`
	DeletedEvents         int64    `json:"deleted_events"`
	DeletedCameraFindings int64    `json:"deleted_camera_findings"`
	DeletedBackupFiles    []string `json:"deleted_backup_files"`
	DeletedExportFiles    []string `json:"deleted_export_files"`
	Warnings              []string `json:"warnings"`
}

// CleanupStaleDevices deletes unknown, unnamed, stale/offline devices that are not
// referenced by merged tombstones, strictly preserving known and custom-named devices.
func (s *Store) CleanupStaleDevices(ctx context.Context, now time.Time) (CleanupStaleDevicesReport, error) {
	report := CleanupStaleDevicesReport{
		ExecutedAt:               now.UTC().Format(time.RFC3339),
		RetainedKnownOrNamedNote: "known devices, custom-named devices, and merge-referenced records are retained",
	}

	tx, err := s.writer.BeginTx(ctx, nil)
	if err != nil {
		return report, err
	}
	defer func() { _ = tx.Rollback() }()

	const eligibleSubquery = `
		SELECT device_id FROM devices
		WHERE trust_state = 'unknown'
		  AND (custom_name IS NULL OR TRIM(custom_name) = '')
		  AND status IN ('stale', 'offline')
		  AND merged_into IS NULL
		  AND NOT EXISTS (SELECT 1 FROM devices AS child WHERE child.merged_into = devices.device_id)`

	resAddr, err := tx.ExecContext(ctx,
		"DELETE FROM device_addresses WHERE device_id IN ("+eligibleSubquery+")")
	if err != nil {
		return report, err
	}
	report.DeletedAddresses, _ = resAddr.RowsAffected()

	resObs, err := tx.ExecContext(ctx,
		"DELETE FROM device_observations WHERE device_id IN ("+eligibleSubquery+")")
	if err != nil {
		return report, err
	}
	report.DeletedObservations, _ = resObs.RowsAffected()

	resDev, err := tx.ExecContext(ctx,
		"DELETE FROM devices WHERE device_id IN ("+eligibleSubquery+")")
	if err != nil {
		return report, err
	}
	report.DeletedDevices, _ = resDev.RowsAffected()

	if err := tx.Commit(); err != nil {
		return report, err
	}
	if _, err := s.writer.ExecContext(ctx, "PRAGMA wal_checkpoint(TRUNCATE)"); err != nil {
		return report, fmt.Errorf("wal_checkpoint(TRUNCATE): %w", err)
	}
	return report, nil
}

// DeleteDevice removes a single non-known device not referenced by another row's merged_into.
func (s *Store) DeleteDevice(ctx context.Context, deviceID string) error {
	deviceID = strings.TrimSpace(deviceID)
	if deviceID == "" {
		return ErrDeviceNotFound
	}
	tx, err := s.writer.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	var trustState string
	if err := tx.QueryRowContext(ctx,
		"SELECT trust_state FROM devices WHERE device_id = ?", deviceID,
	).Scan(&trustState); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return ErrDeviceNotFound
		}
		return err
	}
	if trustState == "known" {
		return fmt.Errorf("%w: known_device_protected", ErrDeviceProtected)
	}

	var refCount int
	if err := tx.QueryRowContext(ctx,
		"SELECT COUNT(*) FROM devices WHERE merged_into = ?", deviceID,
	).Scan(&refCount); err != nil {
		return err
	}
	if refCount > 0 {
		return fmt.Errorf("%w: referenced_by_merged_tombstone", ErrDeviceProtected)
	}

	if _, err := tx.ExecContext(ctx, "DELETE FROM devices WHERE device_id = ?", deviceID); err != nil {
		return err
	}
	if err := tx.Commit(); err != nil {
		return err
	}
	if _, err := s.writer.ExecContext(ctx, "PRAGMA wal_checkpoint(TRUNCATE)"); err != nil {
		return fmt.Errorf("wal_checkpoint(TRUNCATE): %w", err)
	}
	return nil
}

// DeleteNetworkProfile deletes one network profile and all associated records inside one transaction.
func (s *Store) DeleteNetworkProfile(ctx context.Context, networkID string, now time.Time) (DeleteNetworkReport, error) {
	networkID = strings.TrimSpace(networkID)
	if networkID == "" {
		return DeleteNetworkReport{}, ErrNetworkNotFound
	}
	report := DeleteNetworkReport{
		ExecutedAt: now.UTC().Format(time.RFC3339),
		NetworkID:  networkID,
	}

	tx, err := s.writer.BeginTx(ctx, nil)
	if err != nil {
		return report, err
	}
	defer func() { _ = tx.Rollback() }()

	var exists string
	if err := tx.QueryRowContext(ctx,
		"SELECT network_id FROM network_profiles WHERE network_id = ?", networkID,
	).Scan(&exists); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return report, ErrNetworkNotFound
		}
		return report, err
	}

	if res, err := tx.ExecContext(ctx, "DELETE FROM camera_findings WHERE network_id = ?", networkID); err != nil {
		return report, err
	} else {
		report.DeletedCameraFindings, _ = res.RowsAffected()
	}
	if res, err := tx.ExecContext(ctx, "DELETE FROM events WHERE network_id = ?", networkID); err != nil {
		return report, err
	} else {
		report.DeletedEvents, _ = res.RowsAffected()
	}
	if res, err := tx.ExecContext(ctx, "DELETE FROM scan_runs WHERE network_id = ?", networkID); err != nil {
		return report, err
	} else {
		report.DeletedScanRuns, _ = res.RowsAffected()
	}
	// Clear self-referencing merged_into pointers within the network before deleting device rows.
	if _, err := tx.ExecContext(ctx, "UPDATE devices SET merged_into = NULL WHERE network_id = ?", networkID); err != nil {
		return report, err
	}
	if res, err := tx.ExecContext(ctx, "DELETE FROM devices WHERE network_id = ?", networkID); err != nil {
		return report, err
	} else {
		report.DeletedDevices, _ = res.RowsAffected()
	}
	if _, err := tx.ExecContext(ctx, "DELETE FROM network_profiles WHERE network_id = ?", networkID); err != nil {
		return report, err
	}

	if err := tx.Commit(); err != nil {
		return report, err
	}
	if _, err := s.writer.ExecContext(ctx, "PRAGMA wal_checkpoint(TRUNCATE)"); err != nil {
		return report, fmt.Errorf("wal_checkpoint(TRUNCATE): %w", err)
	}
	return report, nil
}

// ResetAllData erases all scan data tables (preserving schema_migrations and meta.ssid_hmac_key),
// checkpoints/truncates the WAL, and optionally removes backup (.db) and export (.json/.csv) files.
// File-system errors are surfaced in report.Warnings rather than silently ignored.
func (s *Store) ResetAllData(ctx context.Context, now time.Time, deleteBackups, deleteExports bool) (ResetStorageReport, error) {
	report := ResetStorageReport{
		ExecutedAt:         now.UTC().Format(time.RFC3339),
		DeletedBackupFiles: []string{},
		DeletedExportFiles: []string{},
		Warnings:           []string{},
	}

	tx, err := s.writer.BeginTx(ctx, nil)
	if err != nil {
		return report, err
	}
	defer func() { _ = tx.Rollback() }()

	if res, err := tx.ExecContext(ctx, "DELETE FROM camera_findings"); err != nil {
		return report, err
	} else {
		report.DeletedCameraFindings, _ = res.RowsAffected()
	}
	if res, err := tx.ExecContext(ctx, "DELETE FROM events"); err != nil {
		return report, err
	} else {
		report.DeletedEvents, _ = res.RowsAffected()
	}
	if _, err := tx.ExecContext(ctx, "DELETE FROM device_observations"); err != nil {
		return report, err
	}
	if res, err := tx.ExecContext(ctx, "DELETE FROM scan_runs"); err != nil {
		return report, err
	} else {
		report.DeletedScanRuns, _ = res.RowsAffected()
	}
	if _, err := tx.ExecContext(ctx, "DELETE FROM device_addresses"); err != nil {
		return report, err
	}
	if _, err := tx.ExecContext(ctx, "UPDATE devices SET merged_into = NULL"); err != nil {
		return report, err
	}
	if res, err := tx.ExecContext(ctx, "DELETE FROM devices"); err != nil {
		return report, err
	} else {
		report.DeletedDevices, _ = res.RowsAffected()
	}
	if _, err := tx.ExecContext(ctx, "DELETE FROM muted_fingerprints"); err != nil {
		return report, err
	}
	if res, err := tx.ExecContext(ctx, "DELETE FROM network_profiles"); err != nil {
		return report, err
	} else {
		report.DeletedNetworks, _ = res.RowsAffected()
	}

	if err := tx.Commit(); err != nil {
		return report, err
	}
	if _, err := s.writer.ExecContext(ctx, "PRAGMA wal_checkpoint(TRUNCATE)"); err != nil {
		return report, fmt.Errorf("wal_checkpoint(TRUNCATE): %w", err)
	}

	if deleteBackups {
		deleted, warns := removeFilesBySuffix(s.backupDir, []string{".db"})
		report.DeletedBackupFiles = deleted
		report.Warnings = append(report.Warnings, warns...)
	}
	if deleteExports {
		exportDir := filepath.Join(filepath.Dir(s.path), "exports")
		deleted, warns := removeFilesBySuffix(exportDir, []string{".json", ".csv"})
		report.DeletedExportFiles = deleted
		report.Warnings = append(report.Warnings, warns...)
	}
	return report, nil
}

// removeFilesBySuffix deletes matching files inside dir, returning basenames only (never full OS paths)
// and reporting any ReadDir/Remove errors explicitly in warnings.
func removeFilesBySuffix(dir string, suffixes []string) (deleted []string, warnings []string) {
	deleted = []string{}
	warnings = []string{}
	info, err := os.Stat(dir)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return deleted, warnings
		}
		warnings = append(warnings, fmt.Sprintf("stat %s: %v", filepath.Base(dir), err))
		return deleted, warnings
	}
	if !info.IsDir() {
		warnings = append(warnings, fmt.Sprintf("%s is not a directory", filepath.Base(dir)))
		return deleted, warnings
	}
	entries, err := os.ReadDir(dir)
	if err != nil {
		warnings = append(warnings, fmt.Sprintf("read %s: %v", filepath.Base(dir), err))
		return deleted, warnings
	}
	for _, e := range entries {
		if e.IsDir() {
			continue
		}
		name := e.Name()
		lower := strings.ToLower(name)
		matched := false
		for _, sfx := range suffixes {
			if strings.HasSuffix(lower, sfx) {
				matched = true
				break
			}
		}
		if !matched {
			continue
		}
		if err := os.Remove(filepath.Join(dir, name)); err != nil {
			warnings = append(warnings, fmt.Sprintf("remove %s: %v", name, err))
			continue
		}
		deleted = append(deleted, name)
	}
	return deleted, warnings
}
