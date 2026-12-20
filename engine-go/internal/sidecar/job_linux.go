//go:build linux

package sidecar

import "syscall"

// JobGuard on Linux configures process-group cleanup semantics.
type JobGuard struct{}

// NewKillOnCloseJob returns a lightweight process-group guard on Linux.
func NewKillOnCloseJob() (*JobGuard, error) {
	return &JobGuard{}, nil
}

// ConfigureProcessGroup sets Setpgid on SysProcAttr for clean subtree termination.
func ConfigureProcessGroup() *syscall.SysProcAttr {
	return &syscall.SysProcAttr{Setpgid: true}
}

// Close satisfies the cross-platform JobGuard lifecycle.
func (j *JobGuard) Close() error {
	return nil
}
