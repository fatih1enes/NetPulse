package api_test

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/google/uuid"

	"netpulse/engine/internal/api"
	"netpulse/engine/internal/api/generated"
	"netpulse/engine/internal/discovery"
	"netpulse/engine/internal/fingerprint"
	"netpulse/engine/internal/monitor"
	"netpulse/engine/internal/storage"
)

type fakeScanner struct {
	mu             sync.Mutex
	validateFn     func(ctx context.Context, opts discovery.ScanOptions) error
	scanFn         func(ctx context.Context, opts discovery.ScanOptions) (discovery.BasicScanReport, error)
	capsRep        discovery.CapabilitiesReport
	onLinkPrefixes []netip.Prefix
}

func (f *fakeScanner) ActiveOnLinkPrefixes(_ context.Context) []netip.Prefix {
	f.mu.Lock()
	defer f.mu.Unlock()
	if len(f.onLinkPrefixes) == 0 {
		return nil
	}
	cp := make([]netip.Prefix, len(f.onLinkPrefixes))
	copy(cp, f.onLinkPrefixes)
	return cp
}

func (f *fakeScanner) ValidateScan(ctx context.Context, opts discovery.ScanOptions) error {
	f.mu.Lock()
	fn := f.validateFn
	f.mu.Unlock()
	if fn != nil {
		return fn(ctx, opts)
	}
	return nil
}

func (f *fakeScanner) Scan(ctx context.Context, opts discovery.ScanOptions) (discovery.BasicScanReport, error) {
	f.mu.Lock()
	fn := f.scanFn
	f.mu.Unlock()
	if fn != nil {
		return fn(ctx, opts)
	}
	return discovery.BasicScanReport{NoSyntheticDevices: true}, nil
}

func (f *fakeScanner) Capabilities(_ context.Context) discovery.CapabilitiesReport {
	if f.capsRep.Engine == "" {
		return discovery.CapabilitiesReport{
			Engine:               "test-engine",
			PlatformVersion:      "10.0.26300",
			LocalNetworkAccess:   "not_required",
			WifiSSIDAccess:       "denied",
			MacDiscovery:         true,
			NeighborTableMonitor: true,
			TracerouteMode:       "unavailable",
		}
	}
	return f.capsRep
}

func newTestAPIServer(t *testing.T, sc api.Scanner) (*storage.Store, *monitor.Engine, *api.Server) {
	t.Helper()
	dbPath := filepath.Join(t.TempDir(), "netpulse.db")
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
		EngineVersion: "0.2.0-test",
		Store:         st,
		Monitor:       mon,
		Scanner:       sc,
	})
	return st, mon, srv
}

func strPtr(s string) *string { return &s }

