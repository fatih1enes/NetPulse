//go:build windows

package sidecar_test

import (
	"errors"
	"os"
	"path/filepath"
	"testing"

	"netpulse/engine/internal/sidecar"
)

func TestS03GlobalMutexAndLockFileExFallback(t *testing.T) {
	t.Run("GlobalMutexStandardUser", func(t *testing.T) {
		dbPath := filepath.Join(t.TempDir(), "s03_mutex.db")
		l1, err := sidecar.AcquireGlobalMutex(dbPath)
		if err != nil {
			t.Fatalf("standard-user Global\\ mutex acquire failed: %v", err)
		}
		t.Logf("Global mutex acquired without admin: %s", l1.Mechanism())

		l2, err := sidecar.AcquireGlobalMutex(dbPath)
		if !errors.Is(err, sidecar.ErrAlreadyRunning) {
			if l2 != nil {
				_ = l2.Release()
			}
			t.Fatalf("expected ErrAlreadyRunning on second Global\\ mutex, got l2=%v err=%v", l2, err)
		}
		if err := l1.Release(); err != nil {
			t.Fatalf("release mutex: %v", err)
		}
	})

	t.Run("LockFileExFallbackWithShareFlags", func(t *testing.T) {
		dbPath := filepath.Join(t.TempDir(), "s03_lockfile.db")
		l1, err := sidecar.AcquireFileLockFallback(dbPath)
		if err != nil {
			t.Fatalf("AcquireFileLockFallback failed: %v", err)
		}
		t.Logf("LockFileEx fallback acquired: %s", l1.Mechanism())

		l2, err := sidecar.AcquireFileLockFallback(dbPath)
		if !errors.Is(err, sidecar.ErrAlreadyRunning) {
			if l2 != nil {
				_ = l2.Release()
			}
			t.Fatalf("expected ErrAlreadyRunning on second LockFileEx, got l2=%v err=%v", l2, err)
		}
		// Verify lock file can still be opened for read/metadata due to FILE_SHARE_* flags.
		if _, err := os.Stat(dbPath + ".lock"); err != nil {
			t.Fatalf("stat lock file while held: %v", err)
		}
		if err := l1.Release(); err != nil {
			t.Fatalf("release LockFileEx: %v", err)
		}
		l3, err := sidecar.AcquireFileLockFallback(dbPath)
		if err != nil {
			t.Fatalf("re-acquire LockFileEx after release failed: %v", err)
		}
		_ = l3.Release()
	})
}
