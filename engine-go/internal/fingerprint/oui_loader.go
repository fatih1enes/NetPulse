package fingerprint

import (
	"database/sql"
	"fmt"
	"net/url"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"

	_ "modernc.org/sqlite"
)

var macCleanRe = regexp.MustCompile(`[^0-9A-Fa-f]`)

// OUIMetadata exposes provenance rows from the SQLite `metadata` table.
type OUIMetadata struct {
	Source    string `json:"source"`
	UpdatedAt string `json:"updated_at"`
	SHA256    string `json:"sha256"`
	MALRows   int    `json:"mal_rows"`
	MAMRows   int    `json:"mam_rows"`
	MASRows   int    `json:"mas_rows"`
}

// OUIDatabase wraps a read-only IEEE MA-L / MA-M / MA-S SQLite prefix table.
type OUIDatabase struct {
	db   *sql.DB
	meta OUIMetadata
}

// OpenOUIDatabase opens an IEEE OUI SQLite DB strictly read-only.
func OpenOUIDatabase(path string) (*OUIDatabase, error) {
	abs, err := filepath.Abs(filepath.Clean(path))
	if err != nil {
		return nil, err
	}
	u := &url.URL{
		Scheme: "file",
		Path:   filepath.ToSlash(abs),
	}
	if len(u.Path) >= 2 && u.Path[1] == ':' {
		// Windows drive-letter URI requires leading slash: file:///C:/...
		u.Path = "/" + u.Path
	}
	q := u.Query()
	q.Set("mode", "ro")
	q.Add("_pragma", "query_only(1)")
	u.RawQuery = q.Encode()

	db, err := sql.Open("sqlite", u.String())
	if err != nil {
		return nil, fmt.Errorf("open OUI sqlite %s: %w", path, err)
	}
	db.SetMaxOpenConns(1)

	meta, err := readMetadata(db)
	if err != nil {
		_ = db.Close()
		return nil, err
	}
	return &OUIDatabase{db: db, meta: meta}, nil
}

// Metadata returns provenance metadata from the database.
func (o *OUIDatabase) Metadata() OUIMetadata {
	if o == nil {
		return OUIMetadata{}
	}
	return o.meta
}

// Close closes the underlying read-only SQLite connection.
func (o *OUIDatabase) Close() error {
	if o == nil || o.db == nil {
		return nil
	}
	return o.db.Close()
}

// Lookup performs longest-prefix IEEE lookup: MA-S (36) -> MA-M (28) -> MA-L (24).
// Returns ("", false) for invalid, multicast (0x01), or locally administered (0x02) MACs.
func (o *OUIDatabase) Lookup(mac string) (string, bool) {
	if o == nil || o.db == nil {
		return "", false
	}
	cleaned := strings.ToUpper(macCleanRe.ReplaceAllString(mac, ""))
	if len(cleaned) != 12 {
		return "", false
	}
	firstOctet, err := strconv.ParseUint(cleaned[:2], 16, 8)
	if err != nil || (firstOctet&0x03) != 0 {
		// Reject multicast (bit 0) and locally administered (bit 1) addresses.
		return "", false
	}

	tiers := []struct {
		bits   int
		length int
	}{
		{36, 9},
		{28, 7},
		{24, 6},
	}
	for _, tier := range tiers {
		var org string
		err := o.db.QueryRow(
			"SELECT organization FROM prefixes WHERE prefix_bits = ? AND prefix_hex = ?",
			tier.bits,
			cleaned[:tier.length],
		).Scan(&org)
		if err == nil && org != "" {
			return org, true
		}
	}
	return "", false
}

func readMetadata(db *sql.DB) (OUIMetadata, error) {
	rows, err := db.Query("SELECT key, value FROM metadata")
	if err != nil {
		return OUIMetadata{}, fmt.Errorf("read OUI metadata: %w", err)
	}
	defer func() { _ = rows.Close() }()

	kv := make(map[string]string)
	for rows.Next() {
		var k, v string
		if err := rows.Scan(&k, &v); err != nil {
			return OUIMetadata{}, err
		}
		kv[k] = v
	}
	if err := rows.Err(); err != nil {
		return OUIMetadata{}, err
	}
	mal, _ := strconv.Atoi(kv["mal_rows"])
	mam, _ := strconv.Atoi(kv["mam_rows"])
	mas, _ := strconv.Atoi(kv["mas_rows"])
	return OUIMetadata{
		Source:    kv["source"],
		UpdatedAt: kv["updated_at"],
		SHA256:    kv["sha256"],
		MALRows:   mal,
		MAMRows:   mam,
		MASRows:   mas,
	}, nil
}