func TestRESTEndpointsAndCameraAudit(t *testing.T) {
	sc := &fakeScanner{
		scanFn: func(_ context.Context, opts discovery.ScanOptions) (discovery.BasicScanReport, error) {
			if opts.AllowSampleCap {
				t.Errorf("POST /scans must pass AllowSampleCap=false to refuse > /24 subnets")
			}
			return discovery.BasicScanReport{
				Platform:           "windows",
				OSVersion:          "10.0.26300",
				NoSyntheticDevices: true,
				NetworkIdentity: discovery.NetworkIdentityInputs{
					ConnectionType:     "wifi",
					WifiSSIDAccess:     "denied",
					InterfaceGUID:      strPtr("{guid-1}"),
					Subnet:             strPtr("192.168.1.0/24"),
					GatewayIP:          strPtr("192.168.1.1"),
					IdentityConfidence: "low",
				},
				Hosts: []discovery.DiscoveredHost{
					{IP: "192.168.1.1", Family: "ipv4", Scope: "on_link", MAC: strPtr("AA:BB:CC:11:22:01"), MACSource: strPtr("arp"), IsGateway: true},
					// Verify v2 MacSource (mdns_txt) is preserved while unknown bogus source is sanitized to NULL.
					{IP: "192.168.1.25", Family: "ipv4", Scope: "on_link", MAC: strPtr("AA:BB:CC:11:22:25"), MACSource: strPtr("mdns_txt")},
					{IP: "192.168.1.26", Family: "ipv4", Scope: "on_link", MAC: strPtr("AA:BB:CC:11:22:26"), MACSource: strPtr("bogus_src")},
				},
			}, nil
		},
	}
	st, _, srv := newTestAPIServer(t, sc)
	mux := srv.Handler()

	// Initial empty state
	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/health", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("GET /health status=%d", rec.Code)
	}
	var hs generated.HealthStatus
	if err := json.Unmarshal(rec.Body.Bytes(), &hs); err != nil {
		t.Fatalf("unmarshal health: %v", err)
	}
	if hs.CurrentNetworkId != nil || hs.LatestSeq != 0 {
		t.Fatalf("expected empty health state, got %+v", hs)
	}

	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/capabilities", nil))
	var caps generated.Capabilities
	if err := json.Unmarshal(rec.Body.Bytes(), &caps); err != nil {
		t.Fatalf("unmarshal caps: %v", err)
	}
	if caps.WifiSsidAccess != generated.Denied || caps.LocalNetworkAccess != generated.NotRequired {
		t.Fatalf("unexpected caps access flags: %+v", caps)
	}

	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/networks", nil))
	if strings.TrimSpace(rec.Body.String()) != "[]" {
		t.Fatalf("expected empty JSON array from /networks, got %s", rec.Body.String())
	}

	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/devices?status=invalid", nil))
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for invalid status filter, got %d", rec.Code)
	}

	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/devices/not-a-uuid", nil))
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for invalid device UUID, got %d", rec.Code)
	}

	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/devices/"+uuid.NewString(), nil))
	if rec.Code != http.StatusNotFound {
		t.Fatalf("expected 404 for unknown device UUID, got %d", rec.Code)
	}

	// Empty camera audit returns findings: []
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/camera-audit", nil))
	var emptyAudit generated.CameraAuditReport
	if err := json.Unmarshal(rec.Body.Bytes(), &emptyAudit); err != nil {
		t.Fatalf("unmarshal camera audit: %v", err)
	}
	if emptyAudit.Findings == nil || len(emptyAudit.Findings) != 0 {
		t.Fatalf("expected empty non-nil findings slice, got %+v", emptyAudit.Findings)
	}

	// Trigger POST /scans
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/scans", strings.NewReader(`{"mode":"quick"}`)))
	if rec.Code != http.StatusAccepted {
		t.Fatalf("POST /scans status=%d body=%s", rec.Code, rec.Body.String())
	}
	var job generated.ScanJob
	if err := json.Unmarshal(rec.Body.Bytes(), &job); err != nil {
		t.Fatalf("unmarshal ScanJob: %v", err)
	}
	if job.Status != generated.ScanJobStatusRunning {
		t.Fatalf("unexpected ScanJob: %+v", job)
	}
	waitScanDone(t, mux)

	// Verify /devices snapshot
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/devices", nil))
	var snap generated.DeviceSnapshot
	if err := json.Unmarshal(rec.Body.Bytes(), &snap); err != nil {
		t.Fatalf("unmarshal DeviceSnapshot: %v", err)
	}
	if len(snap.Devices) != 3 || snap.SnapshotSeq < 3 {
		t.Fatalf("unexpected snapshot: seq=%d devices=%d", snap.SnapshotSeq, len(snap.Devices))
	}

	// Verify mdns_txt preserved on .25 and bogus_src sanitized to nil on .26.
	foundMDNS := false
	foundSanitized := false
	for _, d := range snap.Devices {
		for _, a := range d.Addresses {
			if a.Ip == "192.168.1.25" {
				if a.MacSource == nil || *a.MacSource != generated.MacSourceMdnsTxt {
					t.Fatalf("expected mdns_txt preserved on .25, got %v", a.MacSource)
				}
				foundMDNS = true
			}
			if a.Ip == "192.168.1.26" {
				if a.MacSource != nil {
					t.Fatalf("expected unknown mac_source to be sanitized to nil on .26, got %v", *a.MacSource)
				}
				foundSanitized = true
			}
		}
	}
	if !foundMDNS || !foundSanitized {
		t.Fatalf("expected both .25 (mdns_txt=%v) and .26 (sanitized=%v)", foundMDNS, foundSanitized)
	}

	// Verify /camera-audit returns persisted camera with calibrated_confidence == nil
	camID := snap.Devices[0].DeviceId.String()
	if _, err := st.Writer().ExecContext(context.Background(),
		"UPDATE devices SET category = 'network_camera', heuristic_score = 75, calibrated_confidence = NULL WHERE device_id = ?",
		camID,
	); err != nil {
		t.Fatalf("update camera device: %v", err)
	}
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/camera-audit", nil))
	var audit generated.CameraAuditReport
	if err := json.Unmarshal(rec.Body.Bytes(), &audit); err != nil {
		t.Fatalf("unmarshal camera audit: %v", err)
	}
	if len(audit.Findings) != 1 || audit.Findings[0].CalibratedConfidence != nil || audit.Findings[0].SourceLayer != generated.CameraAuditFindingSourceLayerLan {
		t.Fatalf("unexpected camera audit finding: %+v", audit.Findings)
	}
	if audit.Findings[0].RiskLevel != generated.CameraAuditFindingRiskLevelHigh {
		t.Fatalf("expected high risk level for score 75, got %q", audit.Findings[0].RiskLevel)
	}

	// Verify /networks populated
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/networks", nil))
	var nets []generated.NetworkProfile
	if err := json.Unmarshal(rec.Body.Bytes(), &nets); err != nil {
		t.Fatalf("unmarshal networks: %v", err)
	}
	if len(nets) != 1 || nets[0].IdentityConfidence != generated.NetworkProfileIdentityConfidenceLow {
		t.Fatalf("unexpected networks: %+v", nets)
	}
}

