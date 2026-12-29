package api_test

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"strings"
	"testing"
	"time"

	"netpulse/engine/internal/api/generated"
	"netpulse/engine/internal/discovery"
	"netpulse/engine/internal/tools/camera_audit"
)

// scanRig drives consecutive scans through the real HTTP -> persist -> snapshot path.
type scanRig struct {
	t      *testing.T
	mux    http.Handler
	report discovery.BasicScanReport
}

func newScanRig(t *testing.T) *scanRig {
	t.Helper()
	g := &scanRig{t: t}
	_, _, srv := newTestAPIServer(t, &fakeScanner{
		scanFn: func(_ context.Context, _ discovery.ScanOptions) (discovery.BasicScanReport, error) {
			return g.report, nil
		},
	})
	g.mux = srv.Handler()
	return g
}

func accHost(ip, mac string) discovery.DiscoveredHost {
	h := discovery.DiscoveredHost{
		IP: ip, Family: "ipv4", Scope: "on_link", MAC: strPtr(mac), MACSource: strPtr("arp"),
		IsGateway: ip == "192.168.10.1",
	}
	if addr := netip.MustParseAddr(ip); addr.Is6() {
		h.Family, h.Scope, h.MACSource = "ipv6", discovery.ClassifyAddressScope(addr), strPtr("ndp")
	}
	return h
}

// accHosts returns hosts .1 (gateway) to .n, each with its own global MAC.
func accHosts(n int) []discovery.DiscoveredHost {
	out := make([]discovery.DiscoveredHost, 0, n)
	for i := 1; i <= n; i++ {
		out = append(out, accHost(fmt.Sprintf("192.168.10.%d", i), accMAC(i)))
	}
	return out
}

func accMAC(i int) string { return fmt.Sprintf("00:11:22:33:44:%02X", i) }

// scan runs one scan that probes every address of probed and finds hosts.
func (g *scanRig) scan(probed string, hosts ...discovery.DiscoveredHost) {
	g.t.Helper()
	g.runScan(probed, false, hosts...)
}

func (g *scanRig) runScan(probed string, cancelled bool, hosts ...discovery.DiscoveredHost) {
	g.t.Helper()
	g.report = discovery.BasicScanReport{
		Platform: "windows", NoSyntheticDevices: true, Cancelled: cancelled,
		NetworkIdentity: discovery.NetworkIdentityInputs{
			ConnectionType: "ethernet", WifiSSIDAccess: "not_required", InterfaceGUID: strPtr("{g}"),
			Subnet: strPtr("192.168.10.0/24"), GatewayIP: strPtr("192.168.10.1"), IdentityConfidence: "high",
		},
		Hosts: hosts,
	}
	if probed != "" {
		p := netip.MustParsePrefix(probed)
		for ip := p.Addr(); p.Contains(ip); ip = ip.Next() {
			g.report.ProbedTargets = append(g.report.ProbedTargets, ip)
		}
	}
	rec := httptest.NewRecorder()
	g.mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/scans",
		strings.NewReader(`{"mode":"quick","scan_mode":"own_24","rate_profile":"gentle"}`)))
	if rec.Code != http.StatusAccepted {
		g.t.Fatalf("POST /scans: %d %s", rec.Code, rec.Body.String())
	}
	waitAccuracyScan(g.t, g.mux)
}

func waitAccuracyScan(t *testing.T, mux http.Handler) {
	t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for time.Now().Before(deadline) {
		rec := httptest.NewRecorder()
		mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/scans/progress", nil))
		var p generated.ScanProgress
		if json.Unmarshal(rec.Body.Bytes(), &p) == nil && !p.Active {
			if p.Stage == generated.ScanProgressStageFailed {
				t.Fatalf("scan failed: %s", rec.Body.String())
			}
			return
		}
		time.Sleep(2 * time.Millisecond)
	}
	t.Fatal("scan did not finish")
}

func (g *scanRig) device(mac string) generated.Device {
	g.t.Helper()
	rec := httptest.NewRecorder()
	g.mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/devices", nil))
	var snap generated.DeviceSnapshot
	if err := json.Unmarshal(rec.Body.Bytes(), &snap); err != nil {
		g.t.Fatalf("GET /devices: %v", err)
	}
	for _, d := range snap.Devices {
		for _, a := range d.Addresses {
			if a.Mac != nil && *a.Mac == mac {
				return d
			}
		}
	}
	g.t.Fatalf("device %s not found", mac)
	return generated.Device{}
}

