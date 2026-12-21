package api_test

import (
	"context"
	"encoding/json"
	"fmt"
	"net"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"
	mdns "github.com/miekg/dns"

	"netpulse/engine/internal/api"
	"netpulse/engine/internal/api/generated"
	"netpulse/engine/internal/discovery"
	"netpulse/engine/internal/fingerprint"
	"netpulse/engine/internal/monitor"
	"netpulse/engine/internal/storage"
	"netpulse/engine/internal/tools/camera_audit"
	"netpulse/engine/internal/tools/ping"
	"netpulse/engine/internal/tools/portscan"
	"netpulse/engine/internal/tools/traceroute"
	"netpulse/engine/internal/tools/wol"
)

type fakeToolsRunner struct {
	auditFn func(ctx context.Context, targets []camera_audit.Target, opts camera_audit.Options) (camera_audit.AuditReport, error)
}

func (f fakeToolsRunner) RunPing(_ context.Context, req generated.PingToolRequest) (generated.PingToolReport, error) {
	avg := float32(2.0)
	jit := float32(0.5)
	return generated.PingToolReport{
		Target:        req.Target,
		Sent:          4,
		Received:      4,
		PacketLossPct: 0,
		MinMs:         &avg,
		AvgMs:         &avg,
		MaxMs:         &avg,
		P50Ms:         &avg,
		P95Ms:         &avg,
		JitterMs:      &jit,
		JitterFormula: ping.JitterFormula,
		RttsMs:        []float32{2, 2, 2, 2},
		Notice:        ping.NoReplyNotice,
	}, nil
}

func (f fakeToolsRunner) RunTraceroute(_ context.Context, req generated.TracerouteToolRequest) (generated.TracerouteToolReport, error) {
	return generated.TracerouteToolReport{
		Target:           req.Target,
		TracerouteMode:   generated.TracerouteToolReportTracerouteModeIcmpTtl,
		Reached:          true,
		Hops:             []generated.TracerouteHop{{Ttl: 1, Responder: &req.Target, ReachedDest: true}},
		ControlPlaneNote: traceroute.ControlPlaneNote,
	}, nil
}

func (f fakeToolsRunner) RunDNS(ctx context.Context, req generated.DnsToolRequest) (generated.DnsToolReport, error) {
	return api.DefaultToolsRunner{}.RunDNS(ctx, req)
}

func (f fakeToolsRunner) RunPortScan(ctx context.Context, req generated.PortScanToolRequest, allowed []netip.Prefix) (generated.PortScanToolReport, error) {
	return api.DefaultToolsRunner{}.RunPortScan(ctx, req, allowed)
}

func (f fakeToolsRunner) RunWoL(_ context.Context, req generated.WolToolRequest) (generated.WolToolReport, error) {
	pref, err := netip.ParsePrefix(req.InterfacePrefix)
	if err != nil {
		return generated.WolToolReport{}, err
	}
	res, err := wol.Send(pref, req.TargetMac, 9, func(_ netip.Addr, _ netip.Addr, _ int, _ []byte) error {
		return nil
	})
	if err != nil {
		return generated.WolToolReport{}, err
	}
	return generated.WolToolReport{
		TargetMac:         res.TargetMAC,
		DirectedBroadcast: res.DirectedBroadcast,
		Port:              res.Port,
		BytesSent:         res.BytesSent,
	}, nil
}

func (f fakeToolsRunner) RunCameraAudit(ctx context.Context, targets []camera_audit.Target, opts camera_audit.Options) (camera_audit.AuditReport, error) {
	if f.auditFn != nil {
		return f.auditFn(ctx, targets, opts)
	}
	return camera_audit.AuditReport{RuleVersion: "v0", Findings: []camera_audit.Finding{}}, nil
}

