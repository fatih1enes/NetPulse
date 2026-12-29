package reconciliation_test

import (
	"context"
	"errors"
	"path/filepath"
	"testing"
	"time"

	"netpulse/engine/internal/reconciliation"
	"netpulse/engine/internal/storage"
)

func openTestStore(t *testing.T) *storage.Store {
	t.Helper()
	ctx := context.Background()
	tmp := t.TempDir()
	st, err := storage.Open(ctx, filepath.Join(tmp, "netpulse.db"), filepath.Join(tmp, "backups"))
	if err != nil {
		t.Fatalf("Open: %v", err)
	}
	if _, err := st.Migrate(ctx, storage.DefaultMigrations); err != nil {
		t.Fatalf("Migrate: %v", err)
	}
	t.Cleanup(func() { _ = st.Close() })
	return st
}

func TestMergeFlattensTombstoneChainsABCToC(t *testing.T) {
	ctx := context.Background()
	st := openTestStore(t)
	now := time.Date(2026, 12, 20, 9, 0, 0, 0, time.UTC)

	a, err := reconciliation.ReconcileObservation(ctx, st, reconciliation.Observation{
		NetworkID: "n1", IP: "192.0.2.10", Family: "ipv4", Scope: "on_link", MAC: "00:12:34:00:00:01", MACSource: "arp",
	}, now)
	if err != nil {
		t.Fatalf("seed A: %v", err)
	}
	b, err := reconciliation.ReconcileObservation(ctx, st, reconciliation.Observation{
		NetworkID: "n1", IP: "192.0.2.11", Family: "ipv4", Scope: "on_link", MAC: "00:12:34:00:00:02", MACSource: "arp",
	}, now)
	if err != nil {
		t.Fatalf("seed B: %v", err)
	}
	c, err := reconciliation.ReconcileObservation(ctx, st, reconciliation.Observation{
		NetworkID: "n1", IP: "192.0.2.12", Family: "ipv4", Scope: "on_link", MAC: "00:12:34:00:00:03", MACSource: "arp",
	}, now)
	if err != nil {
		t.Fatalf("seed C: %v", err)
	}

	// Self-merge and missing UUID must fail cleanly.
	if _, err := reconciliation.MergeDevices(ctx, st, a.DeviceID, a.DeviceID); !errors.Is(err, reconciliation.ErrSelfMerge) {
		t.Fatalf("expected ErrSelfMerge, got %v", err)
	}
	if _, err := reconciliation.MergeDevices(ctx, st, "missing", c.DeviceID); !errors.Is(err, reconciliation.ErrDeviceNotFound) {
		t.Fatalf("expected ErrDeviceNotFound, got %v", err)
	}

	// Merge A -> B, then B -> C.
	if root, err := reconciliation.MergeDevices(ctx, st, a.DeviceID, b.DeviceID); err != nil || root != b.DeviceID {
		t.Fatalf("merge A->B: root=%q err=%v", root, err)
	}
	if root, err := reconciliation.MergeDevices(ctx, st, b.DeviceID, c.DeviceID); err != nil || root != c.DeviceID {
		t.Fatalf("merge B->C: root=%q err=%v", root, err)
	}

	// BOTH A and B must point directly to root C (zero chains!).
	for _, id := range []string{a.DeviceID, b.DeviceID} {
		var mergedInto string
		if err := st.Reader().QueryRowContext(ctx, "SELECT merged_into FROM devices WHERE device_id = ?", id).Scan(&mergedInto); err != nil {
			t.Fatalf("query merged_into(%s): %v", id, err)
		}
		if mergedInto != c.DeviceID {
			t.Fatalf("expected flattened merged_into=%s for %s, got %s", c.DeviceID, id, mergedInto)
		}
	}
}

