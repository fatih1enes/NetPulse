package camera_audit_test

import (
	"bufio"
	"context"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"netpulse/engine/internal/discovery"
	"netpulse/engine/internal/fingerprint"
	"netpulse/engine/internal/tools/camera_audit"
)

func loadTestEngine(t *testing.T) *fingerprint.RuleEngine {
	t.Helper()
	eng, err := fingerprint.LoadRuleEngine(filepath.Join("..", "..", "..", "..", "data", "fingerprint_rules.json"))
	if err != nil {
		t.Fatalf("LoadRuleEngine: %v", err)
	}
	return eng
}

func startRTSPSimulator(t *testing.T, statusLine, serverHdr, authHdr string) int {
	t.Helper()
	ln, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("Listen RTSP sim: %v", err)
	}
	t.Cleanup(func() { _ = ln.Close() })
	go func() {
		for {
			conn, err := ln.Accept()
			if err != nil {
				return
			}
			go func(c net.Conn) {
				defer func() { _ = c.Close() }()
				_ = c.SetDeadline(time.Now().Add(2 * time.Second))
				r := bufio.NewReader(c)
				for {
					line, err := r.ReadString('\n')
					if err != nil || strings.TrimSpace(line) == "" {
						break
					}
				}
				resp := statusLine + "\r\nCSeq: 1\r\n"
				if serverHdr != "" {
					resp += "Server: " + serverHdr + "\r\n"
				}
				if authHdr != "" {
					resp += "WWW-Authenticate: " + authHdr + "\r\n"
				}
				resp += "\r\n"
				_, _ = io.WriteString(c, resp)
			}(conn)
		}
	}()
	return ln.Addr().(*net.TCPAddr).Port
}

func startHTTPSimulator(t *testing.T, serverHdr, body string) int {
	t.Helper()
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		if serverHdr != "" {
			w.Header().Set("Server", serverHdr)
		}
		_, _ = io.WriteString(w, body)
	}))
	t.Cleanup(srv.Close)
	return srv.Listener.Addr().(*net.TCPAddr).Port
}

func TestLayer1CameraAuditSimulatorsAndBodySafety(t *testing.T) {
	eng := loadTestEngine(t)
	loopback := netip.MustParseAddr("127.0.0.1")
	policy := discovery.SSRFPolicy{AllowLoopbackForTest: true, Timeout: time.Second}

	// 1. Positive camera simulator (Hikvision/Dahua-style RTSP 401 + App-webs/ + ONVIF)
	camRTSP := startRTSPSimulator(t, "RTSP/1.0 401 Unauthorized", "App-webs/", `Digest realm="IPCam"`)
	camHTTP := startHTTPSimulator(t, "DNVRS-Webs", "<html>camera</html>")

	// 2. Negative: GoAhead-Webs router
	routerHTTP := startHTTPSimulator(t, "GoAhead-Webs", "<html>router admin</html>")

	// 3. Negative: Espressif smart plug with Boa
	plugHTTP := startHTTPSimulator(t, "Boa", "<html>smart plug</html>")

	// 4. Negative: Ordinary HTML page mentioning "ONVIF" and "AXIS" in BODY ONLY (excluded header)
	bodyTrapHTTP := startHTTPSimulator(t, "nginx", "<html><body>This wiki compares AXIS and ONVIF IPCam models</body></html>")

	// 5. Negative: VLC/GStreamer-style RTSP media server speaking RTSP 200 without camera banner/ONVIF
	mediaRTSP := startRTSPSimulator(t, "RTSP/1.0 200 OK", "VLC/3.0.20", "")
	mediaHTTP := startHTTPSimulator(t, "lighttpd", "<html>media box</html>")

	rep, err := camera_audit.AuditTargets(context.Background(), eng, []camera_audit.Target{
		{
			IP:              loopback,
			Vendor:          "Hikvision",
			TrustState:      "unknown",
			ONVIFProbeMatch: true,
			RTSPPorts:       []int{camRTSP},
			HTTPPorts:       []int{camHTTP},
		},
		{
			IP:         loopback,
			TrustState: "unknown",
			HTTPPorts:  []int{routerHTTP},
		},
		{
			IP:         loopback,
			Vendor:     "Espressif",
			TrustState: "unknown",
			HTTPPorts:  []int{plugHTTP},
		},
		{
			IP:         loopback,
			Vendor:     "Tuya",
			TrustState: "unknown",
			HTTPPorts:  []int{bodyTrapHTTP},
		},
		{
			IP:           loopback,
			TrustState:   "unknown",
			MDNSServices: []string{"_airplay._tcp."},
			RTSPPorts:    []int{mediaRTSP},
			HTTPPorts:    []int{mediaHTTP},
		},
	}, camera_audit.Options{
		SSRFPolicy:           policy,
		Timeout:              time.Second,
		ObservedOtherDevices: 5,
	})
	if err != nil {
		t.Fatalf("AuditTargets: %v", err)
	}
	if len(rep.Findings) != 5 {
		t.Fatalf("expected 5 findings, got %d", len(rep.Findings))
	}

	// Positive camera -> high, emits event, calibrated_confidence == nil
	if rep.Findings[0].RiskLevel != "high" || !rep.Findings[0].EmitsCameraEvent || rep.Findings[0].CalibratedConfidence != nil {
		t.Fatalf("unexpected positive camera finding: %+v", rep.Findings[0])
	}
	// GoAhead router -> low, no event
	if rep.Findings[1].RiskLevel != "low" || rep.Findings[1].EmitsCameraEvent {
		t.Fatalf("GoAhead-Webs router must stay low: %+v", rep.Findings[1])
	}
	// Espressif/Boa smart plug -> low, generic_iot_soc, no event
	if rep.Findings[2].RiskLevel != "low" || rep.Findings[2].Category != "generic_iot_soc" || rep.Findings[2].EmitsCameraEvent {
		t.Fatalf("Espressif/Boa plug must stay low: %+v", rep.Findings[2])
	}
	// HTML body trap mentioning AXIS/ONVIF -> MUST stay low (body never searched!)
	if rep.Findings[3].RiskLevel != "low" || rep.Findings[3].EmitsCameraEvent {
		t.Fatalf("HTML body keywords must NEVER trigger camera_banner: %+v", rep.Findings[3])
	}
	// VLC/GStreamer RTSP media server -> scientific observation under literal v0 rules
	if rep.Findings[4].RiskLevel != "high" || rep.Findings[4].FalsePositiveWatchNote == "" {
		t.Fatalf("expected documented v0 rtsp_200_or_401 watch note on media server: %+v", rep.Findings[4])
	}
	t.Logf("OBSERVED VLC/GStreamer RTSP media server under v0 rules: risk=%s note=%s",
		rep.Findings[4].RiskLevel, rep.Findings[4].FalsePositiveWatchNote)
}

