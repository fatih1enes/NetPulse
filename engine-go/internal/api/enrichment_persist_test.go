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
	"netpulse/engine/internal/tools/camera_audit"
)

type enrichedFakeScanner struct {
	report discovery.BasicScanReport
}

func (e *enrichedFakeScanner) Scan(_ context.Context, _ discovery.ScanOptions) (discovery.BasicScanReport, error) {
	return e.report, nil
}

func (e *enrichedFakeScanner) Capabilities(_ context.Context) discovery.CapabilitiesReport {
	return discovery.CapabilitiesReport{
		Engine:             "windows-amd64",
		PlatformVersion:    "10.0.26300",
		LocalNetworkAccess: "not_required",
		WifiSSIDAccess:     "not_required",
		MacDiscovery:       true,
		MDNS:               true,
		SSDP:               true,
		ONVIFDiscovery:     true,
		TracerouteMode:     "icmp_ttl",
	}
}

func (e *enrichedFakeScanner) ActiveOnLinkPrefixes(_ context.Context) []netip.Prefix {
	return []netip.Prefix{netip.MustParsePrefix("192.168.10.0/24")}
}

func TestEnrichmentPersistedAndHydratedIntoDevicesAndCameraAudit(t *testing.T) {
	mac := "AA:BB:CC:11:22:44"
	macSrc := "arp"
	subnet := "192.168.10.0/24"
	gw := "192.168.10.1"
	hostname := "cam-lobby.local"
	mdnsName := "Lobby-Cam"
	ssdpName := "Reolink RLC-510A"
	ssdpText := "Reolink RLC-510A IP Camera"
	udn := "uuid:550e8400-e29b-11d4-a716-001234567890"
	onvifModel := "RLC-510A"
	rtt := 4.2
	svcName := "Lobby RTSP"
	hint := "rtsp"

	sc := &enrichedFakeScanner{
		report: discovery.BasicScanReport{
			Platform: "windows",
			NetworkIdentity: discovery.NetworkIdentityInputs{
				ConnectionType:     "ethernet",
				WifiSSIDAccess:     "not_required",
				Subnet:             &subnet,
				GatewayIP:          &gw,
				IdentityConfidence: "high",
			},
			Hosts: []discovery.DiscoveredHost{
				{
					IP:               "192.168.10.25",
					Family:           "ipv4",
					Scope:            "on_link",
					MAC:              &mac,
					MACSource:        &macSrc,
					Source:           "icmp_echo",
					RTTMs:            &rtt,
					Responded:        true,
					Hostname:         &hostname,
					MDNSName:         &mdnsName,
					MDNSServices:     []string{"_rtsp._tcp.local."},
					SSDPFriendlyName: &ssdpName,
					SSDPDeclaredText: &ssdpText,
					SSDPUDN:          &udn,
					ONVIFModel:       &onvifModel,
					ONVIFProbeMatch:  true,
					ONVIFScopes:      []string{"onvif://www.onvif.org/type/video_encoder"},
					Services: []discovery.ServiceInfo{
						{Protocol: "mdns", ServiceType: "_rtsp._tcp.local.", Port: 554, Name: &svcName},
					},
					OpenPorts: []discovery.OpenPortInfo{
						{Port: 554, Transport: "tcp", ServiceHint: &hint},
					},
				},
			},
			NoSyntheticDevices: true,
			DurationMs:         50,
		},
	}

	var gotTargets []camera_audit.Target
	_, _, srv := newExtTestServer(t, fakeToolsRunner{
		auditFn: func(_ context.Context, targets []camera_audit.Target, _ camera_audit.Options) (camera_audit.AuditReport, error) {
			gotTargets = targets
			return camera_audit.AuditReport{RuleVersion: "v0", Findings: []camera_audit.Finding{}}, nil
		},
	}, sc)
	mux := srv.Handler()

	// 1. Trigger scan and wait for completion.
	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/scans",
		strings.NewReader(`{"mode":"quick","scan_mode":"own_24","rate_profile":"gentle"}`)))
	if rec.Code != http.StatusAccepted {
		t.Fatalf("POST /scans expected 202, got %d %s", rec.Code, rec.Body.String())
	}
	deadline := time.Now().Add(3 * time.Second)
	for time.Now().Before(deadline) {
		pRec := httptest.NewRecorder()
		mux.ServeHTTP(pRec, httptest.NewRequest(http.MethodGet, "/scans/progress", nil))
		var prog generated.ScanProgress
		if json.Unmarshal(pRec.Body.Bytes(), &prog) == nil && !prog.Active {
			break
		}
		time.Sleep(20 * time.Millisecond)
	}

	// 2. Verify GET /devices returns enriched identity, category, services, open_ports, latest_measurement.
	dRec := httptest.NewRecorder()
	mux.ServeHTTP(dRec, httptest.NewRequest(http.MethodGet, "/devices", nil))
	if dRec.Code != http.StatusOK {
		t.Fatalf("GET /devices expected 200, got %d %s", dRec.Code, dRec.Body.String())
	}
	var snap generated.DeviceSnapshot
	if err := json.Unmarshal(dRec.Body.Bytes(), &snap); err != nil {
		t.Fatalf("decode DeviceSnapshot: %v", err)
	}
	if len(snap.Devices) != 1 {
		t.Fatalf("expected 1 device, got %d", len(snap.Devices))
	}
	d := snap.Devices[0]
	if d.Identity.Hostname == nil || *d.Identity.Hostname != hostname {
		t.Fatalf("expected hostname %q, got %v", hostname, d.Identity.Hostname)
	}
	if d.Identity.MdnsName == nil || *d.Identity.MdnsName != mdnsName {
		t.Fatalf("expected mdns_name %q, got %v", mdnsName, d.Identity.MdnsName)
	}
	if d.Identity.SsdpFriendlyName == nil || *d.Identity.SsdpFriendlyName != ssdpName {
		t.Fatalf("expected ssdp_friendly_name %q, got %v", ssdpName, d.Identity.SsdpFriendlyName)
	}
	if d.Identity.OnvifModel == nil || *d.Identity.OnvifModel != onvifModel {
		t.Fatalf("expected onvif_model %q, got %v", onvifModel, d.Identity.OnvifModel)
	}
	if d.Classification.Category != generated.DeviceClassificationCategoryNetworkCamera {
		t.Fatalf("expected category network_camera, got %q", d.Classification.Category)
	}
	if d.Classification.CalibratedConfidence != nil {
		t.Fatalf("calibrated_confidence must remain nil, got %v", *d.Classification.CalibratedConfidence)
	}
	if len(d.Services) != 1 || d.Services[0].Protocol != generated.DiscoveredServiceProtocolMdns || d.Services[0].Port != 554 {
		t.Fatalf("expected hydrated services[], got %+v", d.Services)
	}
	if len(d.OpenPorts) != 1 || d.OpenPorts[0].Port != 554 {
		t.Fatalf("expected hydrated open_ports[], got %+v", d.OpenPorts)
	}
	if d.LatestMeasurement == nil || d.LatestMeasurement.RttMs == nil {
		t.Fatalf("expected hydrated latest_measurement, got %+v", d.LatestMeasurement)
	}

	// 3. Verify POST /camera-audit/run hydrates enrichment metadata from device_observations.
	cRec := httptest.NewRecorder()
	mux.ServeHTTP(cRec, httptest.NewRequest(http.MethodPost, "/camera-audit/run",
		strings.NewReader(`{"layers":["mdns","ssdp","onvif","port_probe","http_rtsp_banner"]}`)))
	if cRec.Code != http.StatusOK {
		t.Fatalf("POST /camera-audit/run expected 200, got %d %s", cRec.Code, cRec.Body.String())
	}
	if len(gotTargets) != 1 {
		t.Fatalf("expected 1 hydrated camera target, got %d", len(gotTargets))
	}
	tgt := gotTargets[0]
	if !tgt.ONVIFProbeMatch || len(tgt.ONVIFScopes) == 0 || len(tgt.MDNSServices) == 0 || tgt.SSDPDeclaredText == "" {
		t.Fatalf("expected hydrated ONVIF/mDNS/SSDP metadata on camera target, got %+v", tgt)
	}
	if len(tgt.ExtraOpenPorts) != 1 || tgt.ExtraOpenPorts[0] != 554 {
		t.Fatalf("expected ExtraOpenPorts [554], got %v", tgt.ExtraOpenPorts)
	}
	if len(tgt.VendorPorts) != 2 || tgt.VendorPorts[0] != 37777 || tgt.VendorPorts[1] != 34567 {
		t.Fatalf("expected VendorPorts [37777 34567], got %v", tgt.VendorPorts)
	}
}
