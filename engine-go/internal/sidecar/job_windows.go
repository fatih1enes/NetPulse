//go:build windows

package sidecar

import (
	"fmt"
	"unsafe"

	"golang.org/x/sys/windows"
)

// JobGuard holds a Windows Job Object configured with KILL_ON_JOB_CLOSE.
type JobGuard struct {
	handle windows.Handle
}

// NewKillOnCloseJob creates a Windows Job Object that terminates assigned
// processes automatically when the handle closes.
func NewKillOnCloseJob() (*JobGuard, error) {
	handle, err := windows.CreateJobObject(nil, nil)
	if err != nil {
		return nil, fmt.Errorf("CreateJobObject: %w", err)
	}
	var info windows.JOBOBJECT_EXTENDED_LIMIT_INFORMATION
	info.BasicLimitInformation.LimitFlags = windows.JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
	_, err = windows.SetInformationJobObject(
		handle,
		windows.JobObjectExtendedLimitInformation,
		uintptr(unsafe.Pointer(&info)),
		uint32(unsafe.Sizeof(info)),
	)
	if err != nil {
		_ = windows.CloseHandle(handle)
		return nil, fmt.Errorf("SetInformationJobObject: %w", err)
	}
	return &JobGuard{handle: handle}, nil
}

// AssignProcess assigns the specified process handle to this Job Object.
func (j *JobGuard) AssignProcess(proc windows.Handle) error {
	if j == nil || j.handle == 0 {
		return nil
	}
	return windows.AssignProcessToJobObject(j.handle, proc)
}

// Close closes the Job Object handle.
func (j *JobGuard) Close() error {
	if j == nil || j.handle == 0 {
		return nil
	}
	err := windows.CloseHandle(j.handle)
	j.handle = 0
	return err
}
