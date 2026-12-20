package api_test

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"netpulse/engine/internal/api"
	"netpulse/engine/internal/api/generated"
)

func examplesDir(t *testing.T, sub string) string {
	t.Helper()
	return filepath.Join("..", "..", "..", "contracts", "examples", sub)
}

func readFixture(t *testing.T, sub, name string) []byte {
	t.Helper()
	raw, err := os.ReadFile(filepath.Join(examplesDir(t, sub), name))
	if err != nil {
		t.Fatalf("read fixture %s/%s: %v", sub, name, err)
	}
	return raw
}

func TestValidFixturesRoundTrip(t *testing.T) {
	t.Run("Device", func(t *testing.T) {
		var d generated.Device
		if err := json.Unmarshal(readFixture(t, "valid", "device_camera.json"), &d); err != nil {
			t.Fatalf("unmarshal Device: %v", err)
		}
		if d.Classification.CalibratedConfidence != nil {
			t.Fatalf("expected nil calibrated_confidence, got %v", *d.Classification.CalibratedConfidence)
		}
		if !d.Status.Valid() || !d.TrustState.Valid() {
			t.Fatalf("invalid enum values on Device")
		}
	})

	t.Run("DeviceSnapshot", func(t *testing.T) {
		var s generated.DeviceSnapshot
		if err := json.Unmarshal(readFixture(t, "valid", "device_snapshot_basic.json"), &s); err != nil {
			t.Fatalf("unmarshal DeviceSnapshot: %v", err)
		}
		if s.SnapshotSeq != 41 || len(s.Devices) != 1 {
			t.Fatalf("unexpected snapshot values: seq=%d len=%d", s.SnapshotSeq, len(s.Devices))
		}
	})

	t.Run("CameraAuditFinding", func(t *testing.T) {
		var f generated.CameraAuditFinding
		if err := json.Unmarshal(readFixture(t, "valid", "camera_audit_finding_lan.json"), &f); err != nil {
			t.Fatalf("unmarshal CameraAuditFinding: %v", err)
		}
		if f.SourceLayer != generated.CameraAuditFindingSourceLayerLan {
			t.Fatalf("expected source_layer=lan, got %q", f.SourceLayer)
		}
		if f.CalibratedConfidence != nil || f.Mac != nil {
			t.Fatalf("expected nullable calibrated_confidence and mac to remain nil")
		}
	})

	t.Run("NetworkProfile", func(t *testing.T) {
		var n generated.NetworkProfile
		if err := json.Unmarshal(readFixture(t, "valid", "network_profile_wifi_denied.json"), &n); err != nil {
			t.Fatalf("unmarshal NetworkProfile: %v", err)
		}
		if n.SsidHmac != nil || n.GatewayIpv6 != nil || n.IdentityConfidence != generated.NetworkProfileIdentityConfidenceLow {
			t.Fatalf("unexpected NetworkProfile values: %+v", n)
		}
	})

	t.Run("Capabilities", func(t *testing.T) {
		var c generated.Capabilities
		if err := json.Unmarshal(readFixture(t, "valid", "capabilities_windows_denied.json"), &c); err != nil {
			t.Fatalf("unmarshal Capabilities: %v", err)
		}
		if c.WifiSsidAccess != generated.Denied || c.LocalNetworkAccess != generated.NotRequired {
			t.Fatalf("unexpected access flags: wifi=%q local=%q", c.WifiSsidAccess, c.LocalNetworkAccess)
		}
	})

	t.Run("EventEnvelopesAndSSE", func(t *testing.T) {
		names := []string{
			"event_envelope_device_joined.json",
			"event_envelope_camera_detected.json",
			"event_envelope_resync_required.json",
		}
		for _, name := range names {
			env, err := api.DecodeEventEnvelope(readFixture(t, "valid", name))
			if err != nil {
				t.Fatalf("DecodeEventEnvelope(%s): %v", name, err)
			}
			frame, err := api.FormatSSEFrame(env)
			if err != nil {
				t.Fatalf("FormatSSEFrame(%s): %v", name, err)
			}
			s := string(frame)
			if !strings.Contains(s, "id: ") || !strings.Contains(s, "event: "+string(env.EventType)) || !strings.HasSuffix(s, "\n\n") {
				t.Fatalf("malformed SSE frame for %s: %q", name, s)
			}
			dataIdx := strings.Index(s, "data: ")
			dataJSON := strings.TrimSpace(s[dataIdx+len("data: "):])
			roundTripped, err := api.DecodeEventEnvelope([]byte(dataJSON))
			if err != nil {
				t.Fatalf("SSE round-trip decode failed for %s: %v", name, err)
			}
			if roundTripped.Seq != env.Seq || roundTripped.EventType != env.EventType {
				t.Fatalf("round-trip mismatch for %s", name)
			}
		}
	})

	t.Run("ErrorResponseCursorGap", func(t *testing.T) {
		var er generated.ErrorResponse
		if err := json.Unmarshal(readFixture(t, "valid", "error_response_cursor_gap.json"), &er); err != nil {
			t.Fatalf("unmarshal ErrorResponse: %v", err)
		}
		if er.Code != generated.CursorGap {
			t.Fatalf("expected cursor_gap, got %q", er.Code)
		}
	})
}

