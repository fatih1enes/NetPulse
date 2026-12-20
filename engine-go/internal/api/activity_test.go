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

	"netpulse/engine/internal/api"
	"netpulse/engine/internal/api/generated"
	"netpulse/engine/internal/tools/camera_audit"
)

type progressiveToolsRunner struct {
	emitted chan struct{}
	release chan struct{}
}

func (p *progressiveToolsRunner) RunPing(ctx context.Context, req generated.PingToolRequest) (generated.PingToolReport, error) {
	api.ReportActivity(ctx, "probing", 1, 4, 1, "1/4: 4.0 ms")
	time.Sleep(15 * time.Millisecond)
	api.ReportActivity(ctx, "probing", 2, 4, 2, "2/4: 3.0 ms")
	select {
	case <-p.emitted:
	default:
		close(p.emitted)
	}
	select {
	case <-ctx.Done():
		return generated.PingToolReport{}, ctx.Err()
	case <-p.release:
		return generated.PingToolReport{Target: req.Target, Sent: 4, Received: 4, Notice: "ok"}, nil
	}
}

func (p *progressiveToolsRunner) RunTraceroute(ctx context.Context, req generated.TracerouteToolRequest) (generated.TracerouteToolReport, error) {
	return generated.TracerouteToolReport{Target: req.Target, TracerouteMode: generated.TracerouteToolReportTracerouteModeIcmpTtl}, nil
}

func (p *progressiveToolsRunner) RunDNS(ctx context.Context, req generated.DnsToolRequest) (generated.DnsToolReport, error) {
	return generated.DnsToolReport{Domain: req.Domain, Consistent: true, Results: []generated.DnsResolverResult{}}, nil
}

func (p *progressiveToolsRunner) RunPortScan(ctx context.Context, req generated.PortScanToolRequest, _ []netip.Prefix) (generated.PortScanToolReport, error) {
	api.ReportActivity(ctx, "scanning", 1, len(req.Ports), 1, "Port 80 açık")
	time.Sleep(15 * time.Millisecond)
	api.ReportActivity(ctx, "scanning", 2, len(req.Ports), 1, "Port 443 kapalı")
	close(p.emitted)
	select {
	case <-ctx.Done():
		return generated.PortScanToolReport{}, ctx.Err()
	case <-p.release:
		return generated.PortScanToolReport{Target: req.Target, Results: []generated.PortScanPortResult{}, Notice: "ok"}, nil
	}
}

func (p *progressiveToolsRunner) RunWoL(_ context.Context, req generated.WolToolRequest) (generated.WolToolReport, error) {
	return generated.WolToolReport{TargetMac: req.TargetMac, DirectedBroadcast: "192.168.1.255", Port: 9, BytesSent: 102}, nil
}

func (p *progressiveToolsRunner) RunCameraAudit(ctx context.Context, _ []camera_audit.Target, _ camera_audit.Options) (camera_audit.AuditReport, error) {
	api.ReportActivity(ctx, "mdns", 1, 5, 0, "Katman: mdns")
	time.Sleep(15 * time.Millisecond)
	api.ReportActivity(ctx, "ssdp", 2, 5, 1, "Katman: ssdp")
	close(p.emitted)
	select {
	case <-ctx.Done():
		return camera_audit.AuditReport{}, ctx.Err()
	case <-p.release:
		return camera_audit.AuditReport{RuleVersion: "v0", Findings: []camera_audit.Finding{}}, nil
	}
}

func TestActivityProgressAndCancelMidRun(t *testing.T) {
	cases := []struct {
		name     string
		path     string
		body     string
		wantKind generated.ActivityKind
	}{
		{
			name:     "ping",
			path:     "/tools/ping",
			body:     `{"target":"192.168.1.1","count":4}`,
			wantKind: generated.Ping,
		},
		{
			name:     "portscan",
			path:     "/tools/portscan",
			body:     `{"target":"192.168.1.1","ports":[80,443,554]}`,
			wantKind: generated.Portscan,
		},
		{
			name:     "camera_audit",
			path:     "/camera-audit/run",
			body:     `{"layers":["http_rtsp_banner"]}`,
			wantKind: generated.CameraAudit,
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			runner := &progressiveToolsRunner{
				emitted: make(chan struct{}),
				release: make(chan struct{}),
			}
			_, _, srv := newExtTestServer(t, runner, &fakeScanner{
				onLinkPrefixes: []netip.Prefix{netip.MustParsePrefix("192.168.1.0/24")},
			})
			mux := srv.Handler()

			// Idle before launch
			idleRec := httptest.NewRecorder()
			mux.ServeHTTP(idleRec, httptest.NewRequest(http.MethodGet, "/tools/progress", nil))
			var idle generated.ActivityProgress
			if err := json.Unmarshal(idleRec.Body.Bytes(), &idle); err != nil {
				t.Fatalf("decode idle: %v", err)
			}
			if idle.Active || idle.Kind != generated.None {
				t.Fatalf("expected idle none, got %+v", idle)
			}

			done := make(chan int, 1)
			go func() {
				rec := httptest.NewRecorder()
				mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, tc.path, strings.NewReader(tc.body)))
				done <- rec.Code
			}()

			<-runner.emitted
			time.Sleep(25 * time.Millisecond)

			progRec := httptest.NewRecorder()
			mux.ServeHTTP(progRec, httptest.NewRequest(http.MethodGet, "/tools/progress", nil))
			var p generated.ActivityProgress
			if err := json.Unmarshal(progRec.Body.Bytes(), &p); err != nil {
				t.Fatalf("decode progress: %v", err)
			}
			if !p.Active || p.Kind != tc.wantKind {
				t.Fatalf("expected active kind=%s, got active=%v kind=%s", tc.wantKind, p.Active, p.Kind)
			}
			if p.ElapsedMs <= 0 || p.Completed <= 0 || len(p.LiveItems) < 2 {
				t.Fatalf("expected live progress fields, got %+v", p)
			}

			// Cancel active run
			cRec := httptest.NewRecorder()
			mux.ServeHTTP(cRec, httptest.NewRequest(http.MethodPost, "/tools/cancel", nil))
			if cRec.Code != http.StatusOK {
				t.Fatalf("expected cancel 200, got %d %s", cRec.Code, cRec.Body.String())
			}

			select {
			case <-done:
			case <-time.After(3 * time.Second):
				t.Fatalf("timed out waiting for cancelled %s request", tc.name)
			}

			afterRec := httptest.NewRecorder()
			mux.ServeHTTP(afterRec, httptest.NewRequest(http.MethodGet, "/tools/progress", nil))
			var after generated.ActivityProgress
			_ = json.Unmarshal(afterRec.Body.Bytes(), &after)
			if after.Active || !after.Cancelled {
				t.Fatalf("expected inactive+cancelled after cancel, got %+v", after)
			}

			// Safe no-op cancel when idle
			noopRec := httptest.NewRecorder()
			mux.ServeHTTP(noopRec, httptest.NewRequest(http.MethodPost, "/tools/cancel", nil))
			if noopRec.Code != http.StatusOK {
				t.Fatalf("expected noop cancel 200, got %d", noopRec.Code)
			}
		})
	}
}