func TestSnapshotSeqReadTransactionConsistency(t *testing.T) {
	st, _, srv := newTestAPIServer(t, &fakeScanner{})
	mux := srv.Handler()
	ctx := context.Background()
	nowStr := time.Now().UTC().Format(time.RFC3339Nano)

	const totalWrites = 60
	var wg sync.WaitGroup
	errCh := make(chan error, 4)

	// Writer atomically inserts 1 device + 1 event per transaction (so count == max(seq) ALWAYS).
	wg.Add(1)
	go func() {
		defer wg.Done()
		for i := 1; i <= totalWrites; i++ {
			tx, err := st.Writer().BeginTx(ctx, nil)
			if err != nil {
				errCh <- err
				return
			}
			devID := uuid.NewString()
			evID := uuid.NewString()
			if _, err := tx.ExecContext(ctx,
				`INSERT INTO devices (device_id, network_id, trust_state, status, missed_scans, first_seen_at, last_seen_at)
				 VALUES (?, 'net_race', 'unknown', 'online', 0, ?, ?)`,
				devID, nowStr, nowStr,
			); err != nil {
				_ = tx.Rollback()
				errCh <- err
				return
			}
			if _, err := tx.ExecContext(ctx,
				`INSERT INTO events (event_id, dedup_key, network_id, device_id, event_type, severity, summary, details_json, observed_at)
				 VALUES (?, ?, 'net_race', ?, 'device_joined', 'info', 'joined', '{}', ?)`,
				evID, fmt.Sprintf("net_race:join:%d", i), devID, nowStr,
			); err != nil {
				_ = tx.Rollback()
				errCh <- err
				return
			}
			if err := tx.Commit(); err != nil {
				errCh <- err
				return
			}
		}
	}()

	// Concurrent readers MUST ALWAYS observe len(Devices) == SnapshotSeq.
	for r := range 3 {
		wg.Add(1)
		go func(readerIdx int) {
			defer wg.Done()
			for range 60 {
				rec := httptest.NewRecorder()
				mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/devices?network_id=net_race", nil))
				if rec.Code != http.StatusOK {
					errCh <- fmt.Errorf("reader %d status=%d body=%s", readerIdx, rec.Code, rec.Body.String())
					return
				}
				var snap generated.DeviceSnapshot
				if err := json.Unmarshal(rec.Body.Bytes(), &snap); err != nil {
					errCh <- err
					return
				}
				if int64(len(snap.Devices)) != snap.SnapshotSeq {
					errCh <- fmt.Errorf("snapshot race detected! len(devices)=%d snapshot_seq=%d", len(snap.Devices), snap.SnapshotSeq)
					return
				}
			}
		}(r)
	}

	wg.Wait()
	close(errCh)
	for err := range errCh {
		t.Fatal(err)
	}
}

func TestHTTPMergeFlattensABCToCAndErrors(t *testing.T) {
	st, _, srv := newTestAPIServer(t, &fakeScanner{})
	mux := srv.Handler()
	ctx := context.Background()
	nowStr := time.Now().UTC().Format(time.RFC3339Nano)

	idA, idB, idC := uuid.NewString(), uuid.NewString(), uuid.NewString()
	for _, id := range []string{idA, idB, idC} {
		if _, err := st.Writer().ExecContext(ctx,
			`INSERT INTO devices (device_id, network_id, trust_state, status, missed_scans, first_seen_at, last_seen_at)
			 VALUES (?, 'net_merge', 'unknown', 'online', 0, ?, ?)`,
			id, nowStr, nowStr,
		); err != nil {
			t.Fatalf("insert device: %v", err)
		}
	}

	// Self-merge -> 400
	rec := httptest.NewRecorder()
	body := fmt.Sprintf(`{"source_device_id":"%s","target_device_id":"%s"}`, idA, idA)
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/devices/merge", strings.NewReader(body)))
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for self-merge, got %d", rec.Code)
	}

	// Missing UUID -> 404
	rec = httptest.NewRecorder()
	body = fmt.Sprintf(`{"source_device_id":"%s","target_device_id":"%s"}`, uuid.NewString(), idA)
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/devices/merge", strings.NewReader(body)))
	if rec.Code != http.StatusNotFound {
		t.Fatalf("expected 404 for missing device merge, got %d", rec.Code)
	}

	// A -> B
	rec = httptest.NewRecorder()
	body = fmt.Sprintf(`{"source_device_id":"%s","target_device_id":"%s"}`, idA, idB)
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/devices/merge", strings.NewReader(body)))
	if rec.Code != http.StatusOK {
		t.Fatalf("A->B merge failed: %d %s", rec.Code, rec.Body.String())
	}

	// B -> C (must flatten A -> C too!)
	rec = httptest.NewRecorder()
	body = fmt.Sprintf(`{"source_device_id":"%s","target_device_id":"%s"}`, idB, idC)
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/devices/merge", strings.NewReader(body)))
	if rec.Code != http.StatusOK {
		t.Fatalf("B->C merge failed: %d %s", rec.Code, rec.Body.String())
	}
	var root generated.Device
	if err := json.Unmarshal(rec.Body.Bytes(), &root); err != nil {
		t.Fatalf("unmarshal root device: %v", err)
	}
	if root.DeviceId.String() != idC {
		t.Fatalf("expected root C=%s, got %s", idC, root.DeviceId)
	}

	var mergedA, mergedB string
	if err := st.Reader().QueryRowContext(ctx, "SELECT merged_into FROM devices WHERE device_id = ?", idA).Scan(&mergedA); err != nil {
		t.Fatalf("read A merged_into: %v", err)
	}
	if err := st.Reader().QueryRowContext(ctx, "SELECT merged_into FROM devices WHERE device_id = ?", idB).Scan(&mergedB); err != nil {
		t.Fatalf("read B merged_into: %v", err)
	}
	if mergedA != idC || mergedB != idC {
		t.Fatalf("expected flattened tombstones A->C, B->C; got A->%s B->%s", mergedA, mergedB)
	}

	// GET /devices/{A} follows tombstone and returns C
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/devices/"+idA, nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("GET /devices/{A} status=%d", rec.Code)
	}
	var followed generated.Device
	if err := json.Unmarshal(rec.Body.Bytes(), &followed); err != nil {
		t.Fatalf("unmarshal followed device: %v", err)
	}
	if followed.DeviceId.String() != idC {
		t.Fatalf("expected tombstone follow to return C=%s, got %s", idC, followed.DeviceId)
	}
}