func (g *scanRig) wantStatus(mac string, want generated.DeviceStatus) {
	g.t.Helper()
	if got := g.device(mac).Status; got != want {
		g.t.Fatalf("%s: status %q, want %q", mac, got, want)
	}
}

func (g *scanRig) events(typ generated.EventType) []generated.EventEnvelope {
	g.t.Helper()
	rec := httptest.NewRecorder()
	g.mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/events?after_seq=0", nil))
	var page generated.EventsPage
	if err := json.Unmarshal(rec.Body.Bytes(), &page); err != nil || rec.Code != http.StatusOK {
		g.t.Fatalf("GET /events: %d %v", rec.Code, err)
	}
	var out []generated.EventEnvelope
	for _, e := range page.Events {
		if e.EventType == typ {
			out = append(out, e)
		}
	}
	return out
}

func (g *scanRig) wantEvents(typ generated.EventType, want int) {
	g.t.Helper()
	if got := g.events(typ); len(got) != want {
		g.t.Fatalf("%s: got %d events, want %d: %+v", typ, len(got), want, got)
	}
}

const accFull = "192.168.10.0/24"

func TestSmallNetworkDeviceGoesOfflineAndReturns(t *testing.T) {
	g := newScanRig(t)
	all := accHosts(3)
	g.scan(accFull, all...)

	// 1 of 3 is a 33% drop: suppressed in the drop round, then regular hysteresis applies.
	g.scan(accFull, all[:2]...)
	g.wantStatus(accMAC(3), generated.DeviceStatusOnline)
	g.wantEvents(generated.MonitorSuspended, 1)
	g.scan(accFull, all[:2]...)
	g.wantStatus(accMAC(3), generated.DeviceStatusStale)
	g.wantEvents(generated.DeviceLeft, 0)
	g.scan(accFull, all[:2]...)
	g.wantStatus(accMAC(3), generated.DeviceStatusOffline)
	g.wantEvents(generated.DeviceLeft, 1)

	// Coming back is reported exactly once.
	g.scan(accFull, all...)
	g.scan(accFull, all...)
	g.wantStatus(accMAC(3), generated.DeviceStatusOnline)
	g.wantEvents(generated.DeviceJoined, 1)
}

func TestScanJudgesOnlyDevicesItChecked(t *testing.T) {
	g := newScanRig(t)
	all := accHosts(10)
	g.scan(accFull, all...)

	// /29 covers .1-.7: .7 is checked and missing, .8-.10 are never checked.
	for i := 0; i < 4; i++ {
		g.scan("192.168.10.0/29", all[:6]...)
	}
	g.wantStatus(accMAC(7), generated.DeviceStatusOffline)
	for i := 8; i <= 10; i++ {
		g.wantStatus(accMAC(i), generated.DeviceStatusOnline)
	}

	// Passive scans probe nothing and cancelled scans are incomplete.
	for i := 0; i < 4; i++ {
		g.scan("", all[:6]...)
		g.runScan(accFull, true, all[:6]...)
	}
	for i := 8; i <= 10; i++ {
		g.wantStatus(accMAC(i), generated.DeviceStatusOnline)
	}
	g.wantEvents(generated.DeviceLeft, 1)
}

func TestLostConnectionDoesNotMarkEveryoneOffline(t *testing.T) {
	g := newScanRig(t)
	all := accHosts(5)
	g.scan(accFull, all...)
	for i := 0; i < 5; i++ {
		g.scan(accFull)
	}
	for i := 1; i <= 5; i++ {
		g.wantStatus(accMAC(i), generated.DeviceStatusOnline)
	}
	g.wantEvents(generated.DeviceLeft, 0)
}

