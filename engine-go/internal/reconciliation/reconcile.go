package reconciliation

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"regexp"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"

	"netpulse/engine/internal/storage"
)

var (
	// ErrSelfMerge is returned when merging a device into itself.
	ErrSelfMerge = errors.New("cannot merge a device into itself")
	// ErrDeviceNotFound is returned when source or target UUID does not exist.
	ErrDeviceNotFound = errors.New("device not found")
	// ErrAlreadyMerged is returned when attempting to merge a source device that was already merged.
	ErrAlreadyMerged = errors.New("source device is already merged")
	// ErrCrossNetworkMerge is returned when attempting to merge devices from different networks.
	ErrCrossNetworkMerge = errors.New("cannot merge devices from different networks")

	macCleanRe = regexp.MustCompile(`[^0-9A-Fa-f]`)
)

// macConflictWindow bounds how recently another device must have held an IP for a new MAC
// on that IP to count as a conflict. Past it, a reused DHCP lease is the likely cause.
const macConflictWindow = 10 * time.Minute

// ScanAddresses indexes every IP each MAC held within one scan, so that addresses held at
// the same time are not mistaken for a change or a conflict.
type ScanAddresses map[string]map[string]bool

// Add records that mac held ip in this scan.
func (s ScanAddresses) Add(mac, ip string) {
	norm := normalizeMAC(mac)
	if norm == "" || ip == "" {
		return
	}
	if s[norm] == nil {
		s[norm] = make(map[string]bool)
	}
	s[norm][ip] = true
}

func (s ScanAddresses) holds(mac, ip string) bool { return s[normalizeMAC(mac)][ip] }

// movedFrom reports whether mac answered in this scan on other IPv4 addresses but not on ip.
func (s ScanAddresses) movedFrom(mac, ip string) bool {
	held := s[normalizeMAC(mac)]
	if held[ip] {
		return false
	}
	for other := range held {
		if !strings.Contains(other, ":") {
			return true
		}
	}
	return false
}

// Observation describes a single device observation to reconcile into storage.
type Observation struct {
	NetworkID        string
	IP               string
	Family           string // ipv4, ipv6
	Scope            string // on_link, link_local, ula, global
	MAC              string
	MACSource        string // arp, ndp, dhcp, manual (empty => NULL)
	SSDPUDN          string
	Hostname         string
	Vendor           string
	MDNSName         string
	SSDPFriendlyName string
	ONVIFModel       string
	ScanAddresses    ScanAddresses // all addresses seen in the same scan; may be nil
}

// ReconcileOutcome summarizes how an observation mapped to a device UUID.
type ReconcileOutcome struct {
	DeviceID        string
	IsNewDevice     bool
	IsRandomizedMAC bool
	MatchedBy       string // global_mac, ssdp_udn, new_uuid_laa, new_uuid
	MACConflict     bool
	ConflictIP      string
	ConflictMAC     string // MAC of the other device that held ConflictIP
	PreviousIP      string
	IPChanged       bool
}

// IsLocallyAdministeredOrMulticast checks IEEE 802 bits 0 (I/G) and 1 (U/L).
func IsLocallyAdministeredOrMulticast(mac string) bool {
	cleaned := macCleanRe.ReplaceAllString(mac, "")
	if len(cleaned) != 12 {
		return false
	}
	b, err := strconv.ParseUint(cleaned[:2], 16, 8)
	if err != nil {
		return false
	}
	return (b & 0x03) != 0
}

func normalizeMAC(mac string) string {
	cleaned := strings.ToUpper(macCleanRe.ReplaceAllString(mac, ""))
	if len(cleaned) != 12 {
		return ""
	}
	return fmt.Sprintf("%s:%s:%s:%s:%s:%s", cleaned[0:2], cleaned[2:4], cleaned[4:6], cleaned[6:8], cleaned[8:10], cleaned[10:12])
}