func TestStartScanLargeSubnetRejectedAndCancelled(t *testing.T) {
	sc := &fakeScanner{
		validateFn: func(_ context.Context, opts discovery.ScanOptions) error {
			if !opts.ExplicitApproval {
				return discovery.ErrExplicitApprovalRequired
			}
			return nil
		},
		scanFn: func(_ context.Context, _ discovery.ScanOptions) (discovery.BasicScanReport, error) {
			return discovery.BasicScanReport{
				LargeSubnetGuardActive:   true,
				ExplicitApprovalRequired: true,
			}, discovery.ErrExplicitApprovalRequired
		},
	}
	_, _, srv := newTestAPIServer(t, sc)
	mux := srv.Handler()

	// > /24 refusal
	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/scans", strings.NewReader(`{"mode":"full"}`)))
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for > /24 refusal, got %d body=%s", rec.Code, rec.Body.String())
	}
	var errResp generated.ErrorResponse
	if err := json.Unmarshal(rec.Body.Bytes(), &errResp); err != nil {
		t.Fatalf("decode error: %v", err)
	}
	if errResp.Details == nil || (*errResp.Details)["reason"] != "explicit_approval_required" {
		t.Fatalf("expected explicit_approval_required detail, got %+v", errResp)
	}

	// Explicit cancellation via POST /scans/cancel (async POST /scans returns 202 immediately)
	started := make(chan struct{})
	sc.mu.Lock()
	sc.validateFn = nil
	sc.scanFn = func(ctx context.Context, _ discovery.ScanOptions) (discovery.BasicScanReport, error) {
		close(started)
		<-ctx.Done()
		return discovery.BasicScanReport{}, ctx.Err()
	}
	sc.mu.Unlock()

	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/scans", strings.NewReader(`{"mode":"quick"}`)))
	if rec.Code != http.StatusAccepted {
		t.Fatalf("expected immediate 202 Accepted for async scan, got %d body=%s", rec.Code, rec.Body.String())
	}
	<-started
	cancelRec := httptest.NewRecorder()
	mux.ServeHTTP(cancelRec, httptest.NewRequest(http.MethodPost, "/scans/cancel", nil))
	if cancelRec.Code != http.StatusOK {
		t.Fatalf("expected 200 on POST /scans/cancel, got %d", cancelRec.Code)
	}
	waitScanDone(t, mux)
	gotRec := httptest.NewRecorder()
	mux.ServeHTTP(gotRec, httptest.NewRequest(http.MethodGet, "/scans/progress", nil))
	if !strings.Contains(gotRec.Body.String(), `"cancelled":true`) {
		t.Fatalf("expected cancelled=true in /scans/progress, got %s", gotRec.Body.String())
	}

	// Lock MUST be released after cancellation so a new scan succeeds.
	sc.mu.Lock()
	sc.scanFn = func(_ context.Context, _ discovery.ScanOptions) (discovery.BasicScanReport, error) {
		return discovery.BasicScanReport{NoSyntheticDevices: true}, nil
	}
	sc.mu.Unlock()
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/scans", strings.NewReader(`{"mode":"quick"}`)))
	if rec.Code != http.StatusAccepted {
		t.Fatalf("expected 202 after lock release, got %d body=%s", rec.Code, rec.Body.String())
	}
}