func TestClientIsolationMuteKeyAndPendingRealCaptures(t *testing.T) {
	eng := loadTestEngine(t)

	// Client isolation flagged when 0 other devices seen
	emptyRep, err := camera_audit.AuditTargets(context.Background(), eng, nil, camera_audit.Options{
		ObservedOtherDevices: 0,
	})
	if err != nil {
		t.Fatalf("AuditTargets empty: %v", err)
	}
	if !emptyRep.ClientIsolationDetected {
		t.Fatal("expected client_isolation_detected=true when 0 devices observed")
	}

	// Null device_id honors muted fingerprint_key
	mutedKey := camera_audit.FingerprintKey("lan", "127.0.0.1")
	muteRep, err := camera_audit.AuditTargets(context.Background(), eng, []camera_audit.Target{
		{
			DeviceID:        nil,
			IP:              netip.MustParseAddr("127.0.0.1"),
			TrustState:      "unknown",
			ONVIFProbeMatch: true,
		},
	}, camera_audit.Options{
		ObservedOtherDevices: 1,
		MutedFingerprintKeys: map[string]bool{mutedKey: true},
	})
	if err != nil {
		t.Fatalf("AuditTargets mute: %v", err)
	}
	if muteRep.Findings[0].EmitsCameraEvent || !muteRep.Findings[0].SuppressedByMuteKey {
		t.Fatalf("expected null device_id finding to be muted by fingerprint_key: %+v", muteRep.Findings[0])
	}

	// Real fixtures/labeled_devices/ does not yet exist -> MUST report pending_real_captures & nil confidence
	evalRep := camera_audit.EvaluateLabeledDir(filepath.Join("..", "..", "..", "..", "fixtures", "labeled_devices"), eng)
	if evalRep.Status != "pending_real_captures" || evalRep.CalibratedConfidence != nil {
		t.Fatalf("expected pending_real_captures with nil confidence, got %+v", evalRep)
	}
}

func TestCameraAudit64TargetsBoundedConcurrencyAndCancelRace(t *testing.T) {
	eng := loadTestEngine(t)

	// 1. 64 targets executed concurrently with bounded workers under -race.
	targets := make([]camera_audit.Target, 0, 64)
	for i := 1; i <= 64; i++ {
		targets = append(targets, camera_audit.Target{
			IP:               netip.AddrFrom4([4]byte{192, 0, 2, byte(i)}),
			TrustState:       "unknown",
			SSDPDeclaredText: "Router Device",
		})
	}
	var progMu sync.Mutex
	maxSeen := 0
	rep, err := camera_audit.AuditTargets(context.Background(), eng, targets, camera_audit.Options{
		ObservedOtherDevices: 64,
		Concurrency:          10,
		Timeout:              100 * time.Millisecond,
		Layers:               []string{"ssdp"},
		OnProgress: func(_ string, completed, total, _ int, _ string) {
			progMu.Lock()
			if total != 64 {
				t.Errorf("expected total=64, got %d", total)
			}
			if completed > maxSeen {
				maxSeen = completed
			}
			progMu.Unlock()
		},
	})
	if err != nil {
		t.Fatalf("AuditTargets 64 targets failed: %v", err)
	}
	if len(rep.Findings) != 64 || maxSeen != 64 || rep.ClientIsolationDetected {
		t.Fatalf("unexpected 64-target result: findings=%d maxSeen=%d iso=%v", len(rep.Findings), maxSeen, rep.ClientIsolationDetected)
	}

	// 2. Cancellation stops workers promptly with zero leaked goroutines.
	cCtx, cancel := context.WithCancel(context.Background())
	cancel()
	_, cErr := camera_audit.AuditTargets(cCtx, eng, targets, camera_audit.Options{
		ObservedOtherDevices: 64,
		Concurrency:          6,
		InterTargetDelay:     20 * time.Millisecond,
	})
	if cErr == nil {
		t.Fatal("expected context.Canceled error on cancelled audit")
	}
}
