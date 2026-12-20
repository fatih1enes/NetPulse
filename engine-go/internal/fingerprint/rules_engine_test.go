package fingerprint_test

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"testing"

	"netpulse/engine/internal/discovery"
	"netpulse/engine/internal/fingerprint"
)

func TestEmbeddedRulesMatchSingleSourceOfTruth(t *testing.T) {
	srcPath := filepath.Join(repoRoot(t), "data", "fingerprint_rules.json")
	diskBytes, err := os.ReadFile(srcPath)
	if err != nil {
		t.Fatalf("read canonical rules: %v", err)
	}
	if !bytes.Equal(bytes.ReplaceAll(fingerprint.EmbeddedRulesJSON(), []byte("\r\n"), []byte("\n")), bytes.ReplaceAll(diskBytes, []byte("\r\n"), []byte("\n"))) {
		t.Fatalf("embedded fingerprint_rules.json drifted from %s", srcPath)
	}
	eng, err := fingerprint.LoadDefaultRuleEngine()
	if err != nil {
		t.Fatalf("LoadDefaultRuleEngine: %v", err)
	}
	if eng.Version() != "v0" {
		t.Fatalf("expected embedded rule_version v0, got %q", eng.Version())
	}
}

func repoRoot(t *testing.T) string {
	t.Helper()
	return filepath.Join("..", "..", "..")
}