func TestReassignedLeaseIsNotAMACConflict(t *testing.T) {
	g := newScanRig(t)
	gw := accHosts(1)[0]
	a, b := accMAC(0xAA), accMAC(0xBB)
	g.scan(accFull, gw, accHost("192.168.10.50", a), accHost("192.168.10.51", b))
	for i := 0; i < 3; i++ {
		g.scan(accFull, gw, accHost("192.168.10.60", a), accHost("192.168.10.50", b))
	}
	// Still no conflict once the previous owner is gone from the network.
	g.scan(accFull, gw, accHost("192.168.10.50", b))
	g.wantEvents(generated.MacConflict, 0)
	g.wantEvents(generated.IpChanged, 2)
}

func TestTakenOverIPIsStillACriticalConflict(t *testing.T) {
	g := newScanRig(t)
	gw := accHosts(1)[0]
	g.scan(accFull, gw, accHost("192.168.10.50", accMAC(0xAA)))
	g.scan(accFull, gw, accHost("192.168.10.50", accMAC(0xBB)))
	got := g.events(generated.MacConflict)
	if len(got) != 1 || got[0].Severity != generated.Critical || got[0].Details["ip"] != "192.168.10.50" ||
		got[0].Details["mac_a"] != accMAC(0xBB) || got[0].Details["mac_b"] != accMAC(0xAA) {
		t.Fatalf("want one critical mac_conflict for .50, got %+v", got)
	}
}

func TestSeveralAddressesAreNotAnIPChange(t *testing.T) {
	g := newScanRig(t)
	gw := accHosts(1)[0]
	mac := accMAC(2)
	v4 := accHost("192.168.10.2", mac)
	ll, global := accHost("fe80::2", mac), accHost("2001:db8::2", mac)
	for i := 0; i < 3; i++ {
		g.scan(accFull, gw, v4, global, ll)
	}
	// The neighbor table may list only some of the known IPv6 addresses.
	g.scan(accFull, gw, v4, ll)
	g.scan(accFull, gw, v4, global)
	g.wantEvents(generated.IpChanged, 0)

	primaries := map[generated.DeviceAddressFamily]int{}
	for _, addr := range g.device(mac).Addresses {
		if addr.IsPrimary {
			primaries[addr.Family]++
		}
	}
	if primaries["ipv4"] != 1 || primaries["ipv6"] != 1 {
		t.Fatalf("want exactly one primary address per family, got %v", primaries)
	}

	g.scan(accFull, gw, accHost("192.168.10.99", mac), ll)
	g.wantEvents(generated.IpChanged, 1)
}

func TestIPv6AddressDoesNotHideIPv4Evidence(t *testing.T) {
	g := &scanRig{t: t}
	var targets []camera_audit.Target
	_, _, srv := newExtTestServer(t, fakeToolsRunner{
		auditFn: func(_ context.Context, got []camera_audit.Target, _ camera_audit.Options) (camera_audit.AuditReport, error) {
			targets = got
			return camera_audit.AuditReport{RuleVersion: "v0", Findings: []camera_audit.Finding{}}, nil
		},
	}, &fakeScanner{
		onLinkPrefixes: []netip.Prefix{netip.MustParsePrefix("192.168.10.0/24")},
		scanFn: func(_ context.Context, _ discovery.ScanOptions) (discovery.BasicScanReport, error) {
			return g.report, nil
		},
	})
	g.mux = srv.Handler()

	mac := accMAC(0x25)
	rtt4, rtt6 := 2.0, 9.0
	v4, v6 := accHost("192.168.10.25", mac), accHost("fe80::25", mac)
	v4.RTTMs, v6.RTTMs = &rtt4, &rtt6
	v4.ONVIFProbeMatch = true
	v4.MDNSServices = []string{"_rtsp._tcp.local."}
	rtsp := discovery.ServiceInfo{Protocol: "mdns", ServiceType: "_rtsp._tcp.local.", Port: 554}
	v4.Services = []discovery.ServiceInfo{rtsp}
	v6.Services = []discovery.ServiceInfo{rtsp, {Protocol: "mdns", ServiceType: "_http._tcp.local.", Port: 80}}
	g.scan(accFull, v4, v6)

	d := g.device(mac)
	if len(d.Services) != 2 {
		t.Fatalf("want the 2 distinct services of both addresses, got %+v", d.Services)
	}
	if d.LatestMeasurement == nil || d.LatestMeasurement.RttMs == nil || *d.LatestMeasurement.RttMs != 2 {
		t.Fatalf("want the IPv4 round-trip time, got %+v", d.LatestMeasurement)
	}

	rec := httptest.NewRecorder()
	g.mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/camera-audit/run",
		strings.NewReader(`{"layers":["mdns","onvif"]}`)))
	if rec.Code != http.StatusOK || len(targets) != 1 {
		t.Fatalf("camera audit: %d %s targets=%+v", rec.Code, rec.Body.String(), targets)
	}
	if !targets[0].ONVIFProbeMatch || len(targets[0].MDNSServices) != 1 {
		t.Fatalf("camera audit lost the IPv4 evidence: %+v", targets[0])
	}

	// Evidence still comes from the latest scan only.
	g.scan(accFull, accHost("192.168.10.1", accMAC(1)), func() discovery.DiscoveredHost {
		h := accHost("192.168.10.25", mac)
		h.RTTMs = &rtt4
		return h
	}())
	if d := g.device(mac); len(d.Services) != 0 {
		t.Fatalf("want no services after a scan without any, got %+v", d.Services)
	}
}

