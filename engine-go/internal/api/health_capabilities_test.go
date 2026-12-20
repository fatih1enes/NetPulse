package api

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"testing"
	"time"

	"netpulse/engine/internal/api/generated"
	"netpulse/engine/internal/discovery"
	"netpulse/engine/internal/reconciliation"
	"netpulse/engine/internal/storage"
)

type stubActiveScanner struct {
	live   discovery.NetworkIdentityInputs
	trMode string
}

func (s stubActiveScanner) Scan(_ context.Context, _ discovery.ScanOptions) (discovery.BasicScanReport, error) {
	return discovery.BasicScanReport{NoSyntheticDevices: true}, nil
}

func (s stubActiveScanner) Capabilities(_ context.Context) discovery.CapabilitiesReport {
	return discovery.CapabilitiesReport{
		Engine:             "windows-amd64",
		PlatformVersion:    "10.0.26300",
		LocalNetworkAccess: "not_required",
		WifiSSIDAccess:     "granted",
		TracerouteMode:     s.trMode,
	}
}

func (s stubActiveScanner) CurrentNetworkIdentity(_ context.Context) discovery.NetworkIdentityInputs {
	return s.live
}

func TestHealthCurrentNetworkMatchesLiveOrReturnsNullAndCapabilitiesPreservesICMPTTL(t *testing.T) {
	ctx := context.Background()
	dir := t.TempDir()
	st, err := storage.Open(ctx, filepath.Join(dir, "netpulse.db"), filepath.Join(dir, "backups"))
	if err != nil {
		t.Fatalf("storage.Open: %v", err)
	}
	if _, err := st.Migrate(ctx, nil); err != nil {
		t.Fatalf("storage.Migrate: %v", err)
	}
	t.Cleanup(func() { _ = st.Close() })

	now := time.Date(2026, 12, 20, 10, 0, 0, 0, time.UTC)

	hotspotRes, err := reconciliation.UpsertNetworkProfile(ctx, st, reconciliation.NetworkInput{
		ConnectionType: "wifi",
		WifiSSIDAccess: "granted",
		SSIDHMAC:       "hmac-hotspot",
		InterfaceGUID:  "{wifi-guid}",
		Subnet:         "192.168.10.0/24",
		GatewayIP:      "192.168.10.1",
	}, now)
	if err != nil {
		t.Fatalf("UpsertNetworkProfile hotspot: %v", err)
	}
	// Newer profile stored in DB, but host is actually connected to hotspot.
	if _, err := reconciliation.UpsertNetworkProfile(ctx, st, reconciliation.NetworkInput{
		ConnectionType: "wifi",
		WifiSSIDAccess: "granted",
		SSIDHMAC:       "hmac-home",
		InterfaceGUID:  "{wifi-guid}",
		Subnet:         "192.168.1.0/24",
		GatewayIP:      "192.168.1.1",
	}, now.Add(time.Hour)); err != nil {
		t.Fatalf("UpsertNetworkProfile home: %v", err)
	}

	hotspotSubnet := "192.168.10.0/24"
	hotspotGw := "192.168.10.1"
	hotspotHMAC := "hmac-hotspot"
	wifiGUID := "{wifi-guid}"

	srvMatched := NewServer(ServerConfig{
		EngineVersion: "0.2.0-test",
		Store:         st,
		Scanner: stubActiveScanner{
			trMode: "icmp_ttl",
			live: discovery.NetworkIdentityInputs{
				ConnectionType: "wifi",
				WifiSSIDAccess: "granted",
				SSIDHMAC:       &hotspotHMAC,
				InterfaceGUID:  &wifiGUID,
				Subnet:         &hotspotSubnet,
				GatewayIP:      &hotspotGw,
			},
		},
	})
	muxMatched := srvMatched.Handler()

	// 1. Live network matches hotspot -> returns hotspot ID (not newer home profile).
	req := httptest.NewRequest(http.MethodGet, "/health", nil)
	rec := httptest.NewRecorder()
	muxMatched.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("GET /health status=%d body=%s", rec.Code, rec.Body.String())
	}
	var h1 generated.HealthStatus
	if err := json.Unmarshal(rec.Body.Bytes(), &h1); err != nil {
		t.Fatalf("decode health: %v", err)
	}
	if h1.CurrentNetworkId == nil || *h1.CurrentNetworkId != hotspotRes.NetworkID {
		t.Fatalf("expected current_network_id=%q, got %v", hotspotRes.NetworkID, h1.CurrentNetworkId)
	}

	// 2. GET /capabilities preserves icmp_ttl (never silently downgraded to unavailable).
	capReq := httptest.NewRequest(http.MethodGet, "/capabilities", nil)
	capRec := httptest.NewRecorder()
	muxMatched.ServeHTTP(capRec, capReq)
	if capRec.Code != http.StatusOK {
		t.Fatalf("GET /capabilities status=%d body=%s", capRec.Code, capRec.Body.String())
	}
	var caps generated.Capabilities
	if err := json.Unmarshal(capRec.Body.Bytes(), &caps); err != nil {
		t.Fatalf("decode capabilities: %v", err)
	}
	if caps.Capabilities.TracerouteMode != generated.CapabilityFlagsTracerouteModeIcmpTtl {
		t.Fatalf("expected traceroute_mode=icmp_ttl, got %q", caps.Capabilities.TracerouteMode)
	}

	// 3. Connected to unscanned university Wi-Fi -> current_network_id MUST be null.
	uniSubnet := "10.99.0.0/16"
	uniGw := "10.99.0.1"
	uniHMAC := "hmac-uni"
	srvUnscanned := NewServer(ServerConfig{
		EngineVersion: "0.2.0-test",
		Store:         st,
		Scanner: stubActiveScanner{
			trMode: "icmp_ttl",
			live: discovery.NetworkIdentityInputs{
				ConnectionType: "wifi",
				WifiSSIDAccess: "granted",
				SSIDHMAC:       &uniHMAC,
				InterfaceGUID:  &wifiGUID,
				Subnet:         &uniSubnet,
				GatewayIP:      &uniGw,
			},
		},
	})
	rec2 := httptest.NewRecorder()
	srvUnscanned.Handler().ServeHTTP(rec2, httptest.NewRequest(http.MethodGet, "/health", nil))
	var h2 generated.HealthStatus
	if err := json.Unmarshal(rec2.Body.Bytes(), &h2); err != nil {
		t.Fatalf("decode health 2: %v", err)
	}
	if h2.CurrentNetworkId != nil {
		t.Fatalf("expected current_network_id=null for unscanned network, got %q", *h2.CurrentNetworkId)
	}
}
