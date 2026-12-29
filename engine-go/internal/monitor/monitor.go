package monitor

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/google/uuid"

	"netpulse/engine/internal/api/generated"
	"netpulse/engine/internal/storage"
)

const (
	// OfflineMissedScanThreshold requires 3 consecutive missed scans (stale -> offline).
	OfflineMissedScanThreshold = 3
	// BulkFlapDropRatio triggers monitor_suspended when >30% of online devices drop at once.
	BulkFlapDropRatio = 0.30
	// DefaultSuppressionWindow suppresses duplicate non-critical events sharing a dedup_key.
	DefaultSuppressionWindow = 5 * time.Minute
)

// ErrCursorGap is returned when the oldest retained event seq > requested cursor + 1.
var ErrCursorGap = errors.New("event cursor gap: oldest retained seq exceeds cursor + 1")

// EventInput describes a candidate event to record atomically.
type EventInput struct {
	NetworkID      string
	DeviceID       *string
	FingerprintKey string
	DedupKey       string
	EventType      generated.EventType
	Severity       generated.EventSeverity
	Summary        string
	Details        map[string]any
	ObservedAt     time.Time
}

// Engine manages hysteresis, bulk-flap suppression, dedup suppression, and atomic seq events.
type Engine struct {
	store             *storage.Store
	suppressionWindow time.Duration
}

// New creates a monitor Engine backed by the given Store.
func New(st *storage.Store) *Engine {
	return &Engine{
		store:             st,
		suppressionWindow: DefaultSuppressionWindow,
	}
}