func TestEvents410GoneAndSSEResyncRequiredZeroDup(t *testing.T) {
	st, mon, srv := newTestAPIServer(t, &fakeScanner{})
	ctx := context.Background()
	oldTime := time.Now().UTC().Add(-45 * 24 * time.Hour)
	newTime := time.Now().UTC()

	// Seed 3 expired events and 2 fresh events
	for i := 1; i <= 3; i++ {
		if _, _, err := mon.AppendEvent(ctx, monitor.EventInput{
			NetworkID:  "net_ev",
			DedupKey:   fmt.Sprintf("old_%d", i),
			EventType:  generated.DeviceJoined,
			Severity:   generated.Info,
			Summary:    "old",
			ObservedAt: oldTime.Add(time.Duration(i) * time.Second),
		}); err != nil {
			t.Fatalf("seed old event: %v", err)
		}
	}
	for i := 4; i <= 5; i++ {
		if _, _, err := mon.AppendEvent(ctx, monitor.EventInput{
			NetworkID:  "net_ev",
			DedupKey:   fmt.Sprintf("new_%d", i),
			EventType:  generated.DeviceJoined,
			Severity:   generated.Info,
			Summary:    "new",
			ObservedAt: newTime.Add(time.Duration(i) * time.Second),
		}); err != nil {
			t.Fatalf("seed new event: %v", err)
		}
	}

	purgeRep, err := st.Purge(ctx, newTime.Add(10*time.Second), storage.DefaultRetentionPolicy(), false)
	if err != nil || purgeRep.DeletedEvents != 3 {
		t.Fatalf("expected 3 purged events, got %+v err=%v", purgeRep, err)
	}

	const token = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"

	// Wrap Server inside real LoopbackHandler on a real httptest server.
	var boundPort int
	httpSrv := httptest.NewUnstartedServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		api.NewLoopbackHandler(api.LoopbackConfig{
			BoundPort:     boundPort,
			BearerToken:   token,
			EngineVersion: "0.2.0-test",
		}, srv.Handler()).ServeHTTP(w, r)
	}))
	httpSrv.Start()
	defer httpSrv.Close()
	boundAddr := httpSrv.Listener.Addr().String()
	_, _ = fmt.Sscanf(boundAddr, "127.0.0.1:%d", &boundPort)
	baseURL := "http://" + boundAddr

	// 1. JSON cursor gap via after_seq -> 410 Gone
	req, _ := http.NewRequest(http.MethodGet, baseURL+"/events?after_seq=1", nil)
	req.Header.Set("Authorization", "Bearer "+token)
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatalf("GET /events?after_seq=1: %v", err)
	}
	raw, _ := io.ReadAll(resp.Body)
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusGone {
		t.Fatalf("expected 410 Gone, got %d body=%s", resp.StatusCode, string(raw))
	}

	// 2. JSON cursor gap via Last-Event-ID -> 410 Gone
	req, _ = http.NewRequest(http.MethodGet, baseURL+"/events", nil)
	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set("Last-Event-ID", "1")
	resp, err = http.DefaultClient.Do(req)
	if err != nil {
		t.Fatalf("GET /events Last-Event-ID: %v", err)
	}
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusGone {
		t.Fatalf("expected 410 Gone for Last-Event-ID, got %d", resp.StatusCode)
	}

	// 3. Valid cursor after_seq=4 -> 200 [seq=5]
	req, _ = http.NewRequest(http.MethodGet, baseURL+"/events?after_seq=4", nil)
	req.Header.Set("Authorization", "Bearer "+token)
	resp, err = http.DefaultClient.Do(req)
	if err != nil {
		t.Fatalf("GET /events?after_seq=4: %v", err)
	}
	var page generated.EventsPage
	if err := json.NewDecoder(resp.Body).Decode(&page); err != nil {
		_ = resp.Body.Close()
		t.Fatalf("decode page: %v", err)
	}
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusOK || len(page.Events) != 1 || page.Events[0].Seq != 5 {
		t.Fatalf("expected single seq=5 event, got status=%d page=%+v", resp.StatusCode, page)
	}

	// 4. SSE rejected with Origin / Sec-Fetch-Site / query token
	for _, tc := range []struct {
		url     string
		headers map[string]string
		want    int
	}{
		{baseURL + "/events?token=" + token, map[string]string{"Accept": "text/event-stream", "Authorization": "Bearer " + token}, http.StatusBadRequest},
		{baseURL + "/events?after_seq=4", map[string]string{"Accept": "text/event-stream", "Authorization": "Bearer " + token, "Origin": "https://evil.example"}, http.StatusForbidden},
		{baseURL + "/events?after_seq=4", map[string]string{"Accept": "text/event-stream", "Authorization": "Bearer " + token, "Sec-Fetch-Site": "cross-site"}, http.StatusForbidden},
	} {
		rq, _ := http.NewRequest(http.MethodGet, tc.url, nil)
		for k, v := range tc.headers {
			rq.Header.Set(k, v)
		}
		rp, err := http.DefaultClient.Do(rq)
		if err != nil {
			t.Fatalf("security SSE req failed: %v", err)
		}
		_ = rp.Body.Close()
		if rp.StatusCode != tc.want {
			t.Fatalf("SSE security status=%d want=%d url=%s", rp.StatusCode, tc.want, tc.url)
		}
	}

	// 5. SSE stale cursor -> emits EXACTLY ONE resync_required frame
	req, _ = http.NewRequest(http.MethodGet, baseURL+"/events?after_seq=1", nil)
	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set("Accept", "text/event-stream")
	resp, err = http.DefaultClient.Do(req)
	if err != nil {
		t.Fatalf("SSE resync req: %v", err)
	}
	sseBody, _ := io.ReadAll(resp.Body)
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusOK || !strings.Contains(resp.Header.Get("Content-Type"), "text/event-stream") {
		t.Fatalf("unexpected SSE headers/status: %d %v", resp.StatusCode, resp.Header)
	}
	if strings.Count(string(sseBody), "event: resync_required\n") != 1 {
		t.Fatalf("expected exactly 1 resync_required frame, got: %s", string(sseBody))
	}

	// 6. Live SSE stream after snapshot_seq=5 delivers seq=6 and seq=7 with zero duplicates
	streamCtx, streamCancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer streamCancel()
	req, _ = http.NewRequestWithContext(streamCtx, http.MethodGet, baseURL+"/events?after_seq=5", nil)
	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set("Accept", "text/event-stream")
	resp, err = http.DefaultClient.Do(req)
	if err != nil {
		t.Fatalf("live SSE req: %v", err)
	}
	defer func() { _ = resp.Body.Close() }()

	// Emit seq=6 and seq=7 (and duplicate publish of seq=6 to prove dedup!)
	go func() {
		time.Sleep(50 * time.Millisecond)
		ev6, ok, err := mon.AppendEvent(ctx, monitor.EventInput{
			NetworkID: "net_ev", DedupKey: "live_6", EventType: generated.DeviceJoined, Severity: generated.Info, Summary: "ev6", ObservedAt: time.Now().UTC(),
		})
		if err == nil && ok {
			srv.PublishEvent(ev6)
			srv.PublishEvent(ev6) // duplicate broadcast MUST be ignored by seq filter
		}
		ev7, ok, err := mon.AppendEvent(ctx, monitor.EventInput{
			NetworkID: "net_ev", DedupKey: "live_7", EventType: generated.IpChanged, Severity: generated.Info, Summary: "ev7", ObservedAt: time.Now().UTC(),
		})
		if err == nil && ok {
			srv.PublishEvent(ev7)
		}
	}()

	reader := bufio.NewReader(resp.Body)
	var gotSeqs []int64
	var frameBuf bytes.Buffer
	for len(gotSeqs) < 2 {
		line, err := reader.ReadString('\n')
		if err != nil {
			t.Fatalf("read SSE line failed (got=%v): %v", gotSeqs, err)
		}
		if strings.HasPrefix(line, ":") {
			continue
		}
		if line == "\n" || line == "\r\n" {
			dataIdx := bytes.Index(frameBuf.Bytes(), []byte("data: "))
			if dataIdx >= 0 {
				rawJSON := bytes.TrimSpace(frameBuf.Bytes()[dataIdx+len("data: "):])
				env, decErr := api.DecodeEventEnvelope(rawJSON)
				if decErr != nil {
					t.Fatalf("decode SSE payload: %v", decErr)
				}
				gotSeqs = append(gotSeqs, env.Seq)
			}
			frameBuf.Reset()
			continue
		}
		frameBuf.WriteString(line)
	}
	if gotSeqs[0] != 6 || gotSeqs[1] != 7 {
		t.Fatalf("expected live seqs [6 7] with zero dup/loss, got %v", gotSeqs)
	}
}

