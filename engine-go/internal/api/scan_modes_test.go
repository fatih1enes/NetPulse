package api_test

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"strings"
	"testing"
	"time"

	"netpulse/engine/internal/api/generated"
	"netpulse/engine/internal/discovery"
)

type planDrivenScanner struct {
	hostIP   netip.Addr
	bits     uint8
	onLink   []netip.Prefix
	lastOpts discovery.ScanOptions
	cancelAt bool
}

func (p *planDrivenScanner) Capabilities(_ context.Context) discovery.CapabilitiesReport {
	return discovery.CapabilitiesReport{
		Engine:             "mock",
		PlatformVersion:    "10.0.26300",
		LocalNetworkAccess: "not_required",
		WifiSSIDAccess:     "granted",
		TracerouteMode:     "icmp_ttl",
	}
}

func (p *planDrivenScanner) ValidateScan(_ context.Context, opts discovery.ScanOptions) error {
	_, err := discovery.BuildScanPlan(p.hostIP, p.bits, p.onLink, opts)
	return err
}

func (p *planDrivenScanner) Scan(ctx context.Context, opts discovery.ScanOptions) (discovery.BasicScanReport, error) {
	p.lastOpts = opts
	plan, err := discovery.BuildScanPlan(p.hostIP, p.bits, p.onLink, opts)
	if err != nil {
		return discovery.BasicScanReport{
			ExplicitApprovalRequired: err == discovery.ErrExplicitApprovalRequired,
			NoSyntheticDevices:       true,
		}, err
	}
	if opts.OnProgress != nil {
		opts.OnProgress(discovery.ScanProgressSnapshot{
			Active:             true,
			ScanID:             opts.ScanID,
			ScanMode:           plan.Mode,
			RateProfile:        plan.RateConfig.Profile,
			Stage:              discovery.StageOwn24,
			BlocksCompleted:    0,
			BlocksTotal:        len(plan.Blocks),
			HostsTotalEstimate: plan.EstimatedHosts,
		})
	}
	if p.cancelAt || ctx.Err() != nil {
		return discovery.BasicScanReport{
			ScanMode:           plan.Mode,
			RateProfile:        plan.RateConfig.Profile,
			Stage:              discovery.StageCancelled,
			BlocksCompleted:    1,
			BlocksTotal:        len(plan.Blocks),
			HostsTotalEstimate: plan.EstimatedHosts,
			Cancelled:          true,
			NoSyntheticDevices: true,
			NetworkIdentity: discovery.NetworkIdentityInputs{
				ConnectionType:     "wifi",
				WifiSSIDAccess:     "granted",
				IdentityConfidence: "high",
			},
			Hosts: []discovery.DiscoveredHost{{
				IP:     "172.19.25.1",
				Family: "ipv4",
				Scope:  "on_link",
				Source: "arp_neighbor",
			}},
		}, nil
	}
	return discovery.BasicScanReport{
		ScanMode:           plan.Mode,
		RateProfile:        plan.RateConfig.Profile,
		Stage:              discovery.StageCompleted,
		BlocksCompleted:    len(plan.Blocks),
		BlocksTotal:        len(plan.Blocks),
		HostsTotalEstimate: plan.EstimatedHosts,
		HostsProcessed:     plan.EstimatedHosts,
		NoSyntheticDevices: true,
		NetworkIdentity: discovery.NetworkIdentityInputs{
			ConnectionType:     "wifi",
			WifiSSIDAccess:     "granted",
			IdentityConfidence: "high",
		},
		Hosts: []discovery.DiscoveredHost{{
			IP:     "172.19.25.1",
			Family: "ipv4",
			Scope:  "on_link",
			Source: "arp_neighbor",
		}},
	}, nil
}

