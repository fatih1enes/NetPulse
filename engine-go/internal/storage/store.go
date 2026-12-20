package storage

import (
	"context"
	"crypto/rand"
	"database/sql"
	"encoding/hex"
	"errors"
	"fmt"
	"net/url"
	"os"
	"path/filepath"
	"time"

	_ "modernc.org/sqlite"
)

// Migration defines a forward-only versioned SQL schema migration.
type Migration struct {
	Version int
	Name    string
	SQL     string
}

// DefaultMigrations holds the v1.0 schema migrations.
var DefaultMigrations = []Migration{
	{
		Version: 1,
		Name:    "initial_v1_schema",
		SQL: `
CREATE TABLE IF NOT EXISTS network_profiles (
    network_id TEXT PRIMARY KEY,
    connection_type TEXT NOT NULL CHECK (connection_type IN ('wifi', 'ethernet', 'unknown')),
    ssid_hmac TEXT,
    identity_confidence TEXT NOT NULL CHECK (identity_confidence IN ('high', 'low')),
    interface_guid TEXT,
    nlm_network_guid TEXT,
    dns_suffix TEXT,
    subnet TEXT NOT NULL,
    gateway_ip TEXT,
    gateway_ipv6 TEXT,
    approved_gateway_mac_baseline TEXT,
    current_gateway_mac TEXT,
    wifi_ssid_access TEXT NOT NULL CHECK (wifi_ssid_access IN ('granted', 'denied', 'not_required')),
    user_confirmed_new_network INTEGER NOT NULL DEFAULT 0,
    first_seen_at TEXT NOT NULL,
    last_seen_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS devices (
    device_id TEXT PRIMARY KEY,
    network_id TEXT NOT NULL,
    merged_into TEXT REFERENCES devices(device_id),
    trust_state TEXT NOT NULL DEFAULT 'unknown' CHECK (trust_state IN ('unknown', 'known', 'ignored')),
    status TEXT NOT NULL DEFAULT 'online' CHECK (status IN ('online', 'stale', 'offline', 'unknown')),
    missed_scans INTEGER NOT NULL DEFAULT 0,
    primary_mac TEXT,
    mac_is_laa INTEGER NOT NULL DEFAULT 0,
    ssdp_udn TEXT,
    hostname TEXT,
    vendor TEXT,
    mdns_name TEXT,
    ssdp_friendly_name TEXT,
    onvif_model TEXT,
    category TEXT NOT NULL DEFAULT 'unknown',
    rule_version TEXT NOT NULL DEFAULT 'v0',
    heuristic_score REAL NOT NULL DEFAULT 0,
    calibrated_confidence REAL,
    proxy_arp_label INTEGER NOT NULL DEFAULT 0,
    alerts_muted INTEGER NOT NULL DEFAULT 0,
    first_seen_at TEXT NOT NULL,
    last_seen_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_devices_network ON devices(network_id);
CREATE INDEX IF NOT EXISTS idx_devices_merged_into ON devices(merged_into);
CREATE INDEX IF NOT EXISTS idx_devices_primary_mac ON devices(primary_mac);
CREATE INDEX IF NOT EXISTS idx_devices_ssdp_udn ON devices(ssdp_udn);
CREATE INDEX IF NOT EXISTS idx_devices_laa_trust ON devices(mac_is_laa, trust_state);

CREATE TABLE IF NOT EXISTS device_addresses (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    device_id TEXT NOT NULL REFERENCES devices(device_id) ON DELETE CASCADE,
    ip TEXT NOT NULL,
    family TEXT NOT NULL CHECK (family IN ('ipv4', 'ipv6')),
    scope TEXT NOT NULL CHECK (scope IN ('on_link', 'link_local', 'ula', 'global')),
    mac TEXT,
    mac_source TEXT CHECK (mac_source IS NULL OR mac_source IN ('arp', 'ndp', 'dhcp', 'manual')),
    is_primary INTEGER NOT NULL DEFAULT 0,
    last_seen_at TEXT NOT NULL,
    UNIQUE (device_id, ip)
);
CREATE INDEX IF NOT EXISTS idx_device_addresses_ip ON device_addresses(ip);

CREATE TABLE IF NOT EXISTS scan_runs (
    scan_id TEXT PRIMARY KEY,
    network_id TEXT NOT NULL,
    mode TEXT NOT NULL CHECK (mode IN ('quick', 'full')),
    status TEXT NOT NULL CHECK (status IN ('queued', 'running', 'completed', 'failed')),
    started_at TEXT NOT NULL,
    finished_at TEXT,
    host_count INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS device_observations (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    device_id TEXT NOT NULL REFERENCES devices(device_id) ON DELETE CASCADE,
    scan_run_id TEXT REFERENCES scan_runs(scan_id) ON DELETE SET NULL,
    source TEXT NOT NULL,
    rtt_ms REAL,
    ttl INTEGER,
    raw_json TEXT,
    observed_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_observations_device_time ON device_observations(device_id, observed_at);

CREATE TABLE IF NOT EXISTS events (
    seq INTEGER PRIMARY KEY AUTOINCREMENT,
    event_id TEXT NOT NULL UNIQUE,
    dedup_key TEXT NOT NULL,
    network_id TEXT NOT NULL,
    device_id TEXT,
    fingerprint_key TEXT,
    event_type TEXT NOT NULL,
    severity TEXT NOT NULL CHECK (severity IN ('info', 'warning', 'critical')),
    summary TEXT NOT NULL,
    details_json TEXT NOT NULL,
    observed_at TEXT NOT NULL
);
-- NON-UNIQUE index on dedup_key so A->B->A->B transitions are always preserved.
CREATE INDEX IF NOT EXISTS idx_events_dedup_key ON events(dedup_key);
CREATE INDEX IF NOT EXISTS idx_events_network_seq ON events(network_id, seq);
CREATE INDEX IF NOT EXISTS idx_events_observed_at ON events(observed_at);

CREATE TABLE IF NOT EXISTS muted_fingerprints (
    fingerprint_key TEXT PRIMARY KEY,
    muted_at TEXT NOT NULL,
    reason TEXT
);
`,
	},
	{
		Version: 2,
		Name:    "expand_mac_source_device_meta_and_camera_findings",
		SQL: `
ALTER TABLE devices ADD COLUMN custom_name TEXT;

CREATE TABLE device_addresses_v2 (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    device_id TEXT NOT NULL REFERENCES devices(device_id) ON DELETE CASCADE,
    ip TEXT NOT NULL,
    family TEXT NOT NULL CHECK (family IN ('ipv4', 'ipv6')),
    scope TEXT NOT NULL CHECK (scope IN ('on_link', 'link_local', 'ula', 'global')),
    mac TEXT,
    mac_source TEXT CHECK (mac_source IS NULL OR mac_source IN (
        'arp', 'ndp', 'dhcp', 'manual',
        'neighbor_table', 'mdns_txt', 'ssdp', 'onvif', 'pc_sync'
    )),
    is_primary INTEGER NOT NULL DEFAULT 0,
    last_seen_at TEXT NOT NULL,
    UNIQUE (device_id, ip)
);
INSERT INTO device_addresses_v2 (id, device_id, ip, family, scope, mac, mac_source, is_primary, last_seen_at)
    SELECT id, device_id, ip, family, scope, mac, mac_source, is_primary, last_seen_at
    FROM device_addresses;
DROP TABLE device_addresses;
ALTER TABLE device_addresses_v2 RENAME TO device_addresses;
CREATE INDEX IF NOT EXISTS idx_device_addresses_ip ON device_addresses(ip);

CREATE TABLE IF NOT EXISTS camera_findings (
    finding_id TEXT PRIMARY KEY,
    network_id TEXT NOT NULL,
    device_id TEXT REFERENCES devices(device_id) ON DELETE SET NULL,
    fingerprint_key TEXT,
    source_layer TEXT NOT NULL CHECK (source_layer = 'lan'),
    risk_level TEXT NOT NULL CHECK (risk_level IN ('low', 'medium', 'high')),
    heuristic_score REAL NOT NULL DEFAULT 0,
    calibrated_confidence REAL,
    ip TEXT NOT NULL,
    mac TEXT,
    mac_source TEXT CHECK (mac_source IS NULL OR mac_source IN (
        'arp', 'ndp', 'dhcp', 'manual',
        'neighbor_table', 'mdns_txt', 'ssdp', 'onvif', 'pc_sync'
    )),
    evidence_json TEXT NOT NULL,
    client_isolation_detected INTEGER NOT NULL DEFAULT 0,
    false_positive_watch_note TEXT,
    observed_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_camera_findings_network ON camera_findings(network_id);
CREATE INDEX IF NOT EXISTS idx_camera_findings_fp_key ON camera_findings(fingerprint_key);
`,
	},
	{
		Version: 3,
		Name:    "allow_cancelled_scan_status_and_meta_table",
		SQL: `
CREATE TABLE scan_runs_v3 (
    scan_id TEXT PRIMARY KEY,
    network_id TEXT NOT NULL,
    mode TEXT NOT NULL CHECK (mode IN ('quick', 'full')),
    status TEXT NOT NULL CHECK (status IN ('queued', 'running', 'completed', 'cancelled', 'failed')),
    started_at TEXT NOT NULL,
    finished_at TEXT,
    host_count INTEGER NOT NULL DEFAULT 0
);
INSERT INTO scan_runs_v3 (scan_id, network_id, mode, status, started_at, finished_at, host_count)
    SELECT scan_id, network_id, mode, status, started_at, finished_at, host_count
    FROM scan_runs;
DROP TABLE scan_runs;
ALTER TABLE scan_runs_v3 RENAME TO scan_runs;

CREATE TABLE IF NOT EXISTS meta (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL,
    updated_at TEXT NOT NULL
);
`,
	},
}

