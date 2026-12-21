package api_test

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"

	"netpulse/engine/internal/api"
	"netpulse/engine/internal/api/generated"
	"netpulse/engine/internal/discovery"
	"netpulse/engine/internal/monitor"
	"netpulse/engine/internal/reconciliation"
	"netpulse/engine/internal/storage"
)

type activeProbingFakeScanner struct {
	fakeScanner
	live discovery.NetworkIdentityInputs
}

func (a *activeProbingFakeScanner) CurrentNetworkIdentity(_ context.Context) discovery.NetworkIdentityInputs {
	return a.live
}

func seedCleanupFixture(t *testing.T, st *storage.Store, networkID string) map[string]string {
	t.Helper()
	ctx := context.Background()
	now := "2026-12-20T12:00:00Z"

	if _, err := st.Writer().ExecContext(ctx,
		`INSERT INTO network_profiles (network_id, connection_type, identity_confidence, subnet, wifi_ssid_access, first_seen_at, last_seen_at)
		 VALUES (?, 'ethernet', 'high', '192.0.2.0/24', 'not_required', ?, ?)`,
		networkID, now, now,
	); err != nil {
		t.Fatalf("seed network: %v", err)
	}

	ids := map[string]string{
		"staleUnknown":  uuid.NewString(),
		"offlineUnk":    uuid.NewString(),
		"knownOffline":  uuid.NewString(),
		"namedOffline":  uuid.NewString(),
		"onlineUnknown": uuid.NewString(),
		"mergeTarget":   uuid.NewString(),
		"mergeChild":    uuid.NewString(),
	}

	insertDevice := func(id, trust, status, customName, mergedInto string) {
		var nameArg any
		if customName != "" {
			nameArg = customName
		}
		var mergeArg any
		if mergedInto != "" {
			mergeArg = mergedInto
		}
		if _, err := st.Writer().ExecContext(ctx,
			`INSERT INTO devices (device_id, network_id, merged_into, trust_state, status, custom_name, first_seen_at, last_seen_at)
			 VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
			id, networkID, mergeArg, trust, status, nameArg, now, now,
		); err != nil {
			t.Fatalf("seed device %s: %v", id, err)
		}
		if _, err := st.Writer().ExecContext(ctx,
			`INSERT INTO device_addresses (device_id, ip, family, scope, is_primary, last_seen_at)
			 VALUES (?, ?, 'ipv4', 'on_link', 1, ?)`,
			id, "192.0.2."+id[len(id)-2:], now,
		); err != nil {
			// Ensure unique IP per device.
			if _, err2 := st.Writer().ExecContext(ctx,
				`INSERT INTO device_addresses (device_id, ip, family, scope, is_primary, last_seen_at)
				 VALUES (?, ?, 'ipv4', 'on_link', 1, ?)`,
				id, "198.51.100.1", now,
			); err2 != nil {
				t.Fatalf("seed address %s: %v / %v", id, err, err2)
			}
		}
		if _, err := st.Writer().ExecContext(ctx,
			`INSERT INTO device_observations (device_id, source, observed_at) VALUES (?, 'arp', ?)`,
			id, now,
		); err != nil {
			t.Fatalf("seed observation %s: %v", id, err)
		}
	}

	insertDevice(ids["staleUnknown"], "unknown", "stale", "", "")
	insertDevice(ids["offlineUnk"], "unknown", "offline", "", "")
	insertDevice(ids["knownOffline"], "known", "offline", "", "")
	insertDevice(ids["namedOffline"], "unknown", "offline", "My Printer", "")
	insertDevice(ids["onlineUnknown"], "unknown", "online", "", "")
	insertDevice(ids["mergeTarget"], "unknown", "offline", "", "")
	insertDevice(ids["mergeChild"], "unknown", "online", "", ids["mergeTarget"])

	scanID := uuid.NewString()
	if _, err := st.Writer().ExecContext(ctx,
		`INSERT INTO scan_runs (scan_id, network_id, mode, status, started_at, host_count)
		 VALUES (?, ?, 'quick', 'completed', ?, 7)`,
		scanID, networkID, now,
	); err != nil {
		t.Fatalf("seed scan_run: %v", err)
	}
	if _, err := st.Writer().ExecContext(ctx,
		`INSERT INTO events (event_id, dedup_key, network_id, device_id, event_type, severity, summary, details_json, observed_at)
		 VALUES (?, ?, ?, ?, 'device_joined', 'info', 'joined', '{}', ?)`,
		uuid.NewString(), "dk-"+networkID, networkID, ids["onlineUnknown"], now,
	); err != nil {
		t.Fatalf("seed event: %v", err)
	}
	if _, err := st.Writer().ExecContext(ctx,
		`INSERT INTO camera_findings (finding_id, network_id, device_id, source_layer, risk_level, ip, evidence_json, observed_at)
		 VALUES (?, ?, ?, 'lan', 'low', '192.0.2.50', '[]', ?)`,
		uuid.NewString(), networkID, ids["onlineUnknown"], now,
	); err != nil {
		t.Fatalf("seed camera_finding: %v", err)
	}

	return ids
}

func doJSONReq(t *testing.T, handler http.Handler, method, path string, body any) *httptest.ResponseRecorder {
	t.Helper()
	var buf bytes.Buffer
	if body != nil {
		if err := json.NewEncoder(&buf).Encode(body); err != nil {
			t.Fatalf("encode body: %v", err)
		}
	}
	req := httptest.NewRequest(method, path, &buf)
	req.RemoteAddr = "127.0.0.1:54321"
	req.Header.Set("Content-Type", "application/json")
	rr := httptest.NewRecorder()
	handler.ServeHTTP(rr, req)
	return rr
}

func countTable(t *testing.T, st *storage.Store, query string, args ...any) int {
	t.Helper()
	var n int
	if err := st.Reader().QueryRowContext(context.Background(), query, args...).Scan(&n); err != nil {
		t.Fatalf("count %q: %v", query, err)
	}
	return n
}

func TestCleanupStaleDevicesEndpoint(t *testing.T) {
	_, _, srv := newTestAPIServer(t, &fakeScanner{})
	// Create a second store-backed server directly so we can inspect rows.
	tmp := t.TempDir()
	dbPath := filepath.Join(tmp, "netpulse.db")
	st, err := storage.Open(context.Background(), dbPath, filepath.Join(tmp, "backups"))
	if err != nil {
		t.Fatalf("storage.Open: %v", err)
	}
	defer func() { _ = st.Close() }()
	if _, err := st.Migrate(context.Background(), nil); err != nil {
		t.Fatalf("Migrate: %v", err)
	}
	srv = api.NewServer(api.ServerConfig{
		EngineVersion: "1.0.0-test",
		Store:         st,
		Monitor:       monitor.New(st),
		Scanner:       &fakeScanner{},
	})
	h := srv.Handler()

	ids := seedCleanupFixture(t, st, "net-cleanup-1")

	// confirm=false must return 400.
	rr := doJSONReq(t, h, http.MethodPost, "/storage/cleanup-stale-devices", map[string]any{"confirm": false})
	if rr.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for confirm=false, got %d: %s", rr.Code, rr.Body.String())
	}

	// confirm=true deletes only staleUnknown and offlineUnk.
	rr = doJSONReq(t, h, http.MethodPost, "/storage/cleanup-stale-devices", map[string]any{"confirm": true})
	if rr.Code != http.StatusOK {
		t.Fatalf("expected 200, got %d: %s", rr.Code, rr.Body.String())
	}
	var rep generated.CleanupStaleDevicesReport
	if err := json.Unmarshal(rr.Body.Bytes(), &rep); err != nil {
		t.Fatalf("unmarshal report: %v", err)
	}
	if rep.DeletedDevices != 2 || rep.DeletedAddresses != 2 || rep.DeletedObservations != 2 {
		t.Fatalf("unexpected cleanup report: %+v", rep)
	}

	for _, removed := range []string{ids["staleUnknown"], ids["offlineUnk"]} {
		if got := countTable(t, st, "SELECT COUNT(*) FROM devices WHERE device_id = ?", removed); got != 0 {
			t.Fatalf("expected device %s to be deleted", removed)
		}
	}
	for _, kept := range []string{ids["knownOffline"], ids["namedOffline"], ids["onlineUnknown"], ids["mergeTarget"], ids["mergeChild"]} {
		if got := countTable(t, st, "SELECT COUNT(*) FROM devices WHERE device_id = ?", kept); got != 1 {
			t.Fatalf("expected device %s to be retained", kept)
		}
	}
}

func TestDeleteDeviceEndpoint(t *testing.T) {
	tmp := t.TempDir()
	st, err := storage.Open(context.Background(), filepath.Join(tmp, "netpulse.db"), filepath.Join(tmp, "backups"))
	if err != nil {
		t.Fatalf("storage.Open: %v", err)
	}
	defer func() { _ = st.Close() }()
	if _, err := st.Migrate(context.Background(), nil); err != nil {
		t.Fatalf("Migrate: %v", err)
	}
	srv := api.NewServer(api.ServerConfig{
		EngineVersion: "1.0.0-test",
		Store:         st,
		Monitor:       monitor.New(st),
		Scanner:       &fakeScanner{},
	})
	h := srv.Handler()
	ids := seedCleanupFixture(t, st, "net-del-dev")

	// Bad UUID -> 400.
	if rr := doJSONReq(t, h, http.MethodDelete, "/devices/not-a-uuid", nil); rr.Code != http.StatusBadRequest {
		t.Fatalf("expected 400, got %d", rr.Code)
	}
	// Missing UUID -> 404.
	if rr := doJSONReq(t, h, http.MethodDelete, "/devices/"+uuid.NewString(), nil); rr.Code != http.StatusNotFound {
		t.Fatalf("expected 404, got %d", rr.Code)
	}
	// Known device -> 409 known_device_protected.
	rr := doJSONReq(t, h, http.MethodDelete, "/devices/"+ids["knownOffline"], nil)
	if rr.Code != http.StatusConflict || !strings.Contains(rr.Body.String(), "known_device_protected") {
		t.Fatalf("expected 409 known_device_protected, got %d: %s", rr.Code, rr.Body.String())
	}
	// Merge target -> 409 referenced_by_merged_tombstone.
	rr = doJSONReq(t, h, http.MethodDelete, "/devices/"+ids["mergeTarget"], nil)
	if rr.Code != http.StatusConflict || !strings.Contains(rr.Body.String(), "referenced_by_merged_tombstone") {
		t.Fatalf("expected 409 referenced_by_merged_tombstone, got %d: %s", rr.Code, rr.Body.String())
	}
	// Unknown device -> 200 and cascades.
	rr = doJSONReq(t, h, http.MethodDelete, "/devices/"+ids["staleUnknown"], nil)
	if rr.Code != http.StatusOK {
		t.Fatalf("expected 200, got %d: %s", rr.Code, rr.Body.String())
	}
	if got := countTable(t, st, "SELECT COUNT(*) FROM device_addresses WHERE device_id = ?", ids["staleUnknown"]); got != 0 {
		t.Fatalf("expected device_addresses cascade delete, got %d", got)
	}
	if got := countTable(t, st, "SELECT COUNT(*) FROM device_observations WHERE device_id = ?", ids["staleUnknown"]); got != 0 {
		t.Fatalf("expected device_observations cascade delete, got %d", got)
	}
}

func TestDeleteNetworkProfileEndpoint(t *testing.T) {
	tmp := t.TempDir()
	st, err := storage.Open(context.Background(), filepath.Join(tmp, "netpulse.db"), filepath.Join(tmp, "backups"))
	if err != nil {
		t.Fatalf("storage.Open: %v", err)
	}
	defer func() { _ = st.Close() }()
	if _, err := st.Migrate(context.Background(), nil); err != nil {
		t.Fatalf("Migrate: %v", err)
	}

	subnet := "192.0.2.0/24"
	guid := "{live-guid}"
	liveNetID, _ := reconciliation.DeriveNetworkID(reconciliation.NetworkInput{
		ConnectionType: "ethernet",
		WifiSSIDAccess: "not_required",
		InterfaceGUID:  guid,
		Subnet:         subnet,
	})
	oldNetID := "net-old-archive"

	seedCleanupFixture(t, st, liveNetID)
	seedCleanupFixture(t, st, oldNetID)

	sc := &activeProbingFakeScanner{
		live: discovery.NetworkIdentityInputs{
			ConnectionType: "ethernet",
			WifiSSIDAccess: "not_required",
			InterfaceGUID:  strPtr(guid),
			Subnet:         strPtr(subnet),
		},
	}
	srv := api.NewServer(api.ServerConfig{
		EngineVersion: "1.0.0-test",
		Store:         st,
		Monitor:       monitor.New(st),
		Scanner:       sc,
	})
	h := srv.Handler()

	// Missing network -> 404.
	if rr := doJSONReq(t, h, http.MethodDelete, "/networks/does-not-exist", nil); rr.Code != http.StatusNotFound {
		t.Fatalf("expected 404, got %d", rr.Code)
	}
	// Active network without allow_active=true -> 409.
	rr := doJSONReq(t, h, http.MethodDelete, "/networks/"+liveNetID, nil)
	if rr.Code != http.StatusConflict || !strings.Contains(rr.Body.String(), "active_network") {
		t.Fatalf("expected 409 active_network, got %d: %s", rr.Code, rr.Body.String())
	}
	// Old network -> 200 and leaves live network untouched.
	rr = doJSONReq(t, h, http.MethodDelete, "/networks/"+oldNetID, nil)
	if rr.Code != http.StatusOK {
		t.Fatalf("expected 200 for old network, got %d: %s", rr.Code, rr.Body.String())
	}
	var rep generated.DeleteNetworkReport
	if err := json.Unmarshal(rr.Body.Bytes(), &rep); err != nil {
		t.Fatalf("unmarshal: %v", err)
	}
	if rep.DeletedDevices != 7 || rep.DeletedScanRuns != 1 || rep.DeletedEvents != 1 || rep.DeletedCameraFindings != 1 {
		t.Fatalf("unexpected delete network report: %+v", rep)
	}
	if got := countTable(t, st, "SELECT COUNT(*) FROM network_profiles WHERE network_id = ?", liveNetID); got != 1 {
		t.Fatalf("expected live network retained")
	}
	// Active network with allow_active=true -> 200.
	rr = doJSONReq(t, h, http.MethodDelete, "/networks/"+liveNetID+"?allow_active=true", nil)
	if rr.Code != http.StatusOK {
		t.Fatalf("expected 200 with allow_active=true, got %d: %s", rr.Code, rr.Body.String())
	}
	if got := countTable(t, st, "SELECT COUNT(*) FROM network_profiles"); got != 0 {
		t.Fatalf("expected 0 networks left, got %d", got)
	}
}

func TestResetStorageEndpoint(t *testing.T) {
	tmp := t.TempDir()
	backupDir := filepath.Join(tmp, "backups")
	exportDir := filepath.Join(tmp, "exports")
	if err := os.MkdirAll(backupDir, 0o700); err != nil {
		t.Fatalf("mkdir backups: %v", err)
	}
	if err := os.MkdirAll(exportDir, 0o700); err != nil {
		t.Fatalf("mkdir exports: %v", err)
	}
	if err := os.WriteFile(filepath.Join(backupDir, "snap-1.db"), []byte("db"), 0o600); err != nil {
		t.Fatalf("write backup: %v", err)
	}
	if err := os.WriteFile(filepath.Join(backupDir, "keep.txt"), []byte("keep"), 0o600); err != nil {
		t.Fatalf("write keep: %v", err)
	}
	if err := os.WriteFile(filepath.Join(exportDir, "devices.csv"), []byte("ip\n"), 0o600); err != nil {
		t.Fatalf("write export csv: %v", err)
	}
	if err := os.WriteFile(filepath.Join(exportDir, "report.json"), []byte("{}"), 0o600); err != nil {
		t.Fatalf("write export json: %v", err)
	}

	st, err := storage.Open(context.Background(), filepath.Join(tmp, "netpulse.db"), backupDir)
	if err != nil {
		t.Fatalf("storage.Open: %v", err)
	}
	defer func() { _ = st.Close() }()
	if _, err := st.Migrate(context.Background(), nil); err != nil {
		t.Fatalf("Migrate: %v", err)
	}
	seedCleanupFixture(t, st, "net-reset-1")

	origKey := "synthetic-hmac-key-for-reset-test"
	if _, err := st.Writer().ExecContext(context.Background(),
		`INSERT INTO meta (key, value, updated_at) VALUES ('ssid_hmac_key', ?, ?)`,
		origKey, "2026-12-20T12:00:00Z",
	); err != nil {
		t.Fatalf("seed ssid_hmac_key: %v", err)
	}

	srv := api.NewServer(api.ServerConfig{
		EngineVersion: "1.0.0-test",
		Store:         st,
		Monitor:       monitor.New(st),
		Scanner:       &fakeScanner{},
		Now:           func() time.Time { return time.Date(2026, 12, 21, 12, 0, 0, 0, time.UTC) },
	})
	h := srv.Handler()

	// confirm=false -> 400.
	if rr := doJSONReq(t, h, http.MethodPost, "/storage/reset", map[string]any{"confirm": false}); rr.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for confirm=false, got %d", rr.Code)
	}

	rr := doJSONReq(t, h, http.MethodPost, "/storage/reset", map[string]any{
		"confirm":        true,
		"delete_backups": true,
		"delete_exports": true,
	})
	if rr.Code != http.StatusOK {
		t.Fatalf("expected 200, got %d: %s", rr.Code, rr.Body.String())
	}
	// Response must never leak absolute temp directory path.
	if strings.Contains(rr.Body.String(), tmp) {
		t.Fatalf("reset response leaked full OS path: %s", rr.Body.String())
	}

	var rep generated.ResetStorageReport
	if err := json.Unmarshal(rr.Body.Bytes(), &rep); err != nil {
		t.Fatalf("unmarshal: %v", err)
	}
	if rep.DeletedNetworks != 1 || rep.DeletedDevices != 7 || rep.DeletedScanRuns != 1 || rep.DeletedEvents != 1 || rep.DeletedCameraFindings != 1 {
		t.Fatalf("unexpected reset counts: %+v", rep)
	}
	if len(rep.DeletedBackupFiles) != 1 || rep.DeletedBackupFiles[0] != "snap-1.db" {
		t.Fatalf("unexpected deleted backups: %+v", rep.DeletedBackupFiles)
	}
	if len(rep.DeletedExportFiles) != 2 {
		t.Fatalf("unexpected deleted exports: %+v", rep.DeletedExportFiles)
	}
	if len(rep.Warnings) != 0 {
		t.Fatalf("expected 0 warnings, got %+v", rep.Warnings)
	}
	// Non-matching file in backups must stay.
	if _, err := os.Stat(filepath.Join(backupDir, "keep.txt")); err != nil {
		t.Fatalf("expected keep.txt preserved: %v", err)
	}
	// schema_migrations and meta.ssid_hmac_key must stay intact.
	if got := countTable(t, st, "SELECT COUNT(*) FROM schema_migrations"); got == 0 {
		t.Fatal("schema_migrations must be preserved")
	}
	var afterKey string
	if err := st.Reader().QueryRowContext(context.Background(), "SELECT value FROM meta WHERE key = 'ssid_hmac_key'").Scan(&afterKey); err != nil {
		t.Fatalf("read ssid_hmac_key after reset: %v", err)
	}
	if afterKey != origKey {
		t.Fatalf("ssid_hmac_key changed across reset")
	}
}