func TestFlexibleScanEndpointsAndProgressAndCancelUnlock(t *testing.T) {
	sc := &planDrivenScanner{
		hostIP: netip.MustParseAddr("172.19.25.10"),
		bits:   22,
		onLink: []netip.Prefix{netip.MustParsePrefix("10.20.0.0/22")},
	}
	_, _, srv := newExtTestServer(t, fakeToolsRunner{}, sc)
	mux := srv.Handler()

	// 1. > /24 without explicit_approval -> 400 explicit_approval_required
	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/scans", strings.NewReader(`{"mode":"quick"}`)))
	if rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), "explicit_approval_required") {
		t.Fatalf("expected 400 explicit_approval_required, got %d %s", rec.Code, rec.Body.String())
	}

	// 2. > /24 WITH explicit_approval=true + own_24 + gentle -> 202 running -> poll /scans/progress until completed
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/scans",
		strings.NewReader(`{"mode":"quick","explicit_approval":true,"scan_mode":"own_24","rate_profile":"gentle"}`)))
	if rec.Code != http.StatusAccepted {
		t.Fatalf("expected 202 for approved own_24 scan on /22, got %d %s", rec.Code, rec.Body.String())
	}
	var job generated.ScanJob
	if err := json.Unmarshal(rec.Body.Bytes(), &job); err != nil {
		t.Fatalf("decode ScanJob: %v", err)
	}
	if job.Progress == nil || job.Progress.RateProfile != generated.Gentle {
		t.Fatalf("unexpected ScanJob: %+v", job)
	}
	waitScanDone(t, mux)

	// 3. full + fast_lan without high_risk_confirmed -> 400 high_risk_confirmation_required
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/scans",
		strings.NewReader(`{"mode":"full","explicit_approval":true,"scan_mode":"full","rate_profile":"fast_lan"}`)))
	if rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), "high_risk_confirmation_required") {
		t.Fatalf("expected 400 high_risk_confirmation_required, got %d %s", rec.Code, rec.Body.String())
	}

	// 4. external custom_cidr without explicit_external_target -> 400 external_target_approval_required
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/scans",
		strings.NewReader(`{"mode":"full","explicit_approval":true,"scan_mode":"custom_cidr","target_cidr":"198.51.100.0/24"}`)))
	if rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), "external_target_approval_required") {
		t.Fatalf("expected 400 external_target_approval_required, got %d %s", rec.Code, rec.Body.String())
	}

	// 5. Invalid custom_cidr (IPv6 /64, loopback, < /16) -> 400 invalid_target_cidr
	for _, bad := range []string{"fe80::/64", "127.0.0.0/24", "10.0.0.0/8"} {
		rec = httptest.NewRecorder()
		mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/scans",
			strings.NewReader(`{"mode":"full","explicit_approval":true,"scan_mode":"custom_cidr","target_cidr":"`+bad+`"}`)))
		if rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), "invalid_target_cidr") {
			t.Fatalf("CIDR %s expected 400 invalid_target_cidr, got %d %s", bad, rec.Code, rec.Body.String())
		}
	}

	// 6. Mid-scan graceful cancel persists partial hosts, reports cancelled, and releases lock.
	sc.cancelAt = true
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/scans",
		strings.NewReader(`{"mode":"full","explicit_approval":true,"scan_mode":"full","rate_profile":"gentle"}`)))
	if rec.Code != http.StatusAccepted {
		t.Fatalf("expected 202 accepted partial scan, got %d %s", rec.Code, rec.Body.String())
	}
	waitScanDone(t, mux)

	// 7. GET /scans/progress reflects cancelled & active=false, and a subsequent scan succeeds (lock released).
	progRec := httptest.NewRecorder()
	mux.ServeHTTP(progRec, httptest.NewRequest(http.MethodGet, "/scans/progress", nil))
	if progRec.Code != http.StatusOK || !strings.Contains(progRec.Body.String(), `"active":false`) || !strings.Contains(progRec.Body.String(), `"cancelled":true`) {
		t.Fatalf("unexpected /scans/progress: %d %s", progRec.Code, progRec.Body.String())
	}
	sc.cancelAt = false
	rec = httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/scans",
		strings.NewReader(`{"mode":"quick","explicit_approval":true,"scan_mode":"passive_only"}`)))
	if rec.Code != http.StatusAccepted {
		t.Fatalf("expected follow-up scan after cancel to succeed (lock released), got %d %s", rec.Code, rec.Body.String())
	}
	waitScanDone(t, mux)
}