// Store exposes one WAL writer pool and one read-only query_only reader pool.
type Store struct {
	path      string
	backupDir string
	writer    *sql.DB
	reader    *sql.DB
}

func buildSQLiteURI(path string, readOnly bool) (string, error) {
	abs, err := filepath.Abs(filepath.Clean(path))
	if err != nil {
		return "", err
	}
	u := &url.URL{
		Scheme: "file",
		Path:   filepath.ToSlash(abs),
	}
	if len(u.Path) >= 2 && u.Path[1] == ':' {
		u.Path = "/" + u.Path
	}
	q := u.Query()
	q.Add("_pragma", "busy_timeout(5000)")
	if readOnly {
		q.Set("mode", "ro")
		q.Add("_pragma", "query_only(1)")
	} else {
		q.Set("mode", "rwc")
		q.Add("_pragma", "journal_mode(WAL)")
		q.Add("_pragma", "synchronous(NORMAL)")
		q.Add("_pragma", "foreign_keys(ON)")
	}
	u.RawQuery = q.Encode()
	return u.String(), nil
}

// buildBackupSQLiteURI opens a backup destination in self-contained DELETE journal mode
// (instead of WAL) so backups never require companion -wal/-shm sidecar files.
func buildBackupSQLiteURI(path string) (string, error) {
	abs, err := filepath.Abs(filepath.Clean(path))
	if err != nil {
		return "", err
	}
	u := &url.URL{
		Scheme: "file",
		Path:   filepath.ToSlash(abs),
	}
	if len(u.Path) >= 2 && u.Path[1] == ':' {
		u.Path = "/" + u.Path
	}
	q := u.Query()
	q.Set("mode", "rwc")
	q.Add("_pragma", "busy_timeout(5000)")
	q.Add("_pragma", "journal_mode(DELETE)")
	q.Add("_pragma", "synchronous(FULL)")
	u.RawQuery = q.Encode()
	return u.String(), nil
}