func newExtTestServer(t *testing.T, tr api.ToolsRunner, sc api.Scanner) (*storage.Store, *monitor.Engine, *api.Server) {
	t.Helper()
	dbPath := filepath.Join(t.TempDir(), "netpulse_ext.db")
	st, err := storage.Open(context.Background(), dbPath, "")
	if err != nil {
		t.Fatalf("storage.Open: %v", err)
	}
	if _, err := st.Migrate(context.Background(), nil); err != nil {
		t.Fatalf("storage.Migrate: %v", err)
	}
	t.Cleanup(func() { _ = st.Close() })
	mon := monitor.New(st)
	srv := api.NewServer(api.ServerConfig{
		EngineVersion: "0.3.0-test",
		Store:         st,
		Monitor:       mon,
		Scanner:       sc,
		ToolsRunner:   tr,
	})
	return st, mon, srv
}

func TestPhase3b1MutationsExportPurgeAnd410(t *testing.T) {
	var seenAllowSample bool
	sc := &fakeScanner{
		onLinkPrefixes: []netip.Prefix{netip.MustParsePrefix("192.168.10.0/24")},
		scanFn: func(_ context.Context, opts discovery.ScanOptions) (discovery.BasicScanReport, error) {
			seenAllowSample = opts.AllowSampleCap
			return discovery.BasicScanReport{
				NoSyntheticDevices: true,
				NetworkIdentity: discovery.NetworkIdentityInputs{
					ConnectionType:     "ethernet",
					WifiSSIDAccess:     "not_required",
					InterfaceGUID:      strPtr("{eth-1}"),
					Subnet:             strPtr("192.168.10.0/24"),
					GatewayIP:          strPtr("192.168.10.1"),
					IdentityConfidence: "high",
				},
			}, nil
		},
	}

	devID := uuid.NewString()
	camRunner := fakeToolsRunner{
		auditFn: func(_ context.Context, _ []camera_audit.Target, _ camera_audit.Options) (camera_audit.AuditReport, error) {
			d := devID
			mac := "00:12:34:56:78:90"
			ms := "mdns_txt"
			return camera_audit.AuditReport{
				RuleVersion: "v0",
				Findings: []camera_audit.Finding{
					{
						SourceLayer:            "lan",
						RiskLevel:              "high",
						Category:               "network_camera",
						HeuristicScore:         0.35,
						CalibratedConfidence:   nil,
						DeviceID:               &d,
						FingerprintKey:         "lan:192.168.10.74",
						IP:                     "192.168.10.74",
						MAC:                    &mac,
						MACSource:              &ms,
						Evidence:               []fingerprint.Evidence{{Code: "rtsp_200_or_401", Layer: "lan", Weight: 0.35, Detail: "RTSP 200"}},
						EmitsCameraEvent:       true,
						FalsePositiveWatchNote: "rtsp_200_or_401 media server watch",
					},
				},
			}, nil
		},
	}

	st, mon, srv := newExtTestServer(t, camRunner, sc)
	mux := srv.Handler()
	ctx := context.Background()
	now := time.Now().UTC()
	nowStr := now.Format(time.RFC3339Nano)

	// Seed network + device
	if _, err := st.Writer().ExecContext(ctx,
		`INSERT INTO network_profiles (network_id, connection_type, identity_confidence, subnet, gateway_ip, wifi_ssid_access, first_seen_at, last_seen_at)
		 VALUES ('net_ext', 'ethernet', 'high', '192.168.10.0/24', '192.168.10.1', 'not_required', ?, ?)`,
		nowStr, nowStr); err != nil {
		t.Fatalf("seed net: %v", err)
	}
	if _, err := st.Writer().ExecContext(ctx,
		`INSERT INTO devices (device_id, network_id, trust_state, status, missed_scans, first_seen_at, last_seen_at)
		 VALUES (?, 'net_ext', 'unknown', 'online', 0, ?, ?)`,
		devID, nowStr, nowStr); err != nil {
		t.Fatalf("seed device: %v", err)
	}

	// 1. POST /camera-audit/run while trust_state=unknown -> persists watch note + emits camera_device_detected
	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/camera-audit/run", strings.NewReader(`{"network_id":"net_ext"}`)))
	if rec.Code != http.StatusOK {
		t.Fatalf("camera-audit/run status=%d body=%s", rec.Code, rec.Body.String())
	}
	var auditRep generated.CameraAuditReport
	if err := json.Unmarshal(rec.Body.Bytes(), &auditRep); err != nil {
		t.Fatalf("decode audit: %v", err)
	}
	if len(auditRep.Findings) != 1 || auditRep.Findings[0].CalibratedConfidence != nil || auditRep.Findings[0].FalsePositiveWatchNote == nil {
		t.Fatalf("unexpected camera audit findings: %+v", auditRep.Findings)
	}
	if auditRep.Findings[0].MacSource == nil || *auditRep.Findings[0].MacSource != generated.MacSourceMdnsTxt {
		t.Fatalf("expected mdns_txt mac_source preserved, got %v", auditRep.Findings[0].MacSource)
	}

	// 2. PATCH /devices/{id}: invalid UUID -> 400, missing -> 404, valid partial update -> preserves custom_name
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPatch, "/devices/bad-uuid", strings.NewReader(`{}`)))
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 on bad UUID, got %d", rec.Code)
	}
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPatch, "/devices/"+uuid.NewString(), strings.NewReader(`{"trust_state":"known"}`)))
	if rec.Code != http.StatusNotFound {
		t.Fatalf("expected 404 on missing device, got %d", rec.Code)
	}
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPatch, "/devices/"+devID, strings.NewReader(`{"custom_name":"Ofis Kamerasi","alerts_muted":true}`)))
	if rec.Code != http.StatusOK {
		t.Fatalf("PATCH device name status=%d body=%s", rec.Code, rec.Body.String())
	}
	// Second partial PATCH updating trust_state="known" MUST keep custom_name!
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPatch, "/devices/"+devID, strings.NewReader(`{"trust_state":"known","proxy_arp_label":true}`)))
	if rec.Code != http.StatusOK {
		t.Fatalf("PATCH device trust status=%d body=%s", rec.Code, rec.Body.String())
	}
	var updated generated.Device
	if err := json.Unmarshal(rec.Body.Bytes(), &updated); err != nil {
		t.Fatalf("decode updated device: %v", err)
	}
	if updated.CustomName == nil || *updated.CustomName != "Ofis Kamerasi" || updated.TrustState != generated.TrustStateKnown {
		t.Fatalf("partial PATCH lost custom_name or trust_state: %+v", updated)
	}
	if updated.ProxyArpLabel == nil || !*updated.ProxyArpLabel {
		t.Fatalf("expected proxy_arp_label=true, got %+v", updated)
	}

	// Subsequent camera-audit/run MUST NOT emit camera_device_detected now that trust_state=known!
	var beforeCnt, afterCnt int
	_ = st.Reader().QueryRowContext(ctx, "SELECT COUNT(*) FROM events WHERE event_type='camera_device_detected'").Scan(&beforeCnt)
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/camera-audit/run", strings.NewReader(`{"network_id":"net_ext"}`)))
	_ = st.Reader().QueryRowContext(ctx, "SELECT COUNT(*) FROM events WHERE event_type='camera_device_detected'").Scan(&afterCnt)
	if beforeCnt != 1 || afterCnt != 1 {
		t.Fatalf("expected trust_state=known to suppress new camera_device_detected event: before=%d after=%d", beforeCnt, afterCnt)
	}

	// 3. approve-gateway-baseline
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/networks/net_ext/approve-gateway-baseline", strings.NewReader(`{"approved_gateway_mac":"01:00:5E:00:00:01"}`)))
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 on multicast gateway MAC, got %d", rec.Code)
	}
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/networks/missing/approve-gateway-baseline", strings.NewReader(`{"approved_gateway_mac":"00:11:22:33:44:55"}`)))
	if rec.Code != http.StatusNotFound {
		t.Fatalf("expected 404 on missing network, got %d", rec.Code)
	}
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/networks/net_ext/approve-gateway-baseline", strings.NewReader(`{"approved_gateway_mac":"00:11:22:33:44:55"}`)))
	if rec.Code != http.StatusOK {
		t.Fatalf("approve baseline failed: %d %s", rec.Code, rec.Body.String())
	}
	var np generated.NetworkProfile
	if err := json.Unmarshal(rec.Body.Bytes(), &np); err != nil {
		t.Fatalf("decode net profile: %v", err)
	}
	if np.ApprovedGatewayMacBaseline == nil || *np.ApprovedGatewayMacBaseline != "00:11:22:33:44:55" {
		t.Fatalf("unexpected approved baseline: %+v", np)
	}

	// 4. POST /storage/export (reject arbitrary path; succeed with {})
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/storage/export", strings.NewReader(`{"path":"C:\\evil.json"}`)))
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 when arbitrary path passed to export, got %d", rec.Code)
	}
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/storage/export", strings.NewReader(`{}`)))
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), "Ofis Kamerasi") {
		t.Fatalf("storage export failed: %d %s", rec.Code, rec.Body.String())
	}

	// 5. POST /storage/purge (confirm=false -> 400; confirm=true -> report + 410 Gone on old seq)
	oldTime := now.Add(-45 * 24 * time.Hour)
	_, _, _ = mon.AppendEvent(ctx, monitor.EventInput{
		NetworkID: "net_ext", DedupKey: "old_ev", EventType: generated.DeviceJoined, Severity: generated.Info, Summary: "old", ObservedAt: oldTime,
	})
	_, _, _ = mon.AppendEvent(ctx, monitor.EventInput{
		NetworkID: "net_ext", DedupKey: "fresh_ev", EventType: generated.DeviceJoined, Severity: generated.Info, Summary: "fresh", ObservedAt: now,
	})
	// Force old seq=1 row older so purge removes the earliest seq while keeping fresh seq=3 intact.
	_, _ = st.Writer().ExecContext(ctx, "UPDATE events SET observed_at = ? WHERE seq = 1", oldTime.Format(time.RFC3339Nano))

	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/storage/purge", strings.NewReader(`{"confirm":false}`)))
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for confirm=false purge, got %d", rec.Code)
	}
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/storage/purge", strings.NewReader(`{"confirm":true,"delete_backups":false}`)))
	if rec.Code != http.StatusOK {
		t.Fatalf("purge confirm=true failed: %d %s", rec.Code, rec.Body.String())
	}
	var purgeRep generated.PurgeReport
	if err := json.Unmarshal(rec.Body.Bytes(), &purgeRep); err != nil {
		t.Fatalf("decode PurgeReport: %v", err)
	}
	if purgeRep.DeletedEvents < 1 {
		t.Fatalf("expected >= 1 deleted old event, got %+v", purgeRep)
	}
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/events?after_seq=0", nil))
	if rec.Code != http.StatusGone {
		t.Fatalf("expected 410 Gone after purging seq 1, got %d body=%s", rec.Code, rec.Body.String())
	}

	// 6. POST /scans explicit_approval passthrough (async -> wait for background completion)
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/scans", strings.NewReader(`{"mode":"quick","explicit_approval":true}`)))
	if rec.Code != http.StatusAccepted {
		t.Fatalf("expected 202 Accepted for approved scan, status=%d body=%s", rec.Code, rec.Body.String())
	}
	waitScanDone(t, mux)
	if !seenAllowSample {
		t.Fatalf("expected explicit_approval=true to reach scanner AllowSampleCap=true")
	}
}