type blockingAsyncScanner struct {
	started chan struct{}
}

func (b *blockingAsyncScanner) Capabilities(_ context.Context) discovery.CapabilitiesReport {
	return discovery.CapabilitiesReport{
		Engine:             "mock",
		PlatformVersion:    "10.0.26300",
		LocalNetworkAccess: "not_required",
		WifiSSIDAccess:     "granted",
		TracerouteMode:     "icmp_ttl",
	}
}

func (b *blockingAsyncScanner) CurrentNetworkIdentity(_ context.Context) discovery.NetworkIdentityInputs {
	return discovery.NetworkIdentityInputs{ConnectionType: "wifi", WifiSSIDAccess: "granted"}
}

func (b *blockingAsyncScanner) Scan(ctx context.Context, opts discovery.ScanOptions) (discovery.BasicScanReport, error) {
	close(b.started)
	<-ctx.Done()
	return discovery.BasicScanReport{
		ScanMode:           opts.ScanMode,
		RateProfile:        opts.RateProfile,
		Stage:              discovery.StageCancelled,
		Cancelled:          true,
		NoSyntheticDevices: true,
		NetworkIdentity:    discovery.NetworkIdentityInputs{ConnectionType: "wifi", WifiSSIDAccess: "granted"},
		Hosts: []discovery.DiscoveredHost{{
			IP:     "192.168.10.1",
			Family: "ipv4",
			Scope:  "on_link",
			Source: "arp_neighbor",
		}},
	}, nil
}

func waitScanDone(t *testing.T, mux *http.ServeMux) {
	t.Helper()
	deadline := time.Now().Add(3 * time.Second)
	for time.Now().Before(deadline) {
		rec := httptest.NewRecorder()
		mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/scans/progress", nil))
		var p generated.ScanProgress
		if err := json.Unmarshal(rec.Body.Bytes(), &p); err == nil && !p.Active {
			return
		}
		time.Sleep(5 * time.Millisecond)
	}
	t.Fatalf("timed out waiting for background scan to finish")
}

func TestAsyncScanReturnsImmediatelyHealthUnblockedAndCancelEndpointWorks(t *testing.T) {
	sc := &blockingAsyncScanner{started: make(chan struct{})}
	_, _, srv := newExtTestServer(t, fakeToolsRunner{}, sc)
	mux := srv.Handler()

	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/scans",
		strings.NewReader(`{"mode":"quick","explicit_approval":true,"scan_mode":"own_24","rate_profile":"gentle"}`)))
	if rec.Code != http.StatusAccepted {
		t.Fatalf("expected immediate 202 Accepted, got %d %s", rec.Code, rec.Body.String())
	}
	var job generated.ScanJob
	if err := json.Unmarshal(rec.Body.Bytes(), &job); err != nil {
		t.Fatalf("decode job: %v", err)
	}
	if job.Status != generated.ScanJobStatusRunning {
		t.Fatalf("expected immediate async status=running, got %q", job.Status)
	}
	<-sc.started

	// GET /health MUST NOT block while scan is running.
	hRec := httptest.NewRecorder()
	mux.ServeHTTP(hRec, httptest.NewRequest(http.MethodGet, "/health", nil))
	if hRec.Code != http.StatusOK {
		t.Fatalf("expected /health 200 during active scan, got %d %s", hRec.Code, hRec.Body.String())
	}

	// GET /scans/progress reports active=true while running.
	pRec := httptest.NewRecorder()
	mux.ServeHTTP(pRec, httptest.NewRequest(http.MethodGet, "/scans/progress", nil))
	if !strings.Contains(pRec.Body.String(), `"active":true`) {
		t.Fatalf("expected /scans/progress active=true, got %s", pRec.Body.String())
	}

	// POST /scans/cancel triggers graceful cancellation and releases lock.
	cRec := httptest.NewRecorder()
	mux.ServeHTTP(cRec, httptest.NewRequest(http.MethodPost, "/scans/cancel", nil))
	if cRec.Code != http.StatusOK {
		t.Fatalf("expected POST /scans/cancel 200, got %d %s", cRec.Code, cRec.Body.String())
	}
	waitScanDone(t, mux)
	pRec2 := httptest.NewRecorder()
	mux.ServeHTTP(pRec2, httptest.NewRequest(http.MethodGet, "/scans/progress", nil))
	if !strings.Contains(pRec2.Body.String(), `"cancelled":true`) {
		t.Fatalf("expected /scans/progress cancelled=true after cancel, got %s", pRec2.Body.String())
	}
}

