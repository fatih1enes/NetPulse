//go:build windows

package sidecar

import (
	"errors"
	"fmt"
	"path/filepath"

	"golang.org/x/sys/windows"
)

const globalMutexPrefix = `Global\NetPulseEngine_DB_`

type windowsMutexLock struct {
	handle windows.Handle
	name   string
}

func (l *windowsMutexLock) Mechanism() string {
	return "windows_global_mutex:" + l.name
}

func (l *windowsMutexLock) Release() error {
	if l.handle == 0 {
		return nil
	}
	err := windows.CloseHandle(l.handle)
	l.handle = 0
	return err
}

type windowsFileLock struct {
	handle windows.Handle
	path   string
}

func (l *windowsFileLock) Mechanism() string {
	return "windows_lockfileex:" + l.path
}

func (l *windowsFileLock) Release() error {
	if l.handle == 0 {
		return nil
	}
	var ol windows.Overlapped
	_ = windows.UnlockFileEx(l.handle, 0, 1, 0, &ol)
	err := windows.CloseHandle(l.handle)
	l.handle = 0
	return err
}

// AcquireGlobalMutex attempts to acquire Global\NetPulseEngine_DB_<sha256>.
// ERROR_ALREADY_EXISTS and ERROR_ACCESS_DENIED deterministically map to ErrAlreadyRunning.
func AcquireGlobalMutex(dbPath string) (InstanceLock, error) {
	name := globalMutexPrefix + NormalizedDBLockKey(dbPath)
	utf16Name, err := windows.UTF16PtrFromString(name)
	if err != nil {
		return nil, err
	}
	handle, err := windows.CreateMutex(nil, true, utf16Name)
	if errors.Is(err, windows.ERROR_ALREADY_EXISTS) {
		if handle != 0 {
			_ = windows.CloseHandle(handle)
		}
		return nil, ErrAlreadyRunning
	}
	if errors.Is(err, windows.ERROR_ACCESS_DENIED) {
		return nil, ErrAlreadyRunning
	}
	if err != nil {
		return nil, fmt.Errorf("CreateMutex(%s): %w", name, err)
	}
	return &windowsMutexLock{handle: handle, name: name}, nil
}

// AcquireFileLockFallback acquires an exclusive non-blocking LockFileEx lock on
// `<dbPath>.lock` opened with FILE_SHARE_READ|FILE_SHARE_WRITE|FILE_SHARE_DELETE (S-03 fallback).
func AcquireFileLockFallback(dbPath string) (InstanceLock, error) {
	lockPath := filepath.Clean(dbPath) + ".lock"
	utf16Path, err := windows.UTF16PtrFromString(lockPath)
	if err != nil {
		return nil, err
	}
	shareMode := uint32(windows.FILE_SHARE_READ | windows.FILE_SHARE_WRITE | windows.FILE_SHARE_DELETE)
	handle, err := windows.CreateFile(
		utf16Path,
		windows.GENERIC_READ|windows.GENERIC_WRITE,
		shareMode,
		nil,
		windows.OPEN_ALWAYS,
		windows.FILE_ATTRIBUTE_NORMAL,
		0,
	)
	if err != nil {
		return nil, fmt.Errorf("CreateFile(%s): %w", lockPath, err)
	}
	var ol windows.Overlapped
	err = windows.LockFileEx(
		handle,
		windows.LOCKFILE_EXCLUSIVE_LOCK|windows.LOCKFILE_FAIL_IMMEDIATELY,
		0,
		1,
		0,
		&ol,
	)
	if err != nil {
		_ = windows.CloseHandle(handle)
		if errors.Is(err, windows.ERROR_LOCK_VIOLATION) {
			return nil, ErrAlreadyRunning
		}
		return nil, fmt.Errorf("LockFileEx(%s): %w", lockPath, err)
	}
	return &windowsFileLock{handle: handle, path: lockPath}, nil
}

// AcquireInstanceLock prefers the Windows Global\ mutex and falls back to
// LockFileEx only if creating the global mutex fails for a reason other than ErrAlreadyRunning.
func AcquireInstanceLock(dbPath string) (InstanceLock, error) {
	lock, err := AcquireGlobalMutex(dbPath)
	if err == nil {
		return lock, nil
	}
	if errors.Is(err, ErrAlreadyRunning) {
		return nil, ErrAlreadyRunning
	}
	return AcquireFileLockFallback(dbPath)
}
