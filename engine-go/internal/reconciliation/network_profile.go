package reconciliation

import (
	"context"
	"crypto/sha256"
	"database/sql"
	"encoding/hex"
	"errors"
	"fmt"
	"strings"
	"time"

	"netpulse/engine/internal/storage"
)

// NetworkInput holds deterministic inputs used to derive or match a NetworkProfile.
type NetworkInput struct {
	ConnectionType          string // wifi, ethernet, unknown
	WifiSSIDAccess          string // granted, denied, not_required
	SSIDHMAC                string
	InterfaceGUID           string
	NLMNetworkGUID          string
	DNSSuffix               string
	Subnet                  string
	GatewayIP               string
	GatewayIPv6             string
	CurrentGatewayMAC       string
	UserConfirmedNewNetwork bool
}

// NetworkMatchResult reports the resolved profile plus gateway-change / low-confidence signals.
type NetworkMatchResult struct {
	NetworkID                string
	IdentityConfidence       string // high, low
	IsNewProfile             bool
	GatewayMACChanged        bool
	LowConfidenceDisambiguat bool // true when identity_confidence == "low" and gateway MAC shifted
	BaselineGatewayMAC       string
	CurrentGatewayMAC        string
}

// DeriveNetworkID computes the deterministic network_id and identity_confidence (no scoring).
func DeriveNetworkID(in NetworkInput) (networkID string, confidence string) {
	conn := strings.ToLower(strings.TrimSpace(in.ConnectionType))
	access := strings.ToLower(strings.TrimSpace(in.WifiSSIDAccess))
	subnet := strings.TrimSpace(in.Subnet)
	gw := strings.TrimSpace(in.GatewayIP)
	guid := strings.ToLower(strings.TrimSpace(in.InterfaceGUID))
	nlm := strings.ToLower(strings.TrimSpace(in.NLMNetworkGUID))
	ssid := strings.TrimSpace(in.SSIDHMAC)
	gwMAC := strings.ToUpper(strings.TrimSpace(in.CurrentGatewayMAC))

	var keyParts []string
	switch {
	case conn == "wifi" && access == "granted" && ssid != "":
		keyParts = []string{"wifi", ssid, subnet, gw}
		confidence = "high"
	case conn == "ethernet":
		keyParts = []string{"eth", guid, subnet, gw}
		confidence = "high"
	case nlm != "":
		keyParts = []string{"nlm", nlm, subnet}
		confidence = "low"
	default:
		keyParts = []string{"low", guid, subnet, gw}
		confidence = "low"
	}

	if in.UserConfirmedNewNetwork {
		keyParts = append(keyParts, "new_net", gwMAC)
	}
	sum := sha256.Sum256([]byte(strings.Join(keyParts, "|")))
	prefix := "net_low_"
	if confidence == "high" {
		prefix = "net_high_"
	}
	return prefix + hex.EncodeToString(sum[:8]), confidence
}

// UpsertNetworkProfile deterministically matches/stores a NetworkProfile and checks
// gateway MAC drift separately without creating a duplicate profile.
func UpsertNetworkProfile(ctx context.Context, st *storage.Store, in NetworkInput, now time.Time) (NetworkMatchResult, error) {
	netID, conf := DeriveNetworkID(in)
	nowStr := now.UTC().Format(time.RFC3339Nano)
	curMAC := strings.ToUpper(strings.TrimSpace(in.CurrentGatewayMAC))

	var existingBaseline sql.NullString
	err := st.Writer().QueryRowContext(
		ctx,
		"SELECT approved_gateway_mac_baseline FROM network_profiles WHERE network_id = ?",
		netID,
	).Scan(&existingBaseline)

	res := NetworkMatchResult{
		NetworkID:          netID,
		IdentityConfidence: conf,
		CurrentGatewayMAC:  curMAC,
	}

	if errors.Is(err, sql.ErrNoRows) {
		res.IsNewProfile = true
		var baselinePtr *string
		if curMAC != "" {
			b := curMAC
			baselinePtr = &b
			res.BaselineGatewayMAC = curMAC
		}
		_, insErr := st.Writer().ExecContext(ctx, `
			INSERT INTO network_profiles (
				network_id, connection_type, ssid_hmac, identity_confidence,
				interface_guid, nlm_network_guid, dns_suffix, subnet,
				gateway_ip, gateway_ipv6, approved_gateway_mac_baseline,
				current_gateway_mac, wifi_ssid_access, user_confirmed_new_network,
				first_seen_at, last_seen_at
			) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
			netID, in.ConnectionType, nullIfEmpty(in.SSIDHMAC), conf,
			nullIfEmpty(in.InterfaceGUID), nullIfEmpty(in.NLMNetworkGUID), nullIfEmpty(in.DNSSuffix), in.Subnet,
			nullIfEmpty(in.GatewayIP), nullIfEmpty(in.GatewayIPv6), baselinePtr,
			nullIfEmpty(curMAC), in.WifiSSIDAccess, boolToInt(in.UserConfirmedNewNetwork),
			nowStr, nowStr,
		)
		if insErr != nil {
			return res, fmt.Errorf("insert network_profile: %w", insErr)
		}
		return res, nil
	}
	if err != nil {
		return res, fmt.Errorf("query network_profile: %w", err)
	}

	res.BaselineGatewayMAC = existingBaseline.String
	if existingBaseline.Valid && existingBaseline.String != "" && curMAC != "" &&
		!strings.EqualFold(existingBaseline.String, curMAC) {
		res.GatewayMACChanged = true
		if conf == "low" {
			res.LowConfidenceDisambiguat = true
		}
	}

	_, updErr := st.Writer().ExecContext(ctx, `
		UPDATE network_profiles
		SET current_gateway_mac = ?, gateway_ipv6 = COALESCE(?, gateway_ipv6),
		    dns_suffix = COALESCE(?, dns_suffix), last_seen_at = ?
		WHERE network_id = ?`,
		nullIfEmpty(curMAC), nullIfEmpty(in.GatewayIPv6), nullIfEmpty(in.DNSSuffix), nowStr, netID,
	)
	if updErr != nil {
		return res, fmt.Errorf("update network_profile: %w", updErr)
	}
	return res, nil
}

func nullIfEmpty(s string) *string {
	t := strings.TrimSpace(s)
	if t == "" {
		return nil
	}
	return &t
}

func boolToInt(v bool) int {
	if v {
		return 1
	}
	return 0
}
