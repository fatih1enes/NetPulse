package storage

import (
	"context"
	"database/sql"
	"fmt"
	"os"
	"path/filepath"

	"modernc.org/sqlite"
)

// BackupResult records the verified backup file path and method used.
type BackupResult struct {
	Path      string `json:"path"`
	Method    string `json:"method"` // sqlite_online_backup_api | vacuum_into
	Integrity string `json:"integrity"`
	SizeBytes int64  `json:"size_bytes"`
}

type onlineBackuper interface {
	NewBackup(dstURI string) (*sqlite.Backup, error)
}

// OnlineBackup creates a consistent live backup without raw file copying.
// Uses modernc.org/sqlite's native Online Backup API, verifies PRAGMA integrity_check,
// and atomically replaces destPath.
func (s *Store) OnlineBackup(ctx context.Context, destPath string) (BackupResult, error) {
	absDest, err := filepath.Abs(filepath.Clean(destPath))
	if err != nil {
		return BackupResult{}, err
	}
	if err := os.MkdirAll(filepath.Dir(absDest), 0o700); err != nil {
		return BackupResult{}, err
	}

	tmpFile, err := os.CreateTemp(filepath.Dir(absDest), ".netpulse_backup_*.db")
	if err != nil {
		return BackupResult{}, err
	}
	tmpPath := tmpFile.Name()
	_ = tmpFile.Close()
	defer func() {
		_ = os.Remove(tmpPath)
		_ = os.Remove(tmpPath + "-wal")
		_ = os.Remove(tmpPath + "-shm")
	}()

	dstURI, err := buildBackupSQLiteURI(tmpPath)
	if err != nil {
		return BackupResult{}, err
	}

	conn, err := s.writer.Conn(ctx)
	if err != nil {
		return BackupResult{}, err
	}
	defer func() { _ = conn.Close() }()

	usedMethod := "sqlite_online_backup_api"
	err = conn.Raw(func(driverConn any) (rawErr error) {
		bkr, ok := driverConn.(onlineBackuper)
		if !ok {
			return errBackupAPIUnavailable
		}
		b, err := bkr.NewBackup(dstURI)
		if err != nil {
			return err
		}
		defer func() {
			if finErr := b.Finish(); finErr != nil && rawErr == nil {
				rawErr = fmt.Errorf("backup finish: %w", finErr)
			}
		}()
		for {
			more, err := b.Step(64)
			if err != nil {
				return err
			}
			if !more {
				break
			}
		}
		return nil
	})
	if err != nil {
		return BackupResult{}, fmt.Errorf("online backup failed: %w", err)
	}

	// Online backup copies page-1 WAL header bytes from the source WAL DB; explicitly
	// switch the temporary backup file to DELETE journal mode so it is self-contained.
	if err := ensureDeleteJournalMode(ctx, tmpPath); err != nil {
		return BackupResult{}, fmt.Errorf("switch backup journal_mode=DELETE failed: %w", err)
	}

	if err := VerifyIntegrity(ctx, tmpPath); err != nil {
		return BackupResult{}, fmt.Errorf("backup integrity check failed: %w", err)
	}

	if err := os.Rename(tmpPath, absDest); err != nil {
		return BackupResult{}, fmt.Errorf("atomic backup rename failed: %w", err)
	}
	info, err := os.Stat(absDest)
	if err != nil {
		return BackupResult{}, err
	}
	return BackupResult{
		Path:      absDest,
		Method:    usedMethod,
		Integrity: "ok",
		SizeBytes: info.Size(),
	}, nil
}

var errBackupAPIUnavailable = fmt.Errorf("modernc/sqlite online Backup API unavailable on driver connection")

func ensureDeleteJournalMode(ctx context.Context, dbPath string) error {
	uri, err := buildBackupSQLiteURI(dbPath)
	if err != nil {
		return err
	}
	db, err := sql.Open("sqlite", uri)
	if err != nil {
		return err
	}
	defer func() { _ = db.Close() }()

	var mode string
	if err := db.QueryRowContext(ctx, "PRAGMA journal_mode = DELETE").Scan(&mode); err != nil {
		return err
	}
	return nil
}

// VerifyIntegrity opens path read-only and executes PRAGMA integrity_check.
func VerifyIntegrity(ctx context.Context, dbPath string) error {
	uri, err := buildSQLiteURI(dbPath, true)
	if err != nil {
		return err
	}
	db, err := sql.Open("sqlite", uri)
	if err != nil {
		return err
	}
	defer func() { _ = db.Close() }()

	var result string
	if err := db.QueryRowContext(ctx, "PRAGMA integrity_check").Scan(&result); err != nil {
		return err
	}
	if result != "ok" {
		return fmt.Errorf("PRAGMA integrity_check returned %q", result)
	}
	return nil
}
