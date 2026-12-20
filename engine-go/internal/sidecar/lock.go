package sidecar

import (
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"path/filepath"
	"strings"
)

// ErrAlreadyRunning indicates another NetPulse engine instance holds the DB lock.
var ErrAlreadyRunning = errors.New("another NetPulse engine instance is already running for this database")

// NormalizedDBLockKey computes the deterministic SHA-256 suffix for a DB path.
func NormalizedDBLockKey(dbPath string) string {
	cleaned := filepath.Clean(strings.TrimSpace(dbPath))
	if abs, err := filepath.Abs(cleaned); err == nil {
		cleaned = abs
	}
	normalized := strings.ToLower(cleaned)
	sum := sha256.Sum256([]byte(normalized))
	return hex.EncodeToString(sum[:])
}

// InstanceLock represents an acquired single-instance lock.
type InstanceLock interface {
	Mechanism() string
	Release() error
}