// midBlockScanner emits live per-host progress callbacks and then blocks until released/cancelled.
type midBlockScanner struct {
	emitted chan struct{}
	release chan struct{}
}

func (m *midBlockScanner) Capabilities(_ context.Context) discovery.CapabilitiesReport {
	return discovery.CapabilitiesReport{Engine: "test-engine", LocalNetworkAccess: "not_required", WifiSSIDAccess: "denied", TracerouteMode: "unavailable"}
}

func (m *midBlockScanner) Scan(ctx context.Context, opts discovery.ScanOptions) (discovery.BasicScanReport, error) {
	for i, found := range []int{0, 1, 2} {
		opts.OnProgress(discovery.ScanProgressSnapshot{
			Active: true, ScanID: opts.ScanID, ScanMode: "own_24", RateProfile: "gentle",
			Stage: discovery.StageOwn24, BlocksCompleted: 0, BlocksTotal: 1,
			HostsProcessed: (i + 1) * 40, HostsTotalEstimate: 253, HostsFound: found,
		})
		if i == 0 {
			time.Sleep(20 * time.Millisecond)
		}
	}
	close(m.emitted)
	select {
	case <-ctx.Done():
		return discovery.BasicScanReport{}, ctx.Err()
	case <-m.release:
		return discovery.BasicScanReport{NoSyntheticDevices: true}, nil
	}
}

func TestScanProgressLiveElapsedAndHostCountersMidBlock(t *testing.T) {
	sc := &midBlockScanner{emitted: make(chan struct{}), release: make(chan struct{})}
	_, _, srv := newExtTestServer(t, fakeToolsRunner{}, sc)
	mux := srv.Handler()

	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/scans",
		strings.NewReader(`{"mode":"quick","explicit_approval":true,"scan_mode":"own_24","rate_profile":"gentle"}`)))
	if rec.Code != http.StatusAccepted {
		t.Fatalf("expected 202, got %d %s", rec.Code, rec.Body.String())
	}
	<-sc.emitted
	time.Sleep(30 * time.Millisecond)

	var p generated.ScanProgress
	pRec := httptest.NewRecorder()
	mux.ServeHTTP(pRec, httptest.NewRequest(http.MethodGet, "/scans/progress", nil))
	if err := json.Unmarshal(pRec.Body.Bytes(), &p); err != nil {
		t.Fatalf("decode progress: %v", err)
	}
	if !p.Active || p.ElapsedMs <= 0 {
		t.Fatalf("expected active scan with live elapsed_ms > 0, got active=%v elapsed=%d", p.Active, p.ElapsedMs)
	}
	if p.HostsProcessed <= 0 || p.HostsProcessed >= p.HostsTotalEstimate {
		t.Fatalf("expected 0 < hosts_processed < total, got %d/%d", p.HostsProcessed, p.HostsTotalEstimate)
	}
	if p.HostsFound != 2 || p.BlocksCompleted != 0 || p.BlocksTotal != 1 {
		t.Fatalf("unexpected mid-block counters: %+v", p)
	}
	first := p.ElapsedMs
	time.Sleep(25 * time.Millisecond)
	pRec2 := httptest.NewRecorder()
	mux.ServeHTTP(pRec2, httptest.NewRequest(http.MethodGet, "/scans/progress", nil))
	var p2 generated.ScanProgress
	_ = json.Unmarshal(pRec2.Body.Bytes(), &p2)
	if p2.ElapsedMs <= first {
		t.Fatalf("elapsed_ms must grow between reads without new callbacks: %d -> %d", first, p2.ElapsedMs)
	}
	close(sc.release)
	waitScanDone(t, mux)
}