func (g *scanRig) patch(mac, body string) {
	g.t.Helper()
	rec := httptest.NewRecorder()
	g.mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPatch, "/devices/"+g.device(mac).DeviceId.String(), strings.NewReader(body)))
	if rec.Code != http.StatusOK {
		g.t.Fatalf("PATCH %s: %d %s", body, rec.Code, rec.Body.String())
	}
}

func TestProxyARPLabelSilencesConflicts(t *testing.T) {
	gw := accHosts(1)[0]
	extender, client := accMAC(0xEE), accMAC(0xCC)
	own, clientIP := accHost("192.168.10.40", extender), "192.168.10.41"
	for _, labeled := range []bool{false, true} {
		g := newScanRig(t)
		g.scan(accFull, gw, own)
		if labeled {
			g.patch(extender, `{"proxy_arp_label":true}`)
		}
		// The client's address is answered by the client, then the extender, then the client.
		g.scan(accFull, gw, own, accHost(clientIP, client))
		g.scan(accFull, gw, own, accHost(clientIP, extender))
		g.scan(accFull, gw, own, accHost(clientIP, client))
		if got := len(g.events(generated.MacConflict)); (got == 0) != labeled {
			t.Fatalf("labeled=%v: got %d mac_conflict events", labeled, got)
		}
	}
}

func TestEmptyCustomNameClearsIt(t *testing.T) {
	g := newScanRig(t)
	g.scan(accFull, accHosts(2)...)
	g.patch(accMAC(2), `{"custom_name":"Printer"}`)
	g.patch(accMAC(2), `{"trust_state":"known"}`)
	if n := g.device(accMAC(2)).CustomName; n == nil || *n != "Printer" {
		t.Fatalf("want the name kept when it is not part of the update, got %v", n)
	}
	g.patch(accMAC(2), `{"custom_name":""}`)
	if n := g.device(accMAC(2)).CustomName; n != nil {
		t.Fatalf("want the name cleared, got %q", *n)
	}
}

func TestMutedDeviceRaisesNoEvents(t *testing.T) {
	for _, muted := range []bool{false, true} {
		g := newScanRig(t)
		all := accHosts(10)
		g.scan(accFull, all...)
		phone := accMAC(10)
		if muted {
			g.patch(phone, `{"alerts_muted":true}`)
		}
		about := func() int {
			n := 0
			for _, typ := range []generated.EventType{generated.DeviceLeft, generated.DeviceJoined, generated.IpChanged, generated.MacConflict} {
				for _, ev := range g.events(typ) {
					if ev.DeviceId != nil && *ev.DeviceId == g.device(phone).DeviceId {
						n++
					}
				}
			}
			return n
		}
		before := about()
		// Leaves, returns on a new address, then takes the address of another device.
		for range 3 {
			g.scan(accFull, all[:9]...)
		}
		g.wantStatus(phone, generated.DeviceStatusOffline)
		g.scan(accFull, append(all[:9:9], accHost("192.168.10.77", phone))...)
		g.wantStatus(phone, generated.DeviceStatusOnline)
		g.scan(accFull, append(all[:8:8], accHost("192.168.10.9", phone))...)
		if got := about() - before; (got == 0) != muted {
			t.Fatalf("muted=%v: got %d new events about the device", muted, got)
		}
	}
}