// Open initializes writer (MaxOpenConns=1, WAL) and reader (query_only) pools.
func Open(ctx context.Context, dbPath string, backupDir string) (*Store, error) {
	abs, err := filepath.Abs(filepath.Clean(dbPath))
	if err != nil {
		return nil, err
	}
	if err := os.MkdirAll(filepath.Dir(abs), 0o700); err != nil {
		return nil, fmt.Errorf("create db dir: %w", err)
	}
	if backupDir == "" {
		backupDir = filepath.Join(filepath.Dir(abs), "backups")
	}

	writerURI, err := buildSQLiteURI(abs, false)
	if err != nil {
		return nil, err
	}
	writer, err := sql.Open("sqlite", writerURI)
	if err != nil {
		return nil, fmt.Errorf("open writer db: %w", err)
	}
	writer.SetMaxOpenConns(1)
	writer.SetMaxIdleConns(1)

	if err := writer.PingContext(ctx); err != nil {
		_ = writer.Close()
		return nil, fmt.Errorf("ping writer db: %w", err)
	}

	// Ensure schema_migrations exists before opening read-only pool checks.
	if _, err := writer.ExecContext(ctx, `
		CREATE TABLE IF NOT EXISTS schema_migrations (
			version INTEGER PRIMARY KEY,
			name TEXT NOT NULL,
			applied_at TEXT NOT NULL
		);`); err != nil {
		_ = writer.Close()
		return nil, fmt.Errorf("init schema_migrations: %w", err)
	}

	readerURI, err := buildSQLiteURI(abs, true)
	if err != nil {
		_ = writer.Close()
		return nil, err
	}
	reader, err := sql.Open("sqlite", readerURI)
	if err != nil {
		_ = writer.Close()
		return nil, fmt.Errorf("open reader db: %w", err)
	}
	reader.SetMaxOpenConns(4)
	reader.SetMaxIdleConns(2)

	if err := reader.PingContext(ctx); err != nil {
		_ = reader.Close()
		_ = writer.Close()
		return nil, fmt.Errorf("ping reader db: %w", err)
	}

	return &Store{
		path:      abs,
		backupDir: backupDir,
		writer:    writer,
		reader:    reader,
	}, nil
}

