package storage

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"strings"
)

var (
	// ErrDeviceNotFound indicates no device row matched the requested UUID.
	ErrDeviceNotFound = errors.New("device not found")
	// ErrNetworkNotFound indicates no network_profiles row matched the requested network_id.
	ErrNetworkNotFound = errors.New("network profile not found")
)

// DevicePatch represents a partial mutable update for PATCH /devices/{device_id}.
type DevicePatch struct {
	HasCustomName bool
	CustomName    *string
	TrustState    *string
	AlertsMuted   *bool
	ProxyARPLabel *bool
}

// UpdateDevice partially updates mutable device metadata inside a transaction.
func (s *Store) UpdateDevice(ctx context.Context, deviceID string, patch DevicePatch) error {
	deviceID = strings.TrimSpace(deviceID)
	if deviceID == "" {
		return ErrDeviceNotFound
	}
	tx, err := s.writer.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	var exists string
	if err := tx.QueryRowContext(ctx, "SELECT device_id FROM devices WHERE device_id = ?", deviceID).Scan(&exists); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return ErrDeviceNotFound
		}
		return err
	}

	sets := make([]string, 0, 4)
	args := make([]any, 0, 5)
	if patch.HasCustomName {
		sets = append(sets, "custom_name = ?")
		if patch.CustomName == nil || strings.TrimSpace(*patch.CustomName) == "" {
			args = append(args, nil)
		} else {
			args = append(args, strings.TrimSpace(*patch.CustomName))
		}
	}
	if patch.TrustState != nil {
		sets = append(sets, "trust_state = ?")
		args = append(args, *patch.TrustState)
	}
	if patch.AlertsMuted != nil {
		v := 0
		if *patch.AlertsMuted {
			v = 1
		}
		sets = append(sets, "alerts_muted = ?")
		args = append(args, v)
	}
	if patch.ProxyARPLabel != nil {
		v := 0
		if *patch.ProxyARPLabel {
			v = 1
		}
		sets = append(sets, "proxy_arp_label = ?")
		args = append(args, v)
	}

	if len(sets) > 0 {
		args = append(args, deviceID)
		q := fmt.Sprintf("UPDATE devices SET %s WHERE device_id = ?", strings.Join(sets, ", "))
		if _, err := tx.ExecContext(ctx, q, args...); err != nil {
			return err
		}
	}
	return tx.Commit()
}

// ApproveGatewayBaseline updates approved_gateway_mac_baseline for an existing profile.
func (s *Store) ApproveGatewayBaseline(ctx context.Context, networkID, normalizedMAC string) error {
	networkID = strings.TrimSpace(networkID)
	if networkID == "" {
		return ErrNetworkNotFound
	}
	res, err := s.writer.ExecContext(ctx,
		"UPDATE network_profiles SET approved_gateway_mac_baseline = ? WHERE network_id = ?",
		strings.ToUpper(strings.TrimSpace(normalizedMAC)), networkID,
	)
	if err != nil {
		return err
	}
	affected, err := res.RowsAffected()
	if err != nil {
		return err
	}
	if affected == 0 {
		return ErrNetworkNotFound
	}
	return nil
}
