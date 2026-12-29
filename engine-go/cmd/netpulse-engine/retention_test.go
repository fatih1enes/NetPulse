package main

import (
	"bytes"
	"context"
	"encoding/json"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"netpulse/engine/internal/storage"
)

func TestSidecarStartRemovesExpiredRecords(t *testing.T) {
	ctx := context.Background()
	dbPath := filepath.Join(t.TempDir(), "netpulse.db")
	withStore := func(fn func(*storage.Store)) {
		st, err := storage.Open(ctx, dbPath, "")
		if err != nil {
			t.Fatal(err)
		}
		defer func() { _ = st.Close() }()
		if _, err := st.Migrate(ctx, nil); err != nil {
			t.Fatal(err)
		}
		fn(st)
	}
	withStore(func(st *storage.Store) {
		for id, days := range map[string]int{"old": 45, "recent": 20} {
			at := time.Now().UTC().AddDate(0, 0, -days).Format(time.RFC3339)
			if _, err := st.Writer().ExecContext(ctx, `INSERT INTO events (event_id, dedup_key, network_id, event_type, severity, summary, details_json, observed_at) VALUES (?, 'k', 'n', 'device_joined', 'info', 's', '{}', ?)`, id, at); err != nil {
				t.Fatal(err)
			}
		}
	})

	// Stdin ends after the handshake, so the sidecar starts, reports ready and shuts down.
	handshake, err := json.Marshal(map[string]string{"token": strings.Repeat("ab", 32), "db_path": dbPath})
	if err != nil {
		t.Fatal(err)
	}
	var stdout, stderr bytes.Buffer
	if code := runSidecar(bytes.NewReader(append(handshake, '\n')), &stdout, &stderr); code != 0 {
		t.Fatalf("sidecar exit code %d: %s", code, stderr.String())
	}

	withStore(func(st *storage.Store) {
		var left string
		if err := st.Reader().QueryRowContext(ctx, "SELECT GROUP_CONCAT(event_id) FROM events").Scan(&left); err != nil {
			t.Fatal(err)
		}
		if left != "recent" {
			t.Fatalf("want only the recent event kept, got %q", left)
		}
	})
}