func TestIdentityHierarchyLAAConflictAndLowConfidenceNetwork(t *testing.T) {
	ctx := context.Background()
	st := openTestStore(t)
	now := time.Date(2026, 12, 20, 9, 0, 0, 0, time.UTC)

	// 1. Same IP with two DIFFERENT global MACs => separate devices + MACConflict flag.
	r1, err := reconciliation.ReconcileObservation(ctx, st, reconciliation.Observation{
		NetworkID: "n1", IP: "192.0.2.20", Family: "ipv4", Scope: "on_link", MAC: "00:12:34:AA:BB:01", MACSource: "arp",
	}, now)
	if err != nil {
		t.Fatalf("r1: %v", err)
	}
	r2, err := reconciliation.ReconcileObservation(ctx, st, reconciliation.Observation{
		NetworkID: "n1", IP: "192.0.2.20", Family: "ipv4", Scope: "on_link", MAC: "00:56:78:AA:BB:02", MACSource: "arp",
	}, now)
	if err != nil {
		t.Fatalf("r2: %v", err)
	}
	if r1.DeviceID == r2.DeviceID || !r2.MACConflict {
		t.Fatalf("expected separate UUIDs and MACConflict=true on same IP different global MACs: r1=%+v r2=%+v", r1, r2)
	}

	// 2. Per-SSID LAA MAC reuses its UUID within the same network_id (vendor stays NULL);
	// a different LAA MAC allocates a distinct UUID.
	l1, err := reconciliation.ReconcileObservation(ctx, st, reconciliation.Observation{
		NetworkID: "n1", IP: "192.0.2.50", Family: "ipv4", Scope: "on_link", MAC: "02:AA:BB:CC:DD:01", MACSource: "arp", Vendor: "FakeVendor",
	}, now)
	if err != nil {
		t.Fatalf("l1: %v", err)
	}
	l2, err := reconciliation.ReconcileObservation(ctx, st, reconciliation.Observation{
		NetworkID: "n1", IP: "192.0.2.50", Family: "ipv4", Scope: "on_link", MAC: "02:AA:BB:CC:DD:01", MACSource: "arp", Vendor: "FakeVendor",
	}, now)
	if err != nil {
		t.Fatalf("l2: %v", err)
	}
	l3, err := reconciliation.ReconcileObservation(ctx, st, reconciliation.Observation{
		NetworkID: "n1", IP: "192.0.2.51", Family: "ipv4", Scope: "on_link", MAC: "02:AA:BB:CC:DD:02", MACSource: "arp", Vendor: "FakeVendor",
	}, now)
	if err != nil {
		t.Fatalf("l3: %v", err)
	}
	if !l1.IsRandomizedMAC || l1.DeviceID != l2.DeviceID || l2.MatchedBy != "laa_mac" {
		t.Fatalf("expected same per-SSID LAA MAC to reuse UUID: l1=%+v l2=%+v", l1, l2)
	}
	if l1.DeviceID == l3.DeviceID {
		t.Fatalf("expected different LAA MAC to allocate distinct UUID: l1=%+v l3=%+v", l1, l3)
	}
	var vendor *string
	if err := st.Reader().QueryRowContext(ctx, "SELECT vendor FROM devices WHERE device_id = ?", l1.DeviceID).Scan(&vendor); err != nil {
		t.Fatalf("query vendor: %v", err)
	}
	if vendor != nil {
		t.Fatalf("expected nil vendor for LAA MAC, got %q", *vendor)
	}

	// 2b. UDN match with existing global MAC rejects different LAA MAC (conflict + keeps vendor),
	// and upgrades an LAA/MAC-less UDN device when a global MAC arrives.
	u1, err := reconciliation.ReconcileObservation(ctx, st, reconciliation.Observation{
		NetworkID: "n1", IP: "192.0.2.60", Family: "ipv4", Scope: "on_link", MAC: "00:12:34:55:66:77", MACSource: "arp", SSDPUDN: "uuid:dev-global", Vendor: "GlobalCorp",
	}, now)
	if err != nil {
		t.Fatalf("u1: %v", err)
	}
	uConflict, err := reconciliation.ReconcileObservation(ctx, st, reconciliation.Observation{
		NetworkID: "n1", IP: "192.0.2.61", Family: "ipv4", Scope: "on_link", MAC: "02:12:34:55:66:88", MACSource: "arp", SSDPUDN: "uuid:dev-global",
	}, now)
	if err != nil {
		t.Fatalf("uConflict: %v", err)
	}
	if !uConflict.MACConflict || uConflict.DeviceID == u1.DeviceID {
		t.Fatalf("expected conflict + separate UUID when LAA MAC claims global-MAC UDN: u1=%+v uConflict=%+v", u1, uConflict)
	}
	var keptVendor *string
	_ = st.Reader().QueryRowContext(ctx, "SELECT vendor FROM devices WHERE device_id = ?", u1.DeviceID).Scan(&keptVendor)
	if keptVendor == nil || *keptVendor != "GlobalCorp" {
		t.Fatalf("expected GlobalCorp preserved, got %v", keptVendor)
	}

	uNoMac, err := reconciliation.ReconcileObservation(ctx, st, reconciliation.Observation{
		NetworkID: "n1", IP: "192.0.2.62", Family: "ipv4", Scope: "on_link", SSDPUDN: "uuid:dev-upgrade",
	}, now)
	if err != nil {
		t.Fatalf("uNoMac: %v", err)
	}
	uUpgraded, err := reconciliation.ReconcileObservation(ctx, st, reconciliation.Observation{
		NetworkID: "n1", IP: "192.0.2.62", Family: "ipv4", Scope: "on_link", MAC: "00:12:34:99:88:77", MACSource: "arp", SSDPUDN: "uuid:dev-upgrade", Vendor: "UpgradedCorp",
	}, now)
	if err != nil || uUpgraded.DeviceID != uNoMac.DeviceID {
		t.Fatalf("expected UDN upgrade to same UUID: uNoMac=%+v uUpgraded=%+v err=%v", uNoMac, uUpgraded, err)
	}
	var upMac *string
	var upLaa int
	_ = st.Reader().QueryRowContext(ctx, "SELECT primary_mac, mac_is_laa FROM devices WHERE device_id = ?", uNoMac.DeviceID).Scan(&upMac, &upLaa)
	if upMac == nil || *upMac != "00:12:34:99:88:77" || upLaa != 0 {
		t.Fatalf("expected upgraded global MAC, got mac=%v laa=%d", upMac, upLaa)
	}

	// 3. Low-confidence network_id (wifi SSID denied) + gateway MAC shift flags disambiguation without new profile.
	m1, err := reconciliation.UpsertNetworkProfile(ctx, st, reconciliation.NetworkInput{
		ConnectionType: "wifi", WifiSSIDAccess: "denied", InterfaceGUID: "{G1}", Subnet: "192.0.2.0/24", GatewayIP: "192.0.2.1", CurrentGatewayMAC: "00:E0:4C:00:00:01",
	}, now)
	if err != nil || m1.IdentityConfidence != "low" || !m1.IsNewProfile {
		t.Fatalf("unexpected m1: %+v err=%v", m1, err)
	}
	m2, err := reconciliation.UpsertNetworkProfile(ctx, st, reconciliation.NetworkInput{
		ConnectionType: "wifi", WifiSSIDAccess: "denied", InterfaceGUID: "{G1}", Subnet: "192.0.2.0/24", GatewayIP: "192.0.2.1", CurrentGatewayMAC: "00:E0:4C:00:00:99",
	}, now)
	if err != nil || m2.NetworkID != m1.NetworkID || !m2.GatewayMACChanged || !m2.LowConfidenceDisambiguat {
		t.Fatalf("expected low-confidence disambiguation on same profile, got %+v err=%v", m2, err)
	}
	// User-confirmed "New network" includes gateway MAC and creates a distinct profile.
	m3, err := reconciliation.UpsertNetworkProfile(ctx, st, reconciliation.NetworkInput{
		ConnectionType: "wifi", WifiSSIDAccess: "denied", InterfaceGUID: "{G1}", Subnet: "192.0.2.0/24", GatewayIP: "192.0.2.1", CurrentGatewayMAC: "00:E0:4C:00:00:99", UserConfirmedNewNetwork: true,
	}, now)
	if err != nil || m3.NetworkID == m1.NetworkID || !m3.IsNewProfile {
		t.Fatalf("expected distinct profile when UserConfirmedNewNetwork=true, got %+v err=%v", m3, err)
	}
}