func TestScanPersistsOUIVendorFromOUIDB(t *testing.T) {
	ouiPath := filepath.Join("..", "..", "..", "fixtures", "golden_networks", "ieee_test_subset.db")
	ouiDB, err := fingerprint.OpenOUIDatabase(ouiPath)
	if err != nil {
		t.Fatalf("OpenOUIDatabase: %v", err)
	}
	defer func() { _ = ouiDB.Close() }()

	ctx := context.Background()
	st, err := storage.Open(ctx, filepath.Join(t.TempDir(), "test.db"), "")
	if err != nil {
		t.Fatalf("open storage: %v", err)
	}
	defer func() { _ = st.Close() }()
	if _, err := st.Migrate(ctx, nil); err != nil {
		t.Fatalf("migrate: %v", err)
	}

	globalMAC := "00:12:34:AA:BB:CC"
	laaMAC := "02:12:34:AA:BB:CC"
	sc := &fakeScanner{
		scanFn: func(_ context.Context, _ discovery.ScanOptions) (discovery.BasicScanReport, error) {
			return discovery.BasicScanReport{
				NoSyntheticDevices: true,
				NetworkIdentity: discovery.NetworkIdentityInputs{
					ConnectionType: "ethernet",
					WifiSSIDAccess: "not_required",
					Subnet:         strPtr("192.168.50.0/24"),
					GatewayIP:      strPtr("192.168.50.1"),
				},
				Hosts: []discovery.DiscoveredHost{
					{IP: "192.168.50.10", Family: "ipv4", Scope: "on_link", MAC: &globalMAC, MACSource: strPtr("arp"), Responded: true},
					{IP: "192.168.50.11", Family: "ipv4", Scope: "on_link", MAC: &laaMAC, MACSource: strPtr("arp"), Responded: true},
				},
			}, nil
		},
	}

	srv := api.NewServer(api.ServerConfig{
		EngineVersion: "test",
		Store:         st,
		Scanner:       sc,
		OUIDB:         ouiDB,
	})
	mux := srv.Handler()

	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/scans", strings.NewReader(`{"mode":"quick"}`)))
	if rec.Code != http.StatusAccepted {
		t.Fatalf("expected 202, got %d %s", rec.Code, rec.Body.String())
	}
	waitScanDone(t, mux)

	dRec := httptest.NewRecorder()
	mux.ServeHTTP(dRec, httptest.NewRequest(http.MethodGet, "/devices", nil))
	var snap generated.DeviceSnapshot
	if err := json.Unmarshal(dRec.Body.Bytes(), &snap); err != nil {
		t.Fatalf("decode devices: %v", err)
	}
	if len(snap.Devices) != 2 {
		t.Fatalf("expected 2 devices, got %d", len(snap.Devices))
	}
	var gotGlobal, gotLAA *string
	for _, d := range snap.Devices {
		if len(d.Addresses) > 0 && d.Addresses[0].Ip == "192.168.50.10" {
			gotGlobal = d.Identity.Vendor
		}
		if len(d.Addresses) > 0 && d.Addresses[0].Ip == "192.168.50.11" {
			gotLAA = d.Identity.Vendor
		}
	}
	if gotGlobal == nil || *gotGlobal != "TEST_SUBSET Hikvision Digital Technology" {
		t.Fatalf("expected global MAC vendor populated from OUIDB, got %v", gotGlobal)
	}
	if gotLAA != nil {
		t.Fatalf("expected nil vendor for LAA MAC, got %q", *gotLAA)
	}
}

