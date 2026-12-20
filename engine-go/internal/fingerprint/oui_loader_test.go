package fingerprint_test

import (
	"path/filepath"
	"testing"

	"netpulse/engine/internal/fingerprint"
)

func TestOUIDatabaseLongestPrefixAndMetadata(t *testing.T) {
	dbPath := filepath.Join("..", "..", "..", "fixtures", "golden_networks", "ieee_test_subset.db")
	db, err := fingerprint.OpenOUIDatabase(dbPath)
	if err != nil {
		t.Fatalf("OpenOUIDatabase: %v", err)
	}
	defer func() { _ = db.Close() }()

	meta := db.Metadata()
	if meta.Source != "test_subset" || len(meta.SHA256) != 64 || meta.MALRows != 8 || meta.MAMRows != 2 || meta.MASRows != 2 {
		t.Fatalf("unexpected OUI metadata: %+v", meta)
	}

	cases := []struct {
		mac    string
		want   string
		wantOK bool
	}{
		{"00:D0:E0:12:34:56", "TEST_SUBSET Overlap Corp MA-S", true},
		{"00:D0:E0:19:99:99", "TEST_SUBSET Overlap Corp MA-M", true},
		{"00:D0:E0:55:66:77", "TEST_SUBSET Generic Overlap Corp MA-L", true},
		{"00:12:34:AA:BB:CC", "TEST_SUBSET Hikvision Digital Technology", true},
		{"02:12:34:56:78:9A", "", false}, // locally administered
		{"DA:A1:19:00:00:01", "", false}, // locally administered
		{"01:12:34:56:78:9A", "", false}, // multicast
		{"03:12:34:56:78:9A", "", false}, // multicast + LAA
		{"00:12:34", "", false},          // invalid length
	}
	for _, tc := range cases {
		got, ok := db.Lookup(tc.mac)
		if ok != tc.wantOK || got != tc.want {
			t.Fatalf("Lookup(%s) = (%q,%v), want (%q,%v)", tc.mac, got, ok, tc.want, tc.wantOK)
		}
	}
}
