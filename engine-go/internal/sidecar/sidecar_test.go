package sidecar_test

import (
	"bytes"
	"encoding/json"
	"errors"
	"path/filepath"
	"strings"
	"testing"

	"netpulse/engine/internal/sidecar"
)

const testTokenHex = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"

func TestHandshakeAndCLITokenRejection(t *testing.T) {
	if err := sidecar.RejectTokenInArgs([]string{"--sidecar", "--token=" + testTokenHex}); !errors.Is(err, sidecar.ErrTokenInCLIArgs) {
		t.Fatalf("expected ErrTokenInCLIArgs, got %v", err)
	}
	if err := sidecar.RejectTokenInArgs([]string{"--sidecar", "-token", testTokenHex}); !errors.Is(err, sidecar.ErrTokenInCLIArgs) {
		t.Fatalf("expected ErrTokenInCLIArgs for -token, got %v", err)
	}
	if err := sidecar.RejectTokenInArgs([]string{"--sidecar"}); err != nil {
		t.Fatalf("unexpected error for clean args: %v", err)
	}

	reqJSON := `{"token":"` + testTokenHex + `","db_path":"C:\\tmp\\netpulse.db"}` + "\n"
	req, err := sidecar.ReadHandshake(strings.NewReader(reqJSON))
	if err != nil {
		t.Fatalf("ReadHandshake: %v", err)
	}
	if req.Token != testTokenHex {
		t.Fatalf("unexpected token round-trip")
	}

	if _, err := sidecar.ReadHandshake(strings.NewReader(`{"token":"abcd"}` + "\n")); !errors.Is(err, sidecar.ErrInvalidHandshake) {
		t.Fatalf("expected ErrInvalidHandshake for short token, got %v", err)
	}

	var out bytes.Buffer
	if err := sidecar.WriteReady(&out, 41234, 1234); err != nil {
		t.Fatalf("WriteReady: %v", err)
	}
	line := out.String()
	if strings.Count(line, "\n") != 1 {
		t.Fatalf("stdout ready message must be exactly one line, got %q", line)
	}
	var ready sidecar.ReadyMessage
	if err := json.Unmarshal([]byte(line), &ready); err != nil {
		t.Fatalf("unmarshal ReadyMessage: %v", err)
	}
	if ready.Event != "ready" || ready.Port != 41234 || ready.PID != 1234 {
		t.Fatalf("unexpected ReadyMessage: %+v", ready)
	}
}

func TestJSONLoggerSchemaAndRedaction(t *testing.T) {
	var buf bytes.Buffer
	logger := sidecar.NewJSONLogger(&buf, "engine", testTokenHex)
	logger.Info("sidecar started",
		"event", "engine_ready",
		"error_code", "",
		"authorization", "Bearer "+testTokenHex,
		"detail", "leaked="+testTokenHex,
	)
	raw := buf.String()
	if strings.Contains(raw, testTokenHex) {
		t.Fatalf("secret token leaked into JSON log: %s", raw)
	}
	var rec map[string]any
	if err := json.Unmarshal([]byte(raw), &rec); err != nil {
		t.Fatalf("invalid JSON log: %v raw=%s", err, raw)
	}
	for _, key := range []string{"ts", "level", "component", "event", "msg", "error_code", "redacted"} {
		if _, ok := rec[key]; !ok {
			t.Fatalf("missing required log schema key %q in %v", key, rec)
		}
	}
	if rec["redacted"] != true || rec["authorization"] != "[REDACTED]" {
		t.Fatalf("unexpected redaction fields: %+v", rec)
	}
}

func TestJobGuardLifecycle(t *testing.T) {
	guard, err := sidecar.NewKillOnCloseJob()
	if err != nil {
		t.Fatalf("NewKillOnCloseJob: %v", err)
	}
	if err := guard.Close(); err != nil {
		t.Fatalf("Close: %v", err)
	}
}

func TestSingleInstanceLockS03(t *testing.T) {
	dbPath := filepath.Join(t.TempDir(), "netpulse.db")
	lock1, err := sidecar.AcquireInstanceLock(dbPath)
	if err != nil {
		t.Fatalf("first AcquireInstanceLock failed: %v", err)
	}
	t.Logf("S-03 primary lock acquired via: %s", lock1.Mechanism())

	lock2, err := sidecar.AcquireInstanceLock(dbPath)
	if !errors.Is(err, sidecar.ErrAlreadyRunning) {
		if lock2 != nil {
			_ = lock2.Release()
		}
		t.Fatalf("expected ErrAlreadyRunning for second instance, got lock=%v err=%v", lock2, err)
	}

	if err := lock1.Release(); err != nil {
		t.Fatalf("Release lock1: %v", err)
	}

	lock3, err := sidecar.AcquireInstanceLock(dbPath)
	if err != nil {
		t.Fatalf("re-acquire after release failed: %v", err)
	}
	_ = lock3.Release()
}