func TestCancelScanDuringPreValidationClosesRaceWindow(t *testing.T) {
	inValidate := make(chan struct{})
	releaseValidate := make(chan struct{})
	var sawCancelledCtx bool

	sc := &fakeScanner{
		validateFn: func(_ context.Context, _ discovery.ScanOptions) error {
			close(inValidate)
			<-releaseValidate
			return nil
		},
		scanFn: func(ctx context.Context, _ discovery.ScanOptions) (discovery.BasicScanReport, error) {
			sawCancelledCtx = ctx.Err() != nil
			if ctx.Err() != nil {
				return discovery.BasicScanReport{Cancelled: true, NoSyntheticDevices: true}, ctx.Err()
			}
			return discovery.BasicScanReport{NoSyntheticDevices: true}, nil
		},
	}

	st, _, srv := newTestAPIServer(t, sc)
	mux := srv.Handler()

	startDone := make(chan int, 1)
	go func() {
		rec := httptest.NewRecorder()
		mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/scans", strings.NewReader(`{"mode":"quick"}`)))
		startDone <- rec.Code
	}()

	// Fire POST /scans/cancel WHILE handleStartScan is between s.scanning=true and s.scanCancel=cancel.
	<-inValidate
	cancelRec := httptest.NewRecorder()
	mux.ServeHTTP(cancelRec, httptest.NewRequest(http.MethodPost, "/scans/cancel", nil))
	if cancelRec.Code != http.StatusOK {
		t.Fatalf("cancel status=%d body=%s", cancelRec.Code, cancelRec.Body.String())
	}
	close(releaseValidate)

	code := <-startDone
	if code != http.StatusAccepted {
		t.Fatalf("expected 202 from startScan, got %d", code)
	}
	waitScanDone(t, mux)

	if !sawCancelledCtx {
		t.Fatal("expected pending cancel to propagate to scanCtx before background execution")
	}
	var status string
	if err := st.Reader().QueryRowContext(context.Background(), "SELECT status FROM scan_runs ORDER BY started_at DESC LIMIT 1").Scan(&status); err != nil {
		t.Fatalf("query scan_runs status: %v", err)
	}
	if status != "cancelled" {
		t.Fatalf("expected scan_runs.status='cancelled', got %q", status)
	}
}