func TestPhase3b1ToolsEndpoints(t *testing.T) {
	_, _, srv := newExtTestServer(t, fakeToolsRunner{}, &fakeScanner{})
	mux := srv.Handler()

	// Ping
	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/tools/ping", strings.NewReader(`{"target":"127.0.0.1"}`)))
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), "jitter_formula") {
		t.Fatalf("POST /tools/ping failed: %d %s", rec.Code, rec.Body.String())
	}

	// Traceroute
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/tools/traceroute", strings.NewReader(`{"target":"127.0.0.1"}`)))
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), "traceroute_mode") {
		t.Fatalf("POST /tools/traceroute failed: %d %s", rec.Code, rec.Body.String())
	}

	// DNS with local loopback validating DNSSEC mock server
	pc, err := net.ListenPacket("udp4", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("ListenPacket: %v", err)
	}
	dnsSrv := &mdns.Server{
		PacketConn: pc,
		Handler: mdns.HandlerFunc(func(w mdns.ResponseWriter, r *mdns.Msg) {
			m := new(mdns.Msg)
			m.SetReply(r)
			if r.Question[0].Name == "bogus.test." {
				m.Rcode = mdns.RcodeServerFailure
			} else {
				m.AuthenticatedData = true
				rr, _ := mdns.NewRR(r.Question[0].Name + " 60 IN A 192.0.2.5")
				m.Answer = append(m.Answer, rr)
			}
			_ = w.WriteMsg(m)
		}),
	}
	go func() { _ = dnsSrv.ActivateAndServe() }()
	defer func() { _ = dnsSrv.Shutdown() }()

	dnsBody := fmt.Sprintf(`{"domain":"good.test","resolvers":[%q],"check_dnssec":true,"dnssec_valid_domain":"good.test","dnssec_bogus_domain":"bogus.test"}`, pc.LocalAddr().String())
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/tools/dns", strings.NewReader(dnsBody)))
	if rec.Code != http.StatusOK {
		t.Fatalf("POST /tools/dns failed: %d %s", rec.Code, rec.Body.String())
	}
	var dnsRep generated.DnsToolReport
	if err := json.Unmarshal(rec.Body.Bytes(), &dnsRep); err != nil {
		t.Fatalf("decode DnsToolReport: %v", err)
	}
	if dnsRep.Dnssec == nil || dnsRep.Dnssec.Status != generated.Validating {
		t.Fatalf("expected validating DNSSEC status, got %+v", dnsRep.Dnssec)
	}

	// PortScan external target denied without explicit_external_target
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/tools/portscan", strings.NewReader(`{"target":"198.51.100.10","ports":[80]}`)))
	if rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), "explicit_external_target_required") {
		t.Fatalf("expected external portscan denied 400, got %d %s", rec.Code, rec.Body.String())
	}
	// Verify portscan notice constant stays aligned.
	if !strings.Contains(portscan.OpenPortNotice, "Açık port") {
		t.Fatal("portscan notice missing")
	}

	// WoL: reject 255.255.255.255/32 and multicast MAC; accept valid /24 directed broadcast
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/tools/wol", strings.NewReader(`{"target_mac":"AA:BB:CC:11:22:33","interface_prefix":"255.255.255.255/32"}`)))
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for 255.255.255.255 WoL, got %d", rec.Code)
	}
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/tools/wol", strings.NewReader(`{"target_mac":"01:00:5E:00:00:01","interface_prefix":"192.168.1.42/24"}`)))
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for multicast MAC WoL, got %d", rec.Code)
	}
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/tools/wol", strings.NewReader(`{"target_mac":"AA:BB:CC:11:22:33","interface_prefix":"192.168.1.42/24"}`)))
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), "192.168.1.255") {
		t.Fatalf("expected valid directed broadcast WoL, got %d %s", rec.Code, rec.Body.String())
	}
}

