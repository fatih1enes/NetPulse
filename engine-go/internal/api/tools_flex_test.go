package api_test

import (
	"context"
	"encoding/json"
	"fmt"
	"net"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"strings"
	"testing"
	"time"

	mdns "github.com/miekg/dns"

	"netpulse/engine/internal/api/generated"
	"netpulse/engine/internal/tools/camera_audit"
)

func TestToolsFlexibilityOptionsAndPurgePreview(t *testing.T) {
	var gotLayers []string
	var gotInterDelay time.Duration
	tr := fakeToolsRunner{
		auditFn: func(_ context.Context, _ []camera_audit.Target, opts camera_audit.Options) (camera_audit.AuditReport, error) {
			gotLayers = append([]string(nil), opts.Layers...)
			gotInterDelay = opts.InterTargetDelay
			return camera_audit.AuditReport{RuleVersion: "v0", Findings: []camera_audit.Finding{}}, nil
		},
	}
	st, _, srv := newExtTestServer(t, tr, &fakeScanner{
		onLinkPrefixes: []netip.Prefix{netip.MustParsePrefix("192.168.1.0/24")},
	})
	mux := srv.Handler()

	// 1. Seed expired rows and check GET /storage/purge-preview does NOT delete them.
	old := time.Now().UTC().AddDate(0, 0, -45).Format(time.RFC3339Nano)
	if _, err := st.Writer().Exec(`INSERT INTO scan_runs (scan_id, network_id, mode, status, started_at, host_count) VALUES ('old-scan', 'n1', 'quick', 'completed', ?, 1)`, old); err != nil {
		t.Fatalf("seed scan_runs: %v", err)
	}
	if _, err := st.Writer().Exec(`INSERT INTO camera_findings (finding_id, network_id, fingerprint_key, source_layer, risk_level, heuristic_score, ip, evidence_json, observed_at) VALUES ('old-cf', 'n1', 'lan:192.0.2.5', 'lan', 'low', 0.1, '192.0.2.5', '[]', ?)`, old); err != nil {
		t.Fatalf("seed camera_findings: %v", err)
	}
	prevRec := httptest.NewRecorder()
	mux.ServeHTTP(prevRec, httptest.NewRequest(http.MethodGet, "/storage/purge-preview", nil))
	if prevRec.Code != http.StatusOK {
		t.Fatalf("GET /storage/purge-preview status=%d body=%s", prevRec.Code, prevRec.Body.String())
	}
	var prev generated.PurgePreview
	if err := json.Unmarshal(prevRec.Body.Bytes(), &prev); err != nil {
		t.Fatalf("decode PurgePreview: %v", err)
	}
	if prev.ExpiredScanRuns != 1 || prev.ExpiredCameraFindings != 1 {
		t.Fatalf("expected 1 expired scan_run and 1 expired camera_finding, got %+v", prev)
	}

	// 2. Port scan > 64 ports without high_risk_confirmed -> 400 high_risk_confirmation_required.
	ports := make([]string, 65)
	for i := range ports {
		ports[i] = fmt.Sprintf("%d", i+1)
	}
	psRec := httptest.NewRecorder()
	mux.ServeHTTP(psRec, httptest.NewRequest(http.MethodPost, "/tools/portscan",
		strings.NewReader(`{"target":"192.168.1.10","ports":[`+strings.Join(ports, ",")+`],"rate_profile":"gentle"}`)))
	if psRec.Code != http.StatusBadRequest || !strings.Contains(psRec.Body.String(), "high_risk_confirmation_required") {
		t.Fatalf("expected 400 high_risk_confirmation_required for >64 ports, got %d %s", psRec.Code, psRec.Body.String())
	}

	// 3. WoL port 7 & port 9 accepted; 255.255.255.255 still rejected.
	for _, p := range []int{7, 9} {
		wRec := httptest.NewRecorder()
		mux.ServeHTTP(wRec, httptest.NewRequest(http.MethodPost, "/tools/wol",
			strings.NewReader(fmt.Sprintf(`{"target_mac":"AA:BB:CC:11:22:33","interface_prefix":"192.168.1.10/24","port":%d}`, p))))
		if wRec.Code != http.StatusOK {
			t.Fatalf("WoL port %d expected 200, got %d %s", p, wRec.Code, wRec.Body.String())
		}
	}
	wBad := httptest.NewRecorder()
	mux.ServeHTTP(wBad, httptest.NewRequest(http.MethodPost, "/tools/wol",
		strings.NewReader(`{"target_mac":"AA:BB:CC:11:22:33","interface_prefix":"255.255.255.255/32","port":9}`)))
	if wBad.Code != http.StatusBadRequest {
		t.Fatalf("WoL 255.255.255.255 expected 400, got %d", wBad.Code)
	}

	// 4. Camera audit rejects unknown layers and forwards all 5 wired Layer-1 layers + fast_lan cleanly.
	caBad := httptest.NewRecorder()
	mux.ServeHTTP(caBad, httptest.NewRequest(http.MethodPost, "/camera-audit/run",
		strings.NewReader(`{"rate_profile":"fast_lan","layers":["unknown_layer"]}`)))
	if caBad.Code != http.StatusBadRequest || !strings.Contains(caBad.Body.String(), "unsupported_layers") {
		t.Fatalf("camera-audit/run unknown layer expected 400, got %d %s", caBad.Code, caBad.Body.String())
	}
	caRec := httptest.NewRecorder()
	mux.ServeHTTP(caRec, httptest.NewRequest(http.MethodPost, "/camera-audit/run",
		strings.NewReader(`{"rate_profile":"fast_lan","layers":["mdns","port_probe","http_rtsp_banner"]}`)))
	if caRec.Code != http.StatusOK {
		t.Fatalf("camera-audit/run expected 200, got %d %s", caRec.Code, caRec.Body.String())
	}
	if len(gotLayers) != 3 || gotLayers[0] != "mdns" || gotLayers[1] != "port_probe" || gotLayers[2] != "http_rtsp_banner" || gotInterDelay != 0 {
		t.Fatalf("unexpected camera audit opts: layers=%v delay=%v", gotLayers, gotInterDelay)
	}

	// 5. DNS record_type TXT via local loopback miekg/dns server.
	pc, err := net.ListenPacket("udp4", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("ListenPacket: %v", err)
	}
	dnsSrv := &mdns.Server{
		PacketConn: pc,
		Handler: mdns.HandlerFunc(func(w mdns.ResponseWriter, r *mdns.Msg) {
			m := new(mdns.Msg)
			m.SetReply(r)
			if r.Question[0].Qtype == mdns.TypeTXT {
				rr, _ := mdns.NewRR(r.Question[0].Name + ` 60 IN TXT "v=netpulse-test"`)
				m.Answer = append(m.Answer, rr)
			}
			_ = w.WriteMsg(m)
		}),
	}
	go func() { _ = dnsSrv.ActivateAndServe() }()
	t.Cleanup(func() { _ = dnsSrv.Shutdown() })

	dnsRec := httptest.NewRecorder()
	mux.ServeHTTP(dnsRec, httptest.NewRequest(http.MethodPost, "/tools/dns",
		strings.NewReader(fmt.Sprintf(`{"domain":"example.test","record_type":"TXT","resolvers":[%q]}`, pc.LocalAddr().String()))))
	if dnsRec.Code != http.StatusOK || !strings.Contains(dnsRec.Body.String(), "v=netpulse-test") {
		t.Fatalf("DNS TXT expected 200 with TXT value, got %d %s", dnsRec.Code, dnsRec.Body.String())
	}
}