func TestSSEBacklogOver500AndOverflowEmitResyncAndClose(t *testing.T) {
	st, mon, srv := newTestAPIServer(t, &fakeScanner{})
	ctx := context.Background()
	now := time.Now().UTC()

	// Seed 505 events -> GET /events SSE with after_seq=0 must flush 500, emit resync_required (seq > 505), and close.
	for i := 1; i <= 505; i++ {
		_, _, err := mon.AppendEvent(ctx, monitor.EventInput{
			NetworkID:  "net_sse",
			DedupKey:   fmt.Sprintf("k-%d", i),
			EventType:  generated.DeviceJoined,
			Severity:   generated.Info,
			Summary:    "ev",
			ObservedAt: now,
		})
		if err != nil {
			t.Fatalf("seed event %d: %v", i, err)
		}
	}

	ts := httptest.NewServer(srv.Handler())
	defer ts.Close()

	req, _ := http.NewRequestWithContext(ctx, http.MethodGet, ts.URL+"/events?after_seq=0", nil)
	req.Header.Set("Accept", "text/event-stream")
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatalf("SSE backlog request: %v", err)
	}
	body, err := io.ReadAll(resp.Body)
	_ = resp.Body.Close()
	if err != nil {
		t.Fatalf("read SSE backlog body: %v", err)
	}
	if !strings.Contains(string(body), "event: resync_required\n") {
		t.Fatalf("expected resync_required frame when backlog > 500, got tail: %s", string(body[max(0, len(body)-400):]))
	}
	if strings.Contains(string(body), "id: 1\nevent: resync_required\n") {
		t.Fatal("resync_required synthetic seq must never collide with seq=1")
	}

	// Overflow test: use a blocking ResponseWriter so handleEventsSSE is deterministically
	// stalled mid-write while 129 live events (>128 buffer) overflow sub.ch.
	_ = st // keep reference clear
	bw := &blockingSSEWriter{
		hdr:     make(http.Header),
		flushed: make(chan struct{}),
		blocked: make(chan struct{}),
		release: make(chan struct{}),
	}
	req2, _ := http.NewRequestWithContext(ctx, http.MethodGet, "/events?after_seq=505", nil)
	req2.RemoteAddr = "127.0.0.1:54321"
	req2.Header.Set("Accept", "text/event-stream")
	doneServe := make(chan struct{})
	go func() {
		defer close(doneServe)
		srv.Handler().ServeHTTP(bw, req2)
	}()

	<-bw.flushed
	// First event wakes the handler and parks it inside bw.Write().
	srv.PublishEvent(generated.EventEnvelope{
		EventId:    uuid.New(),
		Seq:        506,
		DedupKey:   "burst-506",
		NetworkId:  "net_sse",
		EventType:  generated.DeviceJoined,
		Severity:   generated.Info,
		Summary:    "burst",
		Details:    map[string]any{},
		ObservedAt: now,
	})
	<-bw.blocked

	// Next 129 events fill the 128-slot channel and trigger sub.overflow.
	for i := 507; i <= 635; i++ {
		srv.PublishEvent(generated.EventEnvelope{
			EventId:    uuid.New(),
			Seq:        int64(i),
			DedupKey:   fmt.Sprintf("burst-%d", i),
			NetworkId:  "net_sse",
			EventType:  generated.DeviceJoined,
			Severity:   generated.Info,
			Summary:    "burst",
			Details:    map[string]any{},
			ObservedAt: now,
		})
	}
	close(bw.release)

	select {
	case <-doneServe:
	case <-time.After(3 * time.Second):
		t.Fatal("expected SSE stream to emit resync_required and close on overflow")
	}
	bw.mu.Lock()
	out := bw.buf.String()
	bw.mu.Unlock()
	if !strings.Contains(out, "event: resync_required\n") {
		t.Fatalf("expected resync_required on subscriber queue overflow, got len=%d", len(out))
	}
}

type blockingSSEWriter struct {
	mu          sync.Mutex
	hdr         http.Header
	buf         bytes.Buffer
	flushed     chan struct{}
	blocked     chan struct{}
	release     chan struct{}
	flushedOnce sync.Once
	blockedOnce sync.Once
}

func (b *blockingSSEWriter) Header() http.Header { return b.hdr }

func (b *blockingSSEWriter) WriteHeader(int) {}

func (b *blockingSSEWriter) Flush() {
	b.flushedOnce.Do(func() { close(b.flushed) })
}

func (b *blockingSSEWriter) Write(p []byte) (int, error) {
	b.blockedOnce.Do(func() {
		close(b.blocked)
		<-b.release
	})
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.buf.Write(p)
}