// Writer returns the single-connection WAL writer pool.
func (s *Store) Writer() *sql.DB { return s.writer }

// Reader returns the read-only query_only reader pool.
func (s *Store) Reader() *sql.DB { return s.reader }

// Path returns the absolute SQLite file path.
func (s *Store) Path() string { return s.path }

// BackupDir returns the backup directory path.
func (s *Store) BackupDir() string { return s.backupDir }

// Close closes both reader and writer pools.
func (s *Store) Close() error {
	var errs []error
	if s.reader != nil {
		errs = append(errs, s.reader.Close())
	}
	if s.writer != nil {
		errs = append(errs, s.writer.Close())
	}
	return errors.Join(errs...)
}

// SchemaVersion returns the highest applied migration version (0 if none).
func (s *Store) SchemaVersion(ctx context.Context) (int, error) {
	var ver sql.NullInt64
	if err := s.reader.QueryRowContext(ctx, "SELECT MAX(version) FROM schema_migrations").Scan(&ver); err != nil {
		return 0, err
	}
	if !ver.Valid {
		return 0, nil
	}
	return int(ver.Int64), nil
}

// Migrate applies pending forward migrations. Before applying any pending migration
// on a DB with existing data/migrations, it takes a verified Online Backup snapshot.
// Returns the pre-migration backup result (if taken) and any migration error.
func (s *Store) Migrate(ctx context.Context, migrations []Migration) (*BackupResult, error) {
	if len(migrations) == 0 {
		migrations = DefaultMigrations
	}
	applied := make(map[int]bool)
	rows, err := s.reader.QueryContext(ctx, "SELECT version FROM schema_migrations")
	if err != nil {
		return nil, err
	}
	for rows.Next() {
		var v int
		if err := rows.Scan(&v); err != nil {
			_ = rows.Close()
			return nil, err
		}
		applied[v] = true
	}
	_ = rows.Close()

	var pending []Migration
	for _, m := range migrations {
		if !applied[m.Version] {
			pending = append(pending, m)
		}
	}
	if len(pending) == 0 {
		return nil, nil
	}

	var backup *BackupResult
	if len(applied) > 0 {
		if err := os.MkdirAll(s.backupDir, 0o700); err != nil {
			return nil, err
		}
		bPath := filepath.Join(
			s.backupDir,
			fmt.Sprintf("pre_migrate_v%d_%s.db", pending[0].Version, time.Now().UTC().Format("20060102T150405.000000000Z")),
		)
		res, err := s.OnlineBackup(ctx, bPath)
		if err != nil {
			return nil, fmt.Errorf("pre-migration backup failed: %w", err)
		}
		backup = &res
	}

	// Disable foreign_keys during table-rebuilding migrations (e.g. scan_runs v3),
	// then validate with PRAGMA foreign_key_check and restore foreign_keys=ON.
	if _, err := s.writer.ExecContext(ctx, "PRAGMA foreign_keys = OFF"); err != nil {
		return backup, fmt.Errorf("disable foreign_keys for migration: %w", err)
	}
	defer func() {
		_, _ = s.writer.ExecContext(context.Background(), "PRAGMA foreign_keys = ON")
	}()

	for _, m := range pending {
		tx, err := s.writer.BeginTx(ctx, nil)
		if err != nil {
			return backup, err
		}
		if _, err := tx.ExecContext(ctx, m.SQL); err != nil {
			_ = tx.Rollback()
			return backup, fmt.Errorf("migration v%d (%s) failed: %w", m.Version, m.Name, err)
		}
		if _, err := tx.ExecContext(
			ctx,
			"INSERT INTO schema_migrations (version, name, applied_at) VALUES (?, ?, ?)",
			m.Version, m.Name, time.Now().UTC().Format(time.RFC3339Nano),
		); err != nil {
			_ = tx.Rollback()
			return backup, fmt.Errorf("record migration v%d: %w", m.Version, err)
		}
		if err := tx.Commit(); err != nil {
			return backup, fmt.Errorf("commit migration v%d: %w", m.Version, err)
		}
	}

	if _, err := s.writer.ExecContext(ctx, "PRAGMA foreign_keys = ON"); err != nil {
		return backup, fmt.Errorf("re-enable foreign_keys after migration: %w", err)
	}
	fkRows, err := s.writer.QueryContext(ctx, "PRAGMA foreign_key_check")
	if err != nil {
		return backup, fmt.Errorf("post-migration foreign_key_check: %w", err)
	}
	hasFKViolation := fkRows.Next()
	_ = fkRows.Close()
	if hasFKViolation {
		return backup, errors.New("post-migration foreign_key_check detected integrity violations")
	}

	if err := VerifyIntegrity(ctx, s.path); err != nil {
		return backup, fmt.Errorf("post-migration integrity check failed: %w", err)
	}
	return backup, nil
}