func TestVendorUpdatePreservesOrUpdatesNonLAAOnly(t *testing.T) {
	ctx := context.Background()
	st, err := storage.Open(ctx, filepath.Join(t.TempDir(), "vendor.db"), "")
	if err != nil {
		t.Fatalf("open: %v", err)
	}
	defer func() { _ = st.Close() }()
	if _, err := st.Migrate(ctx, nil); err != nil {
		t.Fatalf("migrate: %v", err)
	}

	now := time.Date(2026, 12, 20, 12, 0, 0, 0, time.UTC)
	mac := "00:11:22:33:44:55"
	getVendor := func(devID string) *string {
		var v *string
		if qErr := st.Reader().QueryRowContext(ctx, "SELECT vendor FROM devices WHERE device_id = ?", devID).Scan(&v); qErr != nil {
			t.Fatalf("query vendor: %v", qErr)
		}
		return v
	}

	// 1. Initial observation without vendor -> NULL.
	o1, err := reconciliation.ReconcileObservation(ctx, st, reconciliation.Observation{
		NetworkID: "n1", IP: "192.0.2.20", Family: "ipv4", Scope: "on_link", MAC: mac, MACSource: "arp",
	}, now)
	if err != nil || getVendor(o1.DeviceID) != nil {
		t.Fatalf("expected initial nil vendor, got %v err=%v", getVendor(o1.DeviceID), err)
	}

	// 2. Next scan provides vendor -> populated.
	if _, err := reconciliation.ReconcileObservation(ctx, st, reconciliation.Observation{
		NetworkID: "n1", IP: "192.0.2.20", Family: "ipv4", Scope: "on_link", MAC: mac, MACSource: "arp", Vendor: "OldCorp",
	}, now.Add(time.Minute)); err != nil {
		t.Fatalf("update vendor 1: %v", err)
	}
	if v := getVendor(o1.DeviceID); v == nil || *v != "OldCorp" {
		t.Fatalf("expected OldCorp, got %v", v)
	}

	// 3. Empty vendor on later scan -> preserves OldCorp.
	if _, err := reconciliation.ReconcileObservation(ctx, st, reconciliation.Observation{
		NetworkID: "n1", IP: "192.0.2.20", Family: "ipv4", Scope: "on_link", MAC: mac, MACSource: "arp", Vendor: "",
	}, now.Add(2*time.Minute)); err != nil {
		t.Fatalf("preserve vendor: %v", err)
	}
	if v := getVendor(o1.DeviceID); v == nil || *v != "OldCorp" {
		t.Fatalf("expected preserved OldCorp, got %v", v)
	}

	// 4. Updated IEEE OUI DB yields a refined vendor -> updates to NewCorp.
	if _, err := reconciliation.ReconcileObservation(ctx, st, reconciliation.Observation{
		NetworkID: "n1", IP: "192.0.2.20", Family: "ipv4", Scope: "on_link", MAC: mac, MACSource: "arp", Vendor: "NewCorp",
	}, now.Add(3*time.Minute)); err != nil {
		t.Fatalf("update vendor 2: %v", err)
	}
	if v := getVendor(o1.DeviceID); v == nil || *v != "NewCorp" {
		t.Fatalf("expected NewCorp, got %v", v)
	}
}