// ReconcileObservation applies the locked identity hierarchy:
//  1. Conflict-checked global unicast MAC and SSDP UDN are strong identities.
//  2. mDNS/hostname are supporting metadata only.
//  3. mac_vendor and IP are NEVER sole identity.
//  4. locally_administered MAC always allocates a new UUID with vendor=NULL.
func ReconcileObservation(ctx context.Context, st *storage.Store, obs Observation, now time.Time) (ReconcileOutcome, error) {
	nowStr := now.UTC().Format(time.RFC3339Nano)
	normMAC := normalizeMAC(obs.MAC)
	isLAA := normMAC != "" && IsLocallyAdministeredOrMulticast(normMAC)
	vendor := strings.TrimSpace(obs.Vendor)
	if isLAA {
		vendor = "" // Spec rule: LAA MAC MUST keep vendor null.
	}
	udn := strings.TrimSpace(obs.SSDPUDN)

	tx, err := st.Writer().BeginTx(ctx, nil)
	if err != nil {
		return ReconcileOutcome{}, err
	}
	defer func() { _ = tx.Rollback() }()

	outcome := ReconcileOutcome{IsRandomizedMAC: isLAA}

	// Strong identity 1: conflict-checked global unicast MAC.
	var deviceID string
	var matchedExistingGlobalMAC bool
	if normMAC != "" && !isLAA {
		var existingID string
		err := tx.QueryRowContext(ctx,
			`SELECT device_id FROM devices
			 WHERE network_id = ? AND primary_mac = ? AND mac_is_laa = 0 AND merged_into IS NULL
			 LIMIT 1`,
			obs.NetworkID, normMAC,
		).Scan(&existingID)
		if err == nil {
			deviceID = existingID
			outcome.MatchedBy = "global_mac"
			matchedExistingGlobalMAC = true
		} else if !errors.Is(err, sql.ErrNoRows) {
			return outcome, err
		}
	}

	// Strong identity 1b: stable per-SSID locally administered MAC within the same network_id.
	// Prevents allocating duplicate UUIDs on every scan while preserving vendor=NULL and 7-day purge TTL.
	if deviceID == "" && normMAC != "" && isLAA {
		var existingID string
		err := tx.QueryRowContext(ctx,
			`SELECT device_id FROM devices
			 WHERE network_id = ? AND primary_mac = ? AND mac_is_laa = 1 AND merged_into IS NULL
			 LIMIT 1`,
			obs.NetworkID, normMAC,
		).Scan(&existingID)
		if err == nil {
			deviceID = existingID
			outcome.MatchedBy = "laa_mac"
		} else if !errors.Is(err, sql.ErrNoRows) {
			return outcome, err
		}
	}

	// Strong identity 2: conflict-checked SSDP UDN (if not already matched).
	var upgradePrimaryToGlobal bool
	if deviceID == "" && udn != "" {
		var existingID string
		var existingMAC sql.NullString
		var existingLAA int
		err := tx.QueryRowContext(ctx,
			`SELECT device_id, primary_mac, mac_is_laa FROM devices
			 WHERE network_id = ? AND ssdp_udn = ? AND merged_into IS NULL
			 LIMIT 1`,
			obs.NetworkID, udn,
		).Scan(&existingID, &existingMAC, &existingLAA)
		if err == nil {
			existingIsGlobal := existingMAC.Valid && existingMAC.String != "" && existingLAA == 0
			if existingIsGlobal && normMAC != "" && !strings.EqualFold(existingMAC.String, normMAC) {
				// Existing global-MAC device vs different MAC (global or LAA) claiming same UDN:
				// treat as conflict and allocate a separate UUID without wiping existing vendor.
				outcome.MACConflict = true
			} else {
				deviceID = existingID
				outcome.MatchedBy = "ssdp_udn"
				if normMAC != "" && !isLAA && !existingIsGlobal {
					upgradePrimaryToGlobal = true
				}
			}
		} else if !errors.Is(err, sql.ErrNoRows) {
			return outcome, err
		}
	}
	_ = matchedExistingGlobalMAC

	// Detect IP collision with a DIFFERENT global MAC (same IP != same device).
	if obs.IP != "" && normMAC != "" && !isLAA {
		otherMAC, err := conflictingMAC(ctx, tx, obs, normMAC, deviceID, now)
		if err != nil {
			return outcome, err
		}
		if otherMAC != "" {
			outcome.MACConflict = true
			outcome.ConflictIP = obs.IP
			outcome.ConflictMAC = otherMAC
		}
	}

	isPrimary := true
	if deviceID == "" {
		deviceID = uuid.NewString()
		outcome.IsNewDevice = true
		if isLAA {
			outcome.MatchedBy = "new_uuid_laa"
		} else {
			outcome.MatchedBy = "new_uuid"
		}
		_, err = tx.ExecContext(ctx, `
			INSERT INTO devices (
				device_id, network_id, trust_state, status, missed_scans,
				primary_mac, mac_is_laa, ssdp_udn, hostname, vendor,
				mdns_name, ssdp_friendly_name, onvif_model, first_seen_at, last_seen_at
			) VALUES (?, ?, 'unknown', 'online', 0, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
			deviceID, obs.NetworkID,
			nullIfEmpty(normMAC), boolToInt(isLAA), nullIfEmpty(udn),
			nullIfEmpty(obs.Hostname), nullIfEmpty(vendor),
			nullIfEmpty(obs.MDNSName), nullIfEmpty(obs.SSDPFriendlyName), nullIfEmpty(obs.ONVIFModel),
			nowStr, nowStr,
		)
		if err != nil {
			return outcome, fmt.Errorf("insert device: %w", err)
		}
	} else {
		// Check if strong identity moved to a new primary IP.
		var prevIP sql.NullString
		_ = tx.QueryRowContext(ctx,
			"SELECT ip FROM device_addresses WHERE device_id = ? AND is_primary = 1 AND family = ? LIMIT 1",
			deviceID, obs.Family,
		).Scan(&prevIP)
		if prevIP.Valid && prevIP.String != "" && obs.IP != "" && prevIP.String != obs.IP {
			switch {
			case obs.ScanAddresses.holds(normMAC, prevIP.String):
				isPrimary = false // Both addresses are in use: an extra address, not a change.
			case obs.Family == "ipv6" && addressKnown(ctx, tx, deviceID, obs.IP):
				// The neighbor table lists only recently used IPv6 addresses, so switching
				// between known ones is normal.
			default:
				outcome.PreviousIP = prevIP.String
				outcome.IPChanged = true
			}
		}

		// status/missed_scans are left to monitor.ProcessScopedScanPresence, which needs the
		// previous status to report a returning device as device_joined.
		_, err = tx.ExecContext(ctx, `
			UPDATE devices
			SET last_seen_at = ?,
			    primary_mac = CASE WHEN ? = 1 THEN ? ELSE primary_mac END,
			    mac_is_laa = CASE WHEN ? = 1 THEN 0 ELSE mac_is_laa END,
			    hostname = COALESCE(?, hostname),
			    vendor = CASE WHEN ? = 1 THEN NULL ELSE COALESCE(NULLIF(?, ''), vendor) END,
			    mdns_name = COALESCE(?, mdns_name),
			    ssdp_friendly_name = COALESCE(?, ssdp_friendly_name),
			    onvif_model = COALESCE(?, onvif_model),
			    ssdp_udn = COALESCE(?, ssdp_udn)
			WHERE device_id = ?`,
			nowStr,
			boolToInt(upgradePrimaryToGlobal), nullIfEmpty(normMAC),
			boolToInt(upgradePrimaryToGlobal),
			nullIfEmpty(obs.Hostname), boolToInt(isLAA), strings.TrimSpace(vendor),
			nullIfEmpty(obs.MDNSName), nullIfEmpty(obs.SSDPFriendlyName),
			nullIfEmpty(obs.ONVIFModel), nullIfEmpty(udn),
			deviceID,
		)
		if err != nil {
			return outcome, fmt.Errorf("update device: %w", err)
		}
	}

	if obs.IP != "" {
		if isPrimary {
			if _, err := tx.ExecContext(ctx,
				"UPDATE device_addresses SET is_primary = 0 WHERE device_id = ? AND family = ?",
				deviceID, obs.Family,
			); err != nil {
				return outcome, fmt.Errorf("demote previous address: %w", err)
			}
		}
		var macSrc *string
		if s := strings.TrimSpace(obs.MACSource); s != "" {
			macSrc = &s
		}
		_, err = tx.ExecContext(ctx, `
			INSERT INTO device_addresses (device_id, ip, family, scope, mac, mac_source, is_primary, last_seen_at)
			VALUES (?, ?, ?, ?, ?, ?, ?, ?)
			ON CONFLICT(device_id, ip) DO UPDATE SET
				mac = COALESCE(excluded.mac, device_addresses.mac),
				mac_source = COALESCE(excluded.mac_source, device_addresses.mac_source),
				is_primary = excluded.is_primary,
				last_seen_at = excluded.last_seen_at`,
			deviceID, obs.IP, obs.Family, obs.Scope, nullIfEmpty(normMAC), macSrc, boolToInt(isPrimary), nowStr,
		)
		if err != nil {
			return outcome, fmt.Errorf("upsert device_address: %w", err)
		}
	}

	if err := tx.Commit(); err != nil {
		return outcome, err
	}
	outcome.DeviceID = deviceID
	return outcome, nil
}

// conflictingMAC returns the MAC of another device that still held obs.IP when it was last
// seen, recently enough that this is a conflict and not a lease that moved on. It returns ""
// when there is none, or when the user labeled either device as a proxy ARP / extender:
// those answer for the addresses of other devices by design.
func conflictingMAC(ctx context.Context, tx *sql.Tx, obs Observation, normMAC, deviceID string, now time.Time) (string, error) {
	// da.last_seen_at = d.last_seen_at: the IP was among the device's latest addresses.
	rows, err := tx.QueryContext(ctx,
		`SELECT d.device_id, d.primary_mac, da.last_seen_at
		 FROM device_addresses da
		 JOIN devices d ON d.device_id = da.device_id
		 WHERE d.network_id = ? AND da.ip = ? AND d.merged_into IS NULL
		   AND d.primary_mac IS NOT NULL AND d.primary_mac != ?
		   AND da.last_seen_at = d.last_seen_at
		   AND d.proxy_arp_label = 0
		   AND NOT EXISTS (SELECT 1 FROM devices c WHERE c.device_id = ? AND c.proxy_arp_label = 1)
		 ORDER BY da.id`,
		obs.NetworkID, obs.IP, normMAC, deviceID,
	)
	if err != nil {
		return "", err
	}
	defer func() { _ = rows.Close() }()
	conflict := ""
	for rows.Next() {
		var otherID, otherMAC, seenStr string
		if err := rows.Scan(&otherID, &otherMAC, &seenStr); err != nil {
			return "", err
		}
		seenAt, err := time.Parse(time.RFC3339Nano, seenStr)
		if err != nil || otherID == deviceID || now.Sub(seenAt) > macConflictWindow {
			continue
		}
		if conflict == "" && !obs.ScanAddresses.movedFrom(otherMAC, obs.IP) {
			conflict = otherMAC
		}
	}
	return conflict, rows.Err()
}

func addressKnown(ctx context.Context, tx *sql.Tx, deviceID, ip string) bool {
	var one int
	return tx.QueryRowContext(ctx,
		"SELECT 1 FROM device_addresses WHERE device_id = ? AND ip = ?", deviceID, ip,
	).Scan(&one) == nil
}

// MergeDevices performs an irreversible merge inside one SQLite transaction.
// All existing tombstones referencing sourceID are flattened directly to the root targetID
// (e.g. A->B then B->C leaves A->C and B->C with zero chains).
func MergeDevices(ctx context.Context, st *storage.Store, sourceID, targetID string) (string, error) {
	sourceID = strings.TrimSpace(sourceID)
	targetID = strings.TrimSpace(targetID)
	if sourceID == "" || targetID == "" {
		return "", ErrDeviceNotFound
	}
	if sourceID == targetID {
		return "", ErrSelfMerge
	}

	tx, err := st.Writer().BeginTx(ctx, nil)
	if err != nil {
		return "", err
	}
	defer func() { _ = tx.Rollback() }()

	// Verify source exists, is not already merged, and read metadata for carry-over.
	var (
		srcMerged     sql.NullString
		srcNetworkID  string
		srcCustomName sql.NullString
		srcTrustState string
		srcAlertsMute int
		srcProxyARP   int
	)
	if err := tx.QueryRowContext(ctx,
		"SELECT merged_into, network_id, custom_name, trust_state, alerts_muted, proxy_arp_label FROM devices WHERE device_id = ?",
		sourceID,
	).Scan(&srcMerged, &srcNetworkID, &srcCustomName, &srcTrustState, &srcAlertsMute, &srcProxyARP); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return "", fmt.Errorf("%w: source=%s", ErrDeviceNotFound, sourceID)
		}
		return "", err
	}
	if srcMerged.Valid && srcMerged.String != "" {
		return "", fmt.Errorf("%w: source=%s merged_into=%s", ErrAlreadyMerged, sourceID, srcMerged.String)
	}

	// Verify target exists and resolve to root UUID if target itself was merged.
	rootTargetID := targetID
	var tgtNetworkID string
	for depth := 0; depth < 16; depth++ {
		var tgtMerged sql.NullString
		if err := tx.QueryRowContext(ctx,
			"SELECT merged_into, network_id FROM devices WHERE device_id = ?",
			rootTargetID,
		).Scan(&tgtMerged, &tgtNetworkID); err != nil {
			if errors.Is(err, sql.ErrNoRows) {
				return "", fmt.Errorf("%w: target=%s", ErrDeviceNotFound, rootTargetID)
			}
			return "", err
		}
		if !tgtMerged.Valid || tgtMerged.String == "" {
			break
		}
		rootTargetID = tgtMerged.String
	}
	if rootTargetID == sourceID {
		return "", ErrSelfMerge
	}
	if srcNetworkID != tgtNetworkID {
		return "", fmt.Errorf("%w: source_net=%s target_net=%s", ErrCrossNetworkMerge, srcNetworkID, tgtNetworkID)
	}

	// Carry over custom_name, trust_state (when target is unknown), alerts_muted and proxy_arp_label to root target.
	if _, err := tx.ExecContext(ctx, `
		UPDATE devices
		SET custom_name = COALESCE(NULLIF(custom_name, ''), ?),
		    trust_state = CASE WHEN trust_state = 'unknown' AND ? IN ('known', 'ignored') THEN ? ELSE trust_state END,
		    alerts_muted = CASE WHEN alerts_muted = 1 OR ? = 1 THEN 1 ELSE 0 END,
		    proxy_arp_label = CASE WHEN proxy_arp_label = 1 OR ? = 1 THEN 1 ELSE 0 END
		WHERE device_id = ?`,
		srcCustomName, srcTrustState, srcTrustState, srcAlertsMute, srcProxyARP, rootTargetID,
	); err != nil {
		return "", err
	}

	// Move addresses and observations from source (and any children pointing to source) to root target.
	if _, err := tx.ExecContext(ctx,
		`INSERT OR IGNORE INTO device_addresses (device_id, ip, family, scope, mac, mac_source, is_primary, last_seen_at)
		 SELECT ?, ip, family, scope, mac, mac_source, 0, last_seen_at
		 FROM device_addresses WHERE device_id = ?`,
		rootTargetID, sourceID,
	); err != nil {
		return "", err
	}
	if _, err := tx.ExecContext(ctx, "DELETE FROM device_addresses WHERE device_id = ?", sourceID); err != nil {
		return "", err
	}
	// Ensure root target keeps at least one is_primary = 1 address if it holds any addresses.
	var primaryCnt int
	if err := tx.QueryRowContext(ctx,
		"SELECT COUNT(*) FROM device_addresses WHERE device_id = ? AND is_primary = 1",
		rootTargetID,
	).Scan(&primaryCnt); err == nil && primaryCnt == 0 {
		_, _ = tx.ExecContext(ctx, `
			UPDATE device_addresses SET is_primary = 1
			WHERE id = (
				SELECT id FROM device_addresses WHERE device_id = ? ORDER BY last_seen_at DESC, id DESC LIMIT 1
			)`, rootTargetID)
	}
	if _, err := tx.ExecContext(ctx,
		"UPDATE device_observations SET device_id = ? WHERE device_id = ?",
		rootTargetID, sourceID,
	); err != nil {
		return "", err
	}
	if _, err := tx.ExecContext(ctx,
		"UPDATE events SET device_id = ? WHERE device_id = ?",
		rootTargetID, sourceID,
	); err != nil {
		return "", err
	}
	if _, err := tx.ExecContext(ctx,
		"UPDATE camera_findings SET device_id = ? WHERE device_id = ?",
		rootTargetID, sourceID,
	); err != nil {
		return "", err
	}

	// Flatten ALL tombstones pointing to sourceID directly to rootTargetID (no chain!).
	if _, err := tx.ExecContext(ctx,
		"UPDATE devices SET merged_into = ? WHERE device_id = ? OR merged_into = ?",
		rootTargetID, sourceID, sourceID,
	); err != nil {
		return "", err
	}

	if err := tx.Commit(); err != nil {
		return "", err
	}
	return rootTargetID, nil
}