func TestCameraAuditUsesStoredDevicesAndBulkDiscoverySummaryEvent(t *testing.T) {
	hosts := make([]discovery.DiscoveredHost, 0, 8)
	for i := 10; i < 18; i++ {
		mac := fmt.Sprintf("00:11:22:33:44:%02X", i)
		hosts = append(hosts, discovery.DiscoveredHost{
			IP:        fmt.Sprintf("192.168.55.%d", i),
			Family:    "ipv4",
			Scope:     "on_link",
			MAC:       &mac,
			MACSource: strPtr("arp"),
			Responded: true,
		})
	}
	sc := &fakeScanner{
		onLinkPrefixes: []netip.Prefix{netip.MustParsePrefix("192.168.55.0/24")},
		scanFn: func(_ context.Context, _ discovery.ScanOptions) (discovery.BasicScanReport, error) {
			return discovery.BasicScanReport{
				NoSyntheticDevices: true,
				NetworkIdentity: discovery.NetworkIdentityInputs{
					ConnectionType: "ethernet",
					WifiSSIDAccess: "not_required",
					Subnet:         strPtr("192.168.55.0/24"),
					GatewayIP:      strPtr("192.168.55.1"),
				},
				Hosts: hosts,
			}, nil
		},
	}
	var gotAuditTargets int
	tr := fakeToolsRunner{
		auditFn: func(_ context.Context, targets []camera_audit.Target, opts camera_audit.Options) (camera_audit.AuditReport, error) {
			gotAuditTargets = len(targets)
			return camera_audit.AuditReport{
				RuleVersion:             "v0",
				ClientIsolationDetected: opts.ObservedOtherDevices == 0 && len(targets) == 0,
				Findings:                []camera_audit.Finding{},
			}, nil
		},
	}
	_, _, srv := newExtTestServer(t, tr, sc)
	mux := srv.Handler()

	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/scans", strings.NewReader(`{"mode":"quick"}`)))
	if rec.Code != http.StatusAccepted {
		t.Fatalf("expected 202, got %d %s", rec.Code, rec.Body.String())
	}
	waitScanDone(t, mux)

	// >5 new unknown devices => 1 summary device_joined info event (not 8 warning rows).
	evRec := httptest.NewRecorder()
	mux.ServeHTTP(evRec, httptest.NewRequest(http.MethodGet, "/events?after_seq=0", nil))
	var page generated.EventsPage
	if err := json.Unmarshal(evRec.Body.Bytes(), &page); err != nil {
		t.Fatalf("decode events: %v", err)
	}
	if len(page.Events) != 1 || page.Events[0].EventType != generated.DeviceJoined || page.Events[0].Severity != generated.Info {
		t.Fatalf("expected single info summary event on bulk discovery, got %+v", page.Events)
	}

	// POST /camera-audit/run with omitted target_ips loads the 8 stored devices & reports ClientIsolationDetected=false.
	camRec := httptest.NewRecorder()
	mux.ServeHTTP(camRec, httptest.NewRequest(http.MethodPost, "/camera-audit/run", strings.NewReader(`{}`)))
	if camRec.Code != http.StatusOK {
		t.Fatalf("expected 200, got %d %s", camRec.Code, camRec.Body.String())
	}
	var camRep generated.CameraAuditReport
	if err := json.Unmarshal(camRec.Body.Bytes(), &camRep); err != nil {
		t.Fatalf("decode camera report: %v", err)
	}
	if gotAuditTargets != 8 {
		t.Fatalf("expected 8 stored devices passed to camera_audit, got %d", gotAuditTargets)
	}
	if camRep.ClientIsolationDetected {
		t.Fatalf("expected ClientIsolationDetected=false with 8 devices on network")
	}
}