func TestFingerprintRulesParityWithGoldenFixtures(t *testing.T) {
	root := repoRoot(t)
	eng, err := fingerprint.LoadRuleEngine(filepath.Join(root, "data", "fingerprint_rules.json"))
	if err != nil {
		t.Fatalf("LoadRuleEngine: %v", err)
	}
	if eng.Version() != "v0" {
		t.Fatalf("expected rule_version v0, got %q", eng.Version())
	}

	ouiDB, err := fingerprint.OpenOUIDatabase(filepath.Join(root, "fixtures", "golden_networks", "ieee_test_subset.db"))
	if err != nil {
		t.Fatalf("OpenOUIDatabase: %v", err)
	}
	defer func() { _ = ouiDB.Close() }()

	// 1. camera_vs_fp_negatives golden parity
	inBytes, err := os.ReadFile(filepath.Join(root, "fixtures", "golden_networks", "inputs", "camera_vs_fp_negatives.json"))
	if err != nil {
		t.Fatalf("read input fixture: %v", err)
	}
	var camInput struct {
		PlatformScope string `json:"platform_scope"`
		Observations  []struct {
			Label            string `json:"label"`
			IP               string `json:"ip"`
			MAC              string `json:"mac"`
			TrustState       string `json:"trust_state"`
			OpenPorts        []int  `json:"open_ports"`
			ONVIFProbeMatch  bool   `json:"onvif_probe_match"`
			RTSPStatus       *int   `json:"rtsp_status"`
			HTTPServerBanner string `json:"http_server_banner"`
			MDNSServiceHint  string `json:"mdns_service_hint"`
		} `json:"observations"`
	}
	if err := json.Unmarshal(inBytes, &camInput); err != nil {
		t.Fatalf("unmarshal input: %v", err)
	}
	if camInput.PlatformScope != "pc" && camInput.PlatformScope != "both" {
		t.Fatalf("unexpected platform_scope: %q", camInput.PlatformScope)
	}

	expBytes, err := os.ReadFile(filepath.Join(root, "fixtures", "golden_networks", "expected_camera_vs_fp_negatives.json"))
	if err != nil {
		t.Fatalf("read expected fixture: %v", err)
	}
	var expected struct {
		CameraAuditFindings []struct {
			IP                   string   `json:"ip"`
			RiskLevel            string   `json:"risk_level"`
			CalibratedConfidence *float64 `json:"calibrated_confidence"`
		} `json:"camera_audit_findings"`
	}
	if err := json.Unmarshal(expBytes, &expected); err != nil {
		t.Fatalf("unmarshal expected: %v", err)
	}
	expByIP := map[string]string{}
	for _, f := range expected.CameraAuditFindings {
		if f.CalibratedConfidence != nil {
			t.Fatalf("expected nil calibrated_confidence in golden fixture")
		}
		expByIP[f.IP] = f.RiskLevel
	}

	for _, obs := range camInput.Observations {
		vendor, _ := ouiDB.Lookup(obs.MAC)
		var mdnsSvcs []string
		if obs.MDNSServiceHint != "" {
			mdnsSvcs = append(mdnsSvcs, obs.MDNSServiceHint)
		}
		res := eng.Evaluate(fingerprint.EvaluationInput{
			Vendor:          vendor,
			TrustState:      obs.TrustState,
			OpenPorts:       obs.OpenPorts,
			ONVIFProbeMatch: obs.ONVIFProbeMatch,
			RTSPStatus:      obs.RTSPStatus,
			Headers:         fingerprint.HeaderSet{HTTPServer: obs.HTTPServerBanner},
			MDNSServices:    mdnsSvcs,
		})
		if res.CalibratedConfidence != nil {
			t.Fatalf("%s: calibrated_confidence MUST remain nil", obs.Label)
		}
		if wantRisk, ok := expByIP[obs.IP]; ok {
			if res.RiskLevel != wantRisk {
				t.Fatalf("%s (%s): risk=%q want=%q evidence=%+v", obs.Label, obs.IP, res.RiskLevel, wantRisk, res.Evidence)
			}
			if obs.Label == "positive_nvr_camera" && !res.EmitsCameraEvent {
				t.Fatalf("positive_nvr_camera must emit camera_device_detected when trust_state=unknown")
			}
			if obs.Label != "positive_nvr_camera" && res.EmitsCameraEvent {
				t.Fatalf("%s must NOT emit camera_device_detected", obs.Label)
			}
		} else if obs.Label == "negative_rtsp_media_server_tv_box" {
			// Documented scientific observation: literal v0 rtsp_200_or_401 triggers high on media servers.
			if res.RiskLevel != "high" || res.FalsePositiveWatchNote == "" {
				t.Fatalf("expected v0 rtsp_200_or_401 watch note on media server, got %+v", res)
			}
			t.Logf("OBSERVED v0 rtsp_200_or_401 false-positive watch: %s -> risk=%s note=%s", obs.Label, res.RiskLevel, res.FalsePositiveWatchNote)
		}
	}

	// 2. Verify HTTP body keywords are NEVER treated as camera_banner (only headers!)
	bodyOnlyRes := eng.Evaluate(fingerprint.EvaluationInput{
		Vendor:     "Espressif",
		TrustState: "unknown",
		OpenPorts:  []int{80},
		Headers:    fingerprint.HeaderSet{HTTPServer: "lighttpd"}, // Excluded generic banner
	})
	if bodyOnlyRes.RiskLevel != "low" || bodyOnlyRes.EmitsCameraEvent {
		t.Fatalf("expected generic IoT + excluded banner to stay low, got %+v", bodyOnlyRes)
	}

	// 3. ssdp_udn_mac_extraction golden parity
	udnInBytes, err := os.ReadFile(filepath.Join(root, "fixtures", "golden_networks", "inputs", "ssdp_udn_mac_extraction.json"))
	if err != nil {
		t.Fatalf("read ssdp input: %v", err)
	}
	var udnIn struct {
		UDNSamples []struct {
			ID  string `json:"id"`
			UDN string `json:"udn"`
		} `json:"udn_samples"`
	}
	if err := json.Unmarshal(udnInBytes, &udnIn); err != nil {
		t.Fatalf("unmarshal ssdp input: %v", err)
	}
	udnExpBytes, err := os.ReadFile(filepath.Join(root, "fixtures", "golden_networks", "expected_ssdp_udn_mac_extraction.json"))
	if err != nil {
		t.Fatalf("read ssdp expected: %v", err)
	}
	var udnExp struct {
		Results []struct {
			ID           string  `json:"id"`
			ExtractedMAC *string `json:"extracted_mac"`
			Accepted     bool    `json:"accepted"`
			Reason       string  `json:"reason"`
		} `json:"results"`
	}
	if err := json.Unmarshal(udnExpBytes, &udnExp); err != nil {
		t.Fatalf("unmarshal ssdp expected: %v", err)
	}
	expUDN := map[string]struct {
		mac      *string
		accepted bool
		reason   string
	}{}
	for _, r := range udnExp.Results {
		expUDN[r.ID] = struct {
			mac      *string
			accepted bool
			reason   string
		}{r.ExtractedMAC, r.Accepted, r.Reason}
	}
	for _, s := range udnIn.UDNSamples {
		mac, acc, reason := discovery.ExtractSSDPUDNMAC(s.UDN)
		want := expUDN[s.ID]
		if acc != want.accepted || reason != want.reason {
			t.Fatalf("ssdp %s: got (%q, %v, %q) want (%v, %q)", s.ID, mac, acc, reason, want.accepted, want.reason)
		}
		if want.mac == nil && mac != "" {
			t.Fatalf("ssdp %s: expected empty MAC, got %q", s.ID, mac)
		}
		if want.mac != nil && mac != *want.mac {
			t.Fatalf("ssdp %s: expected MAC %q, got %q", s.ID, *want.mac, mac)
		}
	}
}