// GetOrCreateHMACKey loads the per-installation 32-byte random SSID HMAC key from the
// local SQLite meta table, generating and persisting a fresh cryptographic key on first run.
// Historical network_profiles hashed under the pre-v1.0 static key remain intact as past profiles.
func (s *Store) GetOrCreateHMACKey(ctx context.Context) ([]byte, error) {
	const metaKey = "ssid_hmac_key"
	var rawHex string
	err := s.reader.QueryRowContext(ctx, "SELECT value FROM meta WHERE key = ?", metaKey).Scan(&rawHex)
	if err == nil {
		if decoded, dErr := hex.DecodeString(rawHex); dErr == nil && len(decoded) == 32 {
			return decoded, nil
		}
	} else if !errors.Is(err, sql.ErrNoRows) {
		return nil, fmt.Errorf("query meta.%s: %w", metaKey, err)
	}

	buf := make([]byte, 32)
	if _, err := rand.Read(buf); err != nil {
		return nil, fmt.Errorf("generate random hmac key: %w", err)
	}
	hexKey := hex.EncodeToString(buf)
	if _, err := s.writer.ExecContext(ctx,
		`INSERT OR IGNORE INTO meta (key, value, updated_at) VALUES (?, ?, ?)`,
		metaKey, hexKey, time.Now().UTC().Format(time.RFC3339Nano),
	); err != nil {
		return nil, fmt.Errorf("persist meta.%s: %w", metaKey, err)
	}

	// Re-read from writer to guarantee consistency if two callers raced.
	if err := s.writer.QueryRowContext(ctx, "SELECT value FROM meta WHERE key = ?", metaKey).Scan(&rawHex); err != nil {
		return nil, fmt.Errorf("reload meta.%s: %w", metaKey, err)
	}
	decoded, err := hex.DecodeString(rawHex)
	if err != nil || len(decoded) != 32 {
		return nil, fmt.Errorf("invalid persisted meta.%s length", metaKey)
	}
	return decoded, nil
}