// AppendEvent inserts an event atomically inside a transaction and assigns a monotonic seq.
// Non-critical events with an identical dedup_key emitted within the 5-minute window
// are suppressed; critical events are STRICTLY exempt from that window.
// Events about a device whose alerts the user muted are never recorded.
// Returns (event, true, nil) when persisted or (zero, false, nil) when suppressed.
func (e *Engine) AppendEvent(ctx context.Context, in EventInput) (generated.EventEnvelope, bool, error) {
	if in.ObservedAt.IsZero() {
		in.ObservedAt = time.Now().UTC()
	}
	if in.Details == nil {
		in.Details = map[string]any{}
	}
	nowStr := in.ObservedAt.UTC().Format(time.RFC3339Nano)

	tx, err := e.store.Writer().BeginTx(ctx, nil)
	if err != nil {
		return generated.EventEnvelope{}, false, err
	}
	defer func() { _ = tx.Rollback() }()

	if in.DeviceID != nil {
		var muted bool
		err := tx.QueryRowContext(ctx, "SELECT alerts_muted FROM devices WHERE device_id = ?", *in.DeviceID).Scan(&muted)
		if err != nil && !errors.Is(err, sql.ErrNoRows) {
			return generated.EventEnvelope{}, false, err
		}
		if muted {
			return generated.EventEnvelope{}, false, nil
		}
	}

	// Critical events MUST bypass the 5-minute suppression window.
	if in.Severity != generated.Critical && in.DedupKey != "" {
		cutoff := in.ObservedAt.UTC().Add(-e.suppressionWindow).Format(time.RFC3339Nano)
		var existingSeq int64
		err := tx.QueryRowContext(ctx,
			`SELECT seq FROM events
			 WHERE dedup_key = ? AND event_type = ? AND observed_at >= ?
			 ORDER BY seq DESC LIMIT 1`,
			in.DedupKey, string(in.EventType), cutoff,
		).Scan(&existingSeq)
		if err == nil {
			return generated.EventEnvelope{}, false, nil
		}
		if !errors.Is(err, sql.ErrNoRows) {
			return generated.EventEnvelope{}, false, err
		}
	}

	detailsBytes, err := json.Marshal(in.Details)
	if err != nil {
		return generated.EventEnvelope{}, false, err
	}
	evID := uuid.New()
	var fpPtr *string
	if strings.TrimSpace(in.FingerprintKey) != "" {
		fp := strings.TrimSpace(in.FingerprintKey)
		fpPtr = &fp
	}

	res, err := tx.ExecContext(ctx,
		`INSERT INTO events (event_id, dedup_key, network_id, device_id, fingerprint_key, event_type, severity, summary, details_json, observed_at)
		 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		evID.String(), in.DedupKey, in.NetworkID, in.DeviceID, fpPtr,
		string(in.EventType), string(in.Severity), in.Summary, string(detailsBytes), nowStr,
	)
	if err != nil {
		return generated.EventEnvelope{}, false, err
	}
	seq, err := res.LastInsertId()
	if err != nil {
		return generated.EventEnvelope{}, false, err
	}
	if err := tx.Commit(); err != nil {
		return generated.EventEnvelope{}, false, err
	}

	var devUUID *uuid.UUID
	if in.DeviceID != nil && *in.DeviceID != "" {
		if parsed, err := uuid.Parse(*in.DeviceID); err == nil {
			devUUID = &parsed
		}
	}
	return generated.EventEnvelope{
		EventId:    evID,
		Seq:        seq,
		DedupKey:   in.DedupKey,
		NetworkId:  in.NetworkID,
		DeviceId:   devUUID,
		EventType:  in.EventType,
		Severity:   in.Severity,
		Summary:    in.Summary,
		Details:    in.Details,
		ObservedAt: in.ObservedAt.UTC(),
	}, true, nil
}

// ProcessScanPresence updates online/stale/offline state with 3-scan hysteresis
// and bulk-flap suppression (>30% simultaneous drop or interface down/wake),
// treating every device that was not seen as verifiably missing.
func (e *Engine) ProcessScanPresence(ctx context.Context, networkID string, seenDeviceIDs map[string]bool, interfaceDownOrWake bool, now time.Time) ([]generated.EventEnvelope, error) {
	return e.ProcessScopedScanPresence(ctx, networkID, seenDeviceIDs, nil, interfaceDownOrWake, now)
}

// ProcessScopedScanPresence is ProcessScanPresence for scans that did not check the
// whole network: devices in unverifiedDeviceIDs were neither seen nor probed, so their
// absence proves nothing and their state is left untouched.
//
// Bulk-flap suppression covers the round in which the drop happens. The missed-scan
// counter still advances, so devices that stay away reach offline after 3 rounds
// instead of being reported online forever.
func (e *Engine) ProcessScopedScanPresence(ctx context.Context, networkID string, seenDeviceIDs, unverifiedDeviceIDs map[string]bool, interfaceDownOrWake bool, now time.Time) ([]generated.EventEnvelope, error) {
	if interfaceDownOrWake {
		ev, ok, err := e.AppendEvent(ctx, EventInput{
			NetworkID:  networkID,
			DedupKey:   fmt.Sprintf("%s:monitor_suspended", networkID),
			EventType:  generated.MonitorSuspended,
			Severity:   generated.Info,
			Summary:    "Monitor suspended due to interface down or system wake event",
			Details:    map[string]any{"reason": "interface_down_or_wake"},
			ObservedAt: now,
		})
		if err != nil || !ok {
			return nil, err
		}
		return []generated.EventEnvelope{ev}, nil
	}

	type devRow struct {
		id     string
		status string
		missed int
	}
	rows, err := e.store.Reader().QueryContext(ctx,
		`SELECT device_id, status, missed_scans FROM devices
		 WHERE network_id = ? AND merged_into IS NULL`,
		networkID,
	)
	if err != nil {
		return nil, err
	}
	var all []devRow
	onlineCount := 0
	droppedCount := 0 // online devices missing for the first time in this round
	seenCount := 0
	for rows.Next() {
		var r devRow
		if err := rows.Scan(&r.id, &r.status, &r.missed); err != nil {
			_ = rows.Close()
			return nil, err
		}
		seen := seenDeviceIDs[r.id]
		if !seen && unverifiedDeviceIDs[r.id] {
			continue
		}
		all = append(all, r)
		if seen {
			seenCount++
		}
		if r.status == "online" {
			onlineCount++
			if !seen && r.missed == 0 {
				droppedCount++
			}
		}
	}
	_ = rows.Close()
	if err := rows.Err(); err != nil {
		return nil, err
	}

	var emitted []generated.EventEnvelope

	// Bulk-flap guard: if >30% of online devices vanish in one scan, emit monitor_suspended only.
	bulkFlap := onlineCount > 0 && float64(droppedCount)/float64(onlineCount) > BulkFlapDropRatio
	if bulkFlap {
		ev, ok, err := e.AppendEvent(ctx, EventInput{
			NetworkID:  networkID,
			DedupKey:   fmt.Sprintf("%s:monitor_suspended:bulk_flap", networkID),
			EventType:  generated.MonitorSuspended,
			Severity:   generated.Warning,
			Summary:    "Bulk drop exceeded 30% threshold; device_left storm suppressed",
			Details:    map[string]any{"online_before": onlineCount, "dropped": droppedCount},
			ObservedAt: now,
		})
		if err != nil {
			return nil, err
		}
		if ok {
			emitted = append(emitted, ev)
		}
	}
	// Nothing at all answered: this PC most likely lost the network, so no device is judged.
	if seenCount == 0 {
		return emitted, nil
	}

	nowStr := now.UTC().Format(time.RFC3339Nano)
	for _, r := range all {
		id := r.id
		if seenDeviceIDs[r.id] {
			if _, err := e.store.Writer().ExecContext(ctx,
				"UPDATE devices SET status = 'online', missed_scans = 0, last_seen_at = ? WHERE device_id = ?",
				nowStr, r.id,
			); err != nil {
				return emitted, err
			}
			if r.status == "offline" || r.status == "unknown" {
				ev, ok, err := e.AppendEvent(ctx, EventInput{
					NetworkID:  networkID,
					DeviceID:   &id,
					DedupKey:   fmt.Sprintf("%s:device_joined:%s:%d", networkID, r.id, now.UnixNano()),
					EventType:  generated.DeviceJoined,
					Severity:   generated.Info,
					Summary:    "Device verified online",
					Details:    map[string]any{"previous_status": r.status},
					ObservedAt: now,
				})
				if err != nil {
					return emitted, err
				}
				if ok {
					emitted = append(emitted, ev)
				}
			}
			continue
		}

		// Not seen in this round: advance hysteresis counter.
		if r.status == "offline" {
			continue
		}
		nextMissed := r.missed + 1
		nextStatus := "stale"
		if bulkFlap {
			nextStatus = r.status // Count the miss, but announce nothing in the drop round itself.
		} else if nextMissed >= OfflineMissedScanThreshold {
			nextStatus = "offline"
		}
		if _, err := e.store.Writer().ExecContext(ctx,
			"UPDATE devices SET status = ?, missed_scans = ? WHERE device_id = ?",
			nextStatus, nextMissed, r.id,
		); err != nil {
			return emitted, err
		}
		if nextStatus == "offline" {
			ev, ok, err := e.AppendEvent(ctx, EventInput{
				NetworkID:  networkID,
				DeviceID:   &id,
				DedupKey:   fmt.Sprintf("%s:device_left:%s:%d", networkID, r.id, now.UnixNano()),
				EventType:  generated.DeviceLeft,
				Severity:   generated.Info,
				Summary:    "Device unverified for 3 consecutive scans; marked offline",
				Details:    map[string]any{"missed_scans": nextMissed},
				ObservedAt: now,
			})
			if err != nil {
				return emitted, err
			}
			if ok {
				emitted = append(emitted, ev)
			}
		}
	}
	return emitted, nil
}

// EmitNetworkReconnected records a single network_reconnected event.
func (e *Engine) EmitNetworkReconnected(ctx context.Context, networkID string, now time.Time) (generated.EventEnvelope, bool, error) {
	return e.AppendEvent(ctx, EventInput{
		NetworkID:  networkID,
		DedupKey:   fmt.Sprintf("%s:network_reconnected", networkID),
		EventType:  generated.NetworkReconnected,
		Severity:   generated.Info,
		Summary:    "Network monitoring resumed",
		Details:    map[string]any{},
		ObservedAt: now,
	})
}

// EmitGatewayMACChanged enforces the spec ceiling: when identity_confidence == "low",
// severity MUST remain warning (never critical alone).
func (e *Engine) EmitGatewayMACChanged(ctx context.Context, networkID, identityConfidence, oldMAC, newMAC string, now time.Time) (generated.EventEnvelope, bool, error) {
	sev := generated.Warning
	details := map[string]any{
		"old_mac":             oldMAC,
		"new_mac":             newMAC,
		"identity_confidence": identityConfidence,
	}
	if identityConfidence == "low" {
		details["prompt"] = "New network or router replaced?"
	}
	return e.AppendEvent(ctx, EventInput{
		NetworkID:  networkID,
		DedupKey:   fmt.Sprintf("%s:gateway_mac_changed:%s", networkID, newMAC),
		EventType:  generated.GatewayMacChanged,
		Severity:   sev,
		Summary:    "Gateway MAC changed relative to approved baseline",
		Details:    details,
		ObservedAt: now,
	})
}

// EmitMACConflict emits a critical event (exempt from 5-min suppression) unless
// suppressed explicitly for a known proxy ARP / extender device.
func (e *Engine) EmitMACConflict(ctx context.Context, networkID, deviceID, ip, macA, macB string, proxyARPLabel, userSuppressed bool, now time.Time) (generated.EventEnvelope, bool, error) {
	if userSuppressed {
		return generated.EventEnvelope{}, false, nil
	}
	var devPtr *string
	if deviceID != "" {
		d := deviceID
		devPtr = &d
	}
	return e.AppendEvent(ctx, EventInput{
		NetworkID:  networkID,
		DeviceID:   devPtr,
		DedupKey:   fmt.Sprintf("%s:mac_conflict:%s", networkID, ip),
		EventType:  generated.MacConflict,
		Severity:   generated.Critical,
		Summary:    "Conflicting MAC addresses observed for IP",
		Details: map[string]any{
			"ip":              ip,
			"mac_a":           macA,
			"mac_b":           macB,
			"proxy_arp_label": proxyARPLabel,
		},
		ObservedAt: now,
	})
}

// EmitNewUnknownDevice emits new_unknown_device ONLY for trust_state == "unknown",
// tagging randomized MACs so UI can group/mute them separately.
func (e *Engine) EmitNewUnknownDevice(ctx context.Context, networkID, deviceID, trustState string, isRandomizedMAC, muteRandomized bool, now time.Time) (generated.EventEnvelope, bool, error) {
	return e.EmitNewUnknownDeviceDetails(ctx, networkID, deviceID, trustState, "", "", "", isRandomizedMAC, muteRandomized, now)
}

// EmitNewUnknownDeviceDetails emits new_unknown_device with optional IP/MAC/vendor
// metadata in Details so the Event Center can distinguish devices cleanly.
func (e *Engine) EmitNewUnknownDeviceDetails(ctx context.Context, networkID, deviceID, trustState, ip, mac, vendor string, isRandomizedMAC, muteRandomized bool, now time.Time) (generated.EventEnvelope, bool, error) {
	if trustState != "unknown" {
		return generated.EventEnvelope{}, false, nil
	}
	if isRandomizedMAC && muteRandomized {
		return generated.EventEnvelope{}, false, nil
	}
	details := map[string]any{"randomized_mac": isRandomizedMAC}
	if ip != "" {
		details["ip"] = ip
	}
	if mac != "" {
		details["mac"] = mac
	}
	if vendor != "" {
		details["vendor"] = vendor
	}
	d := deviceID
	return e.AppendEvent(ctx, EventInput{
		NetworkID:  networkID,
		DeviceID:   &d,
		DedupKey:   fmt.Sprintf("%s:new_unknown_device:%s", networkID, deviceID),
		EventType:  generated.NewUnknownDevice,
		Severity:   generated.Warning,
		Summary:    "New unknown device observed on LAN",
		Details:    details,
		ObservedAt: now,
	})
}

// MuteFingerprint stores a local suppression key for findings without device_id (Mod A).
func (e *Engine) MuteFingerprint(ctx context.Context, fingerprintKey, reason string, now time.Time) error {
	_, err := e.store.Writer().ExecContext(ctx,
		`INSERT INTO muted_fingerprints (fingerprint_key, muted_at, reason)
		 VALUES (?, ?, ?)
		 ON CONFLICT(fingerprint_key) DO UPDATE SET muted_at = excluded.muted_at, reason = excluded.reason`,
		fingerprintKey, now.UTC().Format(time.RFC3339Nano), reason,
	)
	return err
}

// EmitCameraDetected applies the spec alarm policy:
//   - Only emits warning when trust_state == "unknown".
//   - Never emits when trust_state is "known" or "ignored".
//   - When deviceID is empty/nil, honors muted_fingerprints[fingerprintKey].
func (e *Engine) EmitCameraDetected(ctx context.Context, networkID, deviceID, trustState, fingerprintKey, riskLevel string, now time.Time) (generated.EventEnvelope, bool, error) {
	if trustState != "unknown" {
		return generated.EventEnvelope{}, false, nil
	}
	if deviceID == "" && fingerprintKey != "" {
		var existing string
		err := e.store.Reader().QueryRowContext(ctx,
			"SELECT fingerprint_key FROM muted_fingerprints WHERE fingerprint_key = ?",
			fingerprintKey,
		).Scan(&existing)
		if err == nil {
			return generated.EventEnvelope{}, false, nil
		}
		if !errors.Is(err, sql.ErrNoRows) {
			return generated.EventEnvelope{}, false, err
		}
	}
	var devPtr *string
	dedupTarget := fingerprintKey
	if deviceID != "" {
		d := deviceID
		devPtr = &d
		dedupTarget = deviceID
	}
	return e.AppendEvent(ctx, EventInput{
		NetworkID:      networkID,
		DeviceID:       devPtr,
		FingerprintKey: fingerprintKey,
		DedupKey:       fmt.Sprintf("%s:camera_device_detected:%s", networkID, dedupTarget),
		EventType:      generated.CameraDeviceDetected,
		Severity:       generated.Warning,
		Summary:        "Network camera evidence observed on LAN",
		Details: map[string]any{
			"risk_level":            riskLevel,
			"source_layer":          "lan",
			"calibrated_confidence": nil,
		},
		ObservedAt: now,
	})
}

// ListEventsSince returns ordered events with seq > cursor.
// Returns ErrCursorGap when oldest retained seq > cursor + 1.
func (e *Engine) ListEventsSince(ctx context.Context, cursor int64, limit int) (oldestSeq, latestSeq int64, events []generated.EventEnvelope, err error) {
	if limit <= 0 || limit > 500 {
		limit = 100
	}
	var minS, maxS sql.NullInt64
	if err = e.store.Reader().QueryRowContext(ctx, "SELECT MIN(seq), MAX(seq) FROM events").Scan(&minS, &maxS); err != nil {
		return 0, 0, nil, err
	}
	if !minS.Valid || !maxS.Valid {
		return 0, 0, []generated.EventEnvelope{}, nil
	}
	oldestSeq = minS.Int64
	latestSeq = maxS.Int64
	if oldestSeq > cursor+1 {
		return oldestSeq, latestSeq, nil, ErrCursorGap
	}

	rows, err := e.store.Reader().QueryContext(ctx,
		`SELECT seq, event_id, dedup_key, network_id, device_id, event_type, severity, summary, details_json, observed_at
		 FROM events WHERE seq > ? ORDER BY seq ASC LIMIT ?`,
		cursor, limit,
	)
	if err != nil {
		return oldestSeq, latestSeq, nil, err
	}
	defer func() { _ = rows.Close() }()

	events = make([]generated.EventEnvelope, 0)
	for rows.Next() {
		var (
			seq         int64
			evIDStr     string
			dedupKey    string
			networkID   string
			devIDNull   sql.NullString
			evType      string
			sev         string
			summary     string
			detailsJSON string
			obsStr      string
		)
		if err := rows.Scan(&seq, &evIDStr, &dedupKey, &networkID, &devIDNull, &evType, &sev, &summary, &detailsJSON, &obsStr); err != nil {
			return oldestSeq, latestSeq, nil, err
		}
		evID, _ := uuid.Parse(evIDStr)
		var devUUID *uuid.UUID
		if devIDNull.Valid && devIDNull.String != "" {
			if p, pErr := uuid.Parse(devIDNull.String); pErr == nil {
				devUUID = &p
			}
		}
		details := map[string]any{}
		_ = json.Unmarshal([]byte(detailsJSON), &details)
		obsAt, _ := time.Parse(time.RFC3339Nano, obsStr)
		events = append(events, generated.EventEnvelope{
			EventId:    evID,
			Seq:        seq,
			DedupKey:   dedupKey,
			NetworkId:  networkID,
			DeviceId:   devUUID,
			EventType:  generated.EventType(evType),
			Severity:   generated.EventSeverity(sev),
			Summary:    summary,
			Details:    details,
			ObservedAt: obsAt.UTC(),
		})
	}
	return oldestSeq, latestSeq, events, rows.Err()
}
