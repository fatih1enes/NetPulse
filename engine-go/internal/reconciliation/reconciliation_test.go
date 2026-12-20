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

	// 2. Randomized LAA MAC always gets a new UUID with vendor = NULL.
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
	if !l1.IsRandomizedMAC || l1.DeviceID == l2.DeviceID {
		t.Fatalf("expected distinct UUIDs for LAA MACs: l1=%+v l2=%+v", l1, l2)
	}
	var vendor *string
	if err := st.Reader().QueryRowContext(ctx, "SELECT vendor FROM devices WHERE device_id = ?", l1.DeviceID).Scan(&vendor); err != nil {
		t.Fatalf("query vendor: %v", err)
	}
	if vendor != nil {
		t.Fatalf("expected nil vendor for LAA MAC, got %q", *vendor)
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