func TestSecurityGuardsAndValidationBounds(t *testing.T) {
	// Historical DB network_profiles entry MUST NOT authorize portscan or camera_audit
	// when active adapter prefixes are empty!
	st, _, srv := newExtTestServer(t, fakeToolsRunner{}, &fakeScanner{onLinkPrefixes: nil})
	mux := srv.Handler()
	nowStr := time.Now().UTC().Format(time.RFC3339Nano)
	_, err := st.Writer().ExecContext(context.Background(),
		`INSERT INTO network_profiles (network_id, connection_type, identity_confidence, subnet, gateway_ip, wifi_ssid_access, first_seen_at, last_seen_at)
		 VALUES ('net_hist', 'ethernet', 'high', '192.168.99.0/24', '192.168.99.1', 'not_required', ?, ?)`,
		nowStr, nowStr)
	if err != nil {
		t.Fatalf("seed historical network: %v", err)
	}

	// 1. Portscan against historical subnet is denied when active on-link prefixes are empty.
	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/tools/portscan",
		strings.NewReader(`{"target":"192.168.99.10","ports":[80]}`)))
	if rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), "explicit_external_target_required") {
		t.Fatalf("expected historical subnet blocked on portscan, got %d %s", rec.Code, rec.Body.String())
	}

	// 2. Camera audit without active on-link scope returns explicit 400 no_on_link_scope (not silent 0 findings).
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/camera-audit/run", strings.NewReader(`{}`)))
	if rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), "no_on_link_scope") {
		t.Fatalf("expected 400 no_on_link_scope, got %d %s", rec.Code, rec.Body.String())
	}

	// 3. Camera audit layer enforcement & target_ips cap with active scope.
	var capturedTargets []camera_audit.Target
	_, _, scopedSrv := newExtTestServer(t, fakeToolsRunner{
		auditFn: func(_ context.Context, targets []camera_audit.Target, _ camera_audit.Options) (camera_audit.AuditReport, error) {
			capturedTargets = targets
			return camera_audit.AuditReport{RuleVersion: "v0", Findings: []camera_audit.Finding{}}, nil
		},
	}, &fakeScanner{
		onLinkPrefixes: []netip.Prefix{netip.MustParsePrefix("192.168.10.0/24")},
	})
	scopedMux := scopedSrv.Handler()

	rec = httptest.NewRecorder()
	scopedMux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/camera-audit/run",
		strings.NewReader(`{"layers":["bogus_layer"]}`)))
	if rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), "unsupported_layers") {
		t.Fatalf("expected 400 unsupported_layers for unknown layer, got %d %s", rec.Code, rec.Body.String())
	}

	// All 5 wired Layer-1 layers are accepted and port_probe populates Dahua 37777 / XMeye 34567.
	rec = httptest.NewRecorder()
	scopedMux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/camera-audit/run",
		strings.NewReader(`{"target_ips":["192.168.10.20"],"layers":["mdns","ssdp","onvif","port_probe","http_rtsp_banner"]}`)))
	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200 for all 5 wired layers, got %d %s", rec.Code, rec.Body.String())
	}
	if len(capturedTargets) != 1 || len(capturedTargets[0].VendorPorts) != 2 || capturedTargets[0].VendorPorts[0] != 37777 || capturedTargets[0].VendorPorts[1] != 34567 {
		t.Fatalf("expected VendorPorts [37777 34567] for port_probe, got %+v", capturedTargets)
	}

	ips := make([]string, 65)
	for i := range ips {
		ips[i] = fmt.Sprintf("192.168.10.%d", i+1)
	}
	tooManyBody, _ := json.Marshal(map[string]any{"target_ips": ips})
	rec = httptest.NewRecorder()
	scopedMux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/camera-audit/run", strings.NewReader(string(tooManyBody))))
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for >64 target_ips, got %d %s", rec.Code, rec.Body.String())
	}

	// 4. OpenAPI numeric bounds, DNS record_type, DNS non-53 port, purge days, and trailing JSON rejection.
	badCases := []struct {
		name string
		path string
		body string
	}{
		{"ping count>50", "/tools/ping", `{"target":"127.0.0.1","count":51}`},
		{"ping timeout<100", "/tools/ping", `{"target":"127.0.0.1","timeout_ms":50}`},
		{"ping trailing json", "/tools/ping", `{"target":"127.0.0.1"}{"extra":1}`},
		{"traceroute max_hops>30", "/tools/traceroute", `{"target":"127.0.0.1","max_hops":31}`},
		{"dns invalid record_type", "/tools/dns", `{"domain":"example.com","resolvers":["1.1.1.1"],"record_type":"ANY"}`},
		{"dns non-53 remote port", "/tools/dns", `{"domain":"example.com","resolvers":["1.1.1.1:8080"]}`},
		{"portscan concurrency>32", "/tools/portscan", `{"target":"192.168.10.5","ports":[80],"concurrency":33}`},
		{"portscan timeout<50", "/tools/portscan", `{"target":"192.168.10.5","ports":[80],"timeout_ms":10}`},
		{"portscan port out of range", "/tools/portscan", `{"target":"192.168.10.5","ports":[70000]}`},
		{"purge standard_days=0", "/storage/purge", `{"confirm":true,"standard_days":0}`},
	}
	for _, tc := range badCases {
		rec = httptest.NewRecorder()
		scopedMux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, tc.path, strings.NewReader(tc.body)))
		if rec.Code != http.StatusBadRequest {
			t.Fatalf("%s: expected 400, got %d body=%s", tc.name, rec.Code, rec.Body.String())
		}
	}
}