func TestMergeDevicesGuardsMetadataAndReferences(t *testing.T) {
	ctx := context.Background()
	st, err := storage.Open(ctx, filepath.Join(t.TempDir(), "merge_guard.db"), "")
	if err != nil {
		t.Fatalf("open: %v", err)
	}
	defer func() { _ = st.Close() }()
	if _, err := st.Migrate(ctx, nil); err != nil {
		t.Fatalf("migrate: %v", err)
	}
	now := time.Date(2026, 12, 20, 12, 0, 0, 0, time.UTC)

	src, _ := reconciliation.ReconcileObservation(ctx, st, reconciliation.Observation{
		NetworkID: "n1", IP: "192.0.2.10", Family: "ipv4", Scope: "on_link", MAC: "00:11:22:33:44:01", MACSource: "arp",
	}, now)
	tgt, _ := reconciliation.ReconcileObservation(ctx, st, reconciliation.Observation{
		NetworkID: "n1", IP: "192.0.2.11", Family: "ipv4", Scope: "on_link", MAC: "00:11:22:33:44:02", MACSource: "arp",
	}, now)
	otherNet, _ := reconciliation.ReconcileObservation(ctx, st, reconciliation.Observation{
		NetworkID: "n2", IP: "192.0.2.12", Family: "ipv4", Scope: "on_link", MAC: "00:11:22:33:44:03", MACSource: "arp",
	}, now)

	// Cross-network merge MUST fail.
	if _, err := reconciliation.MergeDevices(ctx, st, src.DeviceID, otherNet.DeviceID); !errors.Is(err, reconciliation.ErrCrossNetworkMerge) {
		t.Fatalf("expected ErrCrossNetworkMerge, got %v", err)
	}

	// Set metadata + event + camera_finding on source; clear target primary flag to verify primary recovery.
	_, _ = st.Writer().ExecContext(ctx, "UPDATE devices SET custom_name = 'Salon', trust_state = 'known', alerts_muted = 1, proxy_arp_label = 1 WHERE device_id = ?", src.DeviceID)
	_, _ = st.Writer().ExecContext(ctx, "UPDATE device_addresses SET is_primary = 0 WHERE device_id = ?", tgt.DeviceID)
	_, _ = st.Writer().ExecContext(ctx, `INSERT INTO events (event_id, dedup_key, network_id, device_id, event_type, severity, summary, details_json, observed_at) VALUES ('ev-1','dk','n1',?,'device_joined','info','s','{}',?)`, src.DeviceID, now.Format(time.RFC3339Nano))
	_, _ = st.Writer().ExecContext(ctx, `INSERT INTO camera_findings (finding_id, network_id, device_id, fingerprint_key, source_layer, risk_level, heuristic_score, ip, evidence_json, client_isolation_detected, observed_at) VALUES ('cf-1','n1',?,'lan:192.0.2.10','lan','low',0.2,'192.0.2.10','[]',0,?)`, src.DeviceID, now.Format(time.RFC3339Nano))

	rootID, err := reconciliation.MergeDevices(ctx, st, src.DeviceID, tgt.DeviceID)
	if err != nil || rootID != tgt.DeviceID {
		t.Fatalf("merge failed: root=%s err=%v", rootID, err)
	}
	// Re-merging already merged source MUST return ErrAlreadyMerged.
	if _, err := reconciliation.MergeDevices(ctx, st, src.DeviceID, tgt.DeviceID); !errors.Is(err, reconciliation.ErrAlreadyMerged) {
		t.Fatalf("expected ErrAlreadyMerged, got %v", err)
	}
	var cname, trust string
	var muted, primCnt, evCnt, cfCnt int
	_ = st.Reader().QueryRowContext(ctx, "SELECT custom_name, trust_state, alerts_muted AND proxy_arp_label FROM devices WHERE device_id = ?", tgt.DeviceID).Scan(&cname, &trust, &muted)
	_ = st.Reader().QueryRowContext(ctx, "SELECT COUNT(*) FROM device_addresses WHERE device_id = ? AND is_primary = 1", tgt.DeviceID).Scan(&primCnt)
	_ = st.Reader().QueryRowContext(ctx, "SELECT COUNT(*) FROM events WHERE device_id = ?", tgt.DeviceID).Scan(&evCnt)
	_ = st.Reader().QueryRowContext(ctx, "SELECT COUNT(*) FROM camera_findings WHERE device_id = ?", tgt.DeviceID).Scan(&cfCnt)
	if cname != "Salon" || trust != "known" || muted != 1 || primCnt < 1 || evCnt != 1 || cfCnt != 1 {
		t.Fatalf("merge carry-over mismatch: cname=%q trust=%q muted=%d prim=%d ev=%d cf=%d", cname, trust, muted, primCnt, evCnt, cfCnt)
	}
}

func TestMACConflictExpiresWithOldLease(t *testing.T) {
	ctx := context.Background()
	for _, tc := range []struct {
		gap  time.Duration
		want bool
	}{{time.Minute, true}, {time.Hour, false}} {
		st := openTestStore(t)
		now := time.Date(2026, 12, 20, 9, 0, 0, 0, time.UTC)
		obs := reconciliation.Observation{NetworkID: "n1", IP: "192.0.2.20", Family: "ipv4", Scope: "on_link", MACSource: "arp"}
		obs.MAC = "00:12:34:AA:BB:01"
		if _, err := reconciliation.ReconcileObservation(ctx, st, obs, now); err != nil {
			t.Fatal(err)
		}
		obs.MAC = "00:56:78:AA:BB:02"
		got, err := reconciliation.ReconcileObservation(ctx, st, obs, now.Add(tc.gap))
		if err != nil || got.MACConflict != tc.want {
			t.Fatalf("gap %v: MACConflict=%v want %v (err=%v)", tc.gap, got.MACConflict, tc.want, err)
		}
	}
}
