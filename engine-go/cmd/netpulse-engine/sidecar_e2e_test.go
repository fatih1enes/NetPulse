package main

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"netpulse/engine/internal/api/generated"
	"netpulse/engine/internal/sidecar"
)

func buildTestEngineBinary(t *testing.T) string {
	t.Helper()
	if envExe := strings.TrimSpace(os.Getenv("NETPULSE_RELEASE_EXE")); envExe != "" {
		if _, err := os.Stat(envExe); err == nil {
			return envExe
		}
	}
	exe := filepath.Join(t.TempDir(), "netpulse-engine-e2e.exe")
	cmd := exec.Command("go", "build", "-o", exe, ".")
	cmd.Env = append(os.Environ(), "CGO_ENABLED=0")
	out, err := cmd.CombinedOutput()
	if err != nil {
		t.Fatalf("build netpulse-engine binary failed: %v\n%s", err, string(out))
	}
	return exe
}

func TestSidecarEndToEndRealBinary(t *testing.T) {
	exe := buildTestEngineBinary(t)
	tmpDir := t.TempDir()
	dbPath := filepath.Join(tmpDir, "e2e_netpulse.db")
	token := "fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210"

	cmd := exec.Command(exe, "--sidecar")
	// Run from a temp dir outside the repository to prove embedded fingerprint_rules.json works anywhere.
	cmd.Dir = tmpDir
	stdin, err := cmd.StdinPipe()
	if err != nil {
		t.Fatalf("StdinPipe: %v", err)
	}
	stdout, err := cmd.StdoutPipe()
	if err != nil {
		t.Fatalf("StdoutPipe: %v", err)
	}
	var stderrBuf bytes.Buffer
	cmd.Stderr = &stderrBuf

	if err := cmd.Start(); err != nil {
		t.Fatalf("start sidecar: %v", err)
	}
	defer func() {
		_ = stdin.Close()
		_ = cmd.Wait()
	}()

	handshake := fmt.Sprintf(`{"token":"%s","db_path":%q}`+"\n", token, dbPath)
	if _, err := io.WriteString(stdin, handshake); err != nil {
		t.Fatalf("write handshake: %v", err)
	}

	reader := bufio.NewReader(stdout)
	readyLine, err := reader.ReadString('\n')
	if err != nil {
		t.Fatalf("read ready line: %v stderr=%s", err, stderrBuf.String())
	}
	var ready sidecar.ReadyMessage
	if err := json.Unmarshal([]byte(readyLine), &ready); err != nil {
		t.Fatalf("stdout leaked non-JSON ready line %q: %v", readyLine, err)
	}
	if ready.Event != "ready" || ready.Port <= 0 || ready.PID <= 0 {
		t.Fatalf("unexpected ReadyMessage: %+v", ready)
	}

	baseURL := fmt.Sprintf("http://127.0.0.1:%d", ready.Port)
	client := &http.Client{
		Timeout:   5 * time.Second,
		Transport: &http.Transport{Proxy: nil},
	}

	doAuthGet := func(path string, accept string) (*http.Response, []byte) {
		req, err := http.NewRequest(http.MethodGet, baseURL+path, nil)
		if err != nil {
			t.Fatalf("NewRequest(%s): %v", path, err)
		}
		req.Header.Set("Authorization", "Bearer "+token)
		if accept != "" {
			req.Header.Set("Accept", accept)
		}
		resp, err := client.Do(req)
		if err != nil {
			t.Fatalf("GET %s failed: %v", path, err)
		}
		body, _ := io.ReadAll(resp.Body)
		_ = resp.Body.Close()
		return resp, body
	}

	// /health
	resp, body := doAuthGet("/health", "")
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("/health status=%d body=%s", resp.StatusCode, string(body))
	}
	var hs generated.HealthStatus
	if err := json.Unmarshal(body, &hs); err != nil {
		t.Fatalf("decode /health: %v", err)
	}
	if hs.Status != generated.Ok || hs.LatestSeq != 0 {
		t.Fatalf("unexpected /health: %+v", hs)
	}

	// /capabilities (passive wlanapi only — never calls WlanScan)
	resp, body = doAuthGet("/capabilities", "")
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("/capabilities status=%d body=%s", resp.StatusCode, string(body))
	}
	var caps generated.Capabilities
	if err := json.Unmarshal(body, &caps); err != nil {
		t.Fatalf("decode /capabilities: %v", err)
	}
	if !caps.WifiSsidAccess.Valid() || caps.LocalNetworkAccess != generated.NotRequired {
		t.Fatalf("unexpected /capabilities: %+v", caps)
	}

	// /networks, /devices, /camera-audit, /events
	resp, body = doAuthGet("/networks", "")
	if resp.StatusCode != http.StatusOK || strings.TrimSpace(string(body)) != "[]" {
		t.Fatalf("/networks status=%d body=%s", resp.StatusCode, string(body))
	}

	resp, body = doAuthGet("/devices", "")
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("/devices status=%d body=%s", resp.StatusCode, string(body))
	}
	var snap generated.DeviceSnapshot
	if err := json.Unmarshal(body, &snap); err != nil {
		t.Fatalf("decode /devices: %v", err)
	}
	if snap.SnapshotSeq != 0 || snap.Devices == nil || len(snap.Devices) != 0 {
		t.Fatalf("unexpected /devices snapshot: %+v", snap)
	}

	resp, body = doAuthGet("/camera-audit", "")
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("/camera-audit status=%d body=%s", resp.StatusCode, string(body))
	}
	var audit generated.CameraAuditReport
	if err := json.Unmarshal(body, &audit); err != nil {
		t.Fatalf("decode /camera-audit: %v", err)
	}
	if audit.Findings == nil || len(audit.Findings) != 0 {
		t.Fatalf("expected empty findings array, got %+v", audit.Findings)
	}

	resp, body = doAuthGet("/events?after_seq=0", "")
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("/events status=%d body=%s", resp.StatusCode, string(body))
	}

	// POST /camera-audit/run from outside-repo cwd MUST either:
	// - succeed with 200 and a valid CameraAuditReport (proving embedded fingerprint_rules.json works outside repo cwd), OR
	// - fail closed with 400 ErrorResponse (reason: "no_on_link_scope") on virtual-only CI runners (e.g. Hyper-V VM)
	//   where no physical on-link RFC1918/link-local IPv4 adapter exists (NEVER 500 file-not-found).
	camReq, _ := http.NewRequest(http.MethodPost, baseURL+"/camera-audit/run", strings.NewReader(`{}`))
	camReq.Header.Set("Authorization", "Bearer "+token)
	camReq.Header.Set("Content-Type", "application/json")
	camResp, err := client.Do(camReq)
	if err != nil {
		t.Fatalf("POST /camera-audit/run failed: %v", err)
	}
	camBody, _ := io.ReadAll(camResp.Body)
	_ = camResp.Body.Close()
	switch camResp.StatusCode {
	case http.StatusOK:
		var camRep generated.CameraAuditReport
		if err := json.Unmarshal(camBody, &camRep); err != nil {
			t.Fatalf("decode POST /camera-audit/run 200 report: %v body=%s", err, string(camBody))
		}
		if camRep.Findings == nil {
			t.Fatalf("expected non-nil findings slice in camera audit report: %+v", camRep)
		}
		for _, f := range camRep.Findings {
			if f.CalibratedConfidence != nil {
				t.Fatalf("calibrated_confidence must remain null, got %v", *f.CalibratedConfidence)
			}
		}
	case http.StatusBadRequest:
		var errRep generated.ErrorResponse
		if err := json.Unmarshal(camBody, &errRep); err != nil {
			t.Fatalf("decode POST /camera-audit/run 400 ErrorResponse: %v body=%s", err, string(camBody))
		}
		reason := ""
		if errRep.Details != nil {
			if v, ok := (*errRep.Details)["reason"].(string); ok {
				reason = v
			}
		}
		if errRep.Code != generated.BadRequest || reason != "no_on_link_scope" {
			t.Fatalf("expected fail-closed 400 no_on_link_scope when no active on-link IPv4 interface exists, got status=400 body=%s", string(camBody))
		}
		t.Logf("POST /camera-audit/run failed closed as expected with 400 no_on_link_scope (no active non-virtual IPv4 on-link interface on runner)")
	default:
		t.Fatalf("POST /camera-audit/run from outside-repo cwd status=%d body=%s", camResp.StatusCode, string(camBody))
	}

	// Loopback security rejections on /devices and /events (including SSE)
	rejectCases := []struct {
		name    string
		path    string
		host    string
		headers map[string]string
		want    int
	}{
		{"query token on /events", "/events?token=" + token, "", map[string]string{"Authorization": "Bearer " + token, "Accept": "text/event-stream"}, http.StatusBadRequest},
		{"localhost Host on /devices", "/devices", fmt.Sprintf("localhost:%d", ready.Port), map[string]string{"Authorization": "Bearer " + token}, http.StatusForbidden},
		{"Origin header on /events", "/events", "", map[string]string{"Authorization": "Bearer " + token, "Origin": "https://evil.example", "Accept": "text/event-stream"}, http.StatusForbidden},
		{"Sec-Fetch-Site on /devices", "/devices", "", map[string]string{"Authorization": "Bearer " + token, "Sec-Fetch-Site": "cross-site"}, http.StatusForbidden},
	}
	for _, tc := range rejectCases {
		req, _ := http.NewRequest(http.MethodGet, baseURL+tc.path, nil)
		if tc.host != "" {
			req.Host = tc.host
		}
		for k, v := range tc.headers {
			req.Header.Set(k, v)
		}
		rp, err := client.Do(req)
		if err != nil {
			t.Fatalf("%s request failed: %v", tc.name, err)
		}
		_ = rp.Body.Close()
		if rp.StatusCode != tc.want {
			t.Fatalf("%s: status=%d want=%d", tc.name, rp.StatusCode, tc.want)
		}
	}

	// Duplicate instance against same DB path MUST exit with code 3.
	dupCmd := exec.Command(exe, "--sidecar")
	dupCmd.Stdin = strings.NewReader(handshake)
	dupErr := dupCmd.Run()
	var exitErr *exec.ExitError
	if !errors.As(dupErr, &exitErr) || exitErr.ExitCode() != 3 {
		t.Fatalf("expected duplicate instance exit code 3, got %v", dupErr)
	}

	// Verify DB file was actually created at the requested temp path.
	if _, err := os.Stat(dbPath); err != nil {
		t.Fatalf("expected SQLite DB at %s: %v", dbPath, err)
	}

	// Verify clean exit 0 on stdin EOF and zero token leakage in stderr JSON logs.
	if err := stdin.Close(); err != nil {
		t.Fatalf("close stdin: %v", err)
	}
	if err := cmd.Wait(); err != nil {
		t.Fatalf("expected clean exit 0 on stdin EOF, got %v stderr=%s", err, stderrBuf.String())
	}
	stderrStr := stderrBuf.String()
	if strings.Contains(stderrStr, token) {
		t.Fatalf("session token leaked to stderr logs: %s", stderrStr)
	}
	for _, line := range strings.Split(strings.TrimSpace(stderrStr), "\n") {
		if strings.TrimSpace(line) == "" {
			continue
		}
		var rec map[string]any
		if err := json.Unmarshal([]byte(line), &rec); err != nil {
			t.Fatalf("stderr contains non-JSON line %q: %v", line, err)
		}
		if rec["redacted"] != true {
			t.Fatalf("stderr log missing redacted=true: %v", rec)
		}
	}

	// Verify omitting db_path works and defaults to LOCALAPPDATA\NetPulse\netpulse.db (never repo root).
	altLocalApp := filepath.Join(tmpDir, "localappdata")
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	defCmd := exec.CommandContext(ctx, exe, "--sidecar")
	defCmd.Env = append(os.Environ(), "LOCALAPPDATA="+altLocalApp)
	var defStderr bytes.Buffer
	defCmd.Stderr = &defStderr
	defIn, _ := defCmd.StdinPipe()
	defOut, _ := defCmd.StdoutPipe()
	if err := defCmd.Start(); err != nil {
		t.Fatalf("start default-db sidecar: %v", err)
	}
	_, _ = io.WriteString(defIn, fmt.Sprintf(`{"token":"%s"}`+"\n", token))
	if _, err := bufio.NewReader(defOut).ReadString('\n'); err != nil {
		t.Fatalf("default-db ready line failed: %v stderr=%s", err, defStderr.String())
	}
	_ = defIn.Close()
	if err := defCmd.Wait(); err != nil {
		t.Fatalf("default-db sidecar exit failed: %v stderr=%s", err, defStderr.String())
	}
	expectedDefaultDB := filepath.Join(altLocalApp, "NetPulse", "netpulse.db")
	if _, err := os.Stat(expectedDefaultDB); err != nil {
		t.Fatalf("expected default DB at %s: %v", expectedDefaultDB, err)
	}
}