func TestInvalidEventFixtureRejected(t *testing.T) {
	_, err := api.DecodeEventEnvelope(readFixture(t, "invalid", "event_envelope_invalid_type_and_seq.json"))
	if err == nil {
		t.Fatal("expected invalid event_envelope fixture to be rejected")
	}
}

func TestSnapshotFilterAndCursorGap410(t *testing.T) {
	ev42, err := api.DecodeEventEnvelope(readFixture(t, "valid", "event_envelope_device_joined.json"))
	if err != nil {
		t.Fatalf("decode ev42: %v", err)
	}
	ev43, err := api.DecodeEventEnvelope(readFixture(t, "valid", "event_envelope_camera_detected.json"))
	if err != nil {
		t.Fatalf("decode ev43: %v", err)
	}
	ev50, err := api.DecodeEventEnvelope(readFixture(t, "valid", "event_envelope_resync_required.json"))
	if err != nil {
		t.Fatalf("decode ev50: %v", err)
	}

	filtered := api.FilterEventsAfterSnapshot([]generated.EventEnvelope{ev42, ev43, ev50}, 42)
	if len(filtered) != 2 || filtered[0].Seq != 43 || filtered[1].Seq != 50 {
		t.Fatalf("unexpected snapshot filter result: %+v", filtered)
	}

	// HTTP 410 Gone when oldest_seq (40) > cursor (10) + 1
	reqGap := httptest.NewRequest(http.MethodGet, "/events?after_seq=10", nil)
	recGap := httptest.NewRecorder()
	api.WriteEventsHistoryResponse(recGap, reqGap, 40, 50, []generated.EventEnvelope{ev42, ev43, ev50})
	if recGap.Code != http.StatusGone {
		t.Fatalf("expected 410 Gone, got %d", recGap.Code)
	}
	var errResp generated.ErrorResponse
	if err := json.Unmarshal(recGap.Body.Bytes(), &errResp); err != nil {
		t.Fatalf("decode 410 body: %v", err)
	}
	if errResp.Code != generated.CursorGap {
		t.Fatalf("expected cursor_gap code, got %q", errResp.Code)
	}

	// HTTP 200 OK via Last-Event-ID header when cursor (42) is within retained range [40..50]
	reqOK := httptest.NewRequest(http.MethodGet, "/events", nil)
	reqOK.Header.Set("Last-Event-ID", "42")
	recOK := httptest.NewRecorder()
	api.WriteEventsHistoryResponse(recOK, reqOK, 40, 50, []generated.EventEnvelope{ev42, ev43, ev50})
	if recOK.Code != http.StatusOK {
		t.Fatalf("expected 200 OK, got %d", recOK.Code)
	}
	var page generated.EventsPage
	if err := json.Unmarshal(recOK.Body.Bytes(), &page); err != nil {
		t.Fatalf("decode 200 EventsPage: %v", err)
	}
	if len(page.Events) != 2 || page.Events[0].Seq != 43 {
		t.Fatalf("unexpected EventsPage: %+v", page)
	}

	// Live resync_required helper
	resync, err := api.NewResyncRequiredEvent("net_high_example_01", 51, 10, 40, 50, time.Unix(1797728400, 0))
	if err != nil {
		t.Fatalf("NewResyncRequiredEvent: %v", err)
	}
	recSSE := httptest.NewRecorder()
	if err := api.WriteSSEEvent(recSSE, resync); err != nil {
		t.Fatalf("WriteSSEEvent: %v", err)
	}
	if !bytes.Contains(recSSE.Body.Bytes(), []byte("event: resync_required\n")) {
		t.Fatalf("missing resync_required event header in SSE body: %s", recSSE.Body.String())
	}
}
