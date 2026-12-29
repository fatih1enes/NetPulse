package api

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"net/netip"
	"slices"
	"os"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/google/uuid"

	"netpulse/engine/internal/api/generated"
	"netpulse/engine/internal/discovery"
	"netpulse/engine/internal/fingerprint"
	"netpulse/engine/internal/monitor"
	"netpulse/engine/internal/reconciliation"
	"netpulse/engine/internal/storage"
)

// Scanner abstracts network discovery and platform capability inspection so HTTP
// and sidecar E2E tests can run deterministically without live multicast probes.
type Scanner interface {
	Scan(ctx context.Context, opts discovery.ScanOptions) (discovery.BasicScanReport, error)
	Capabilities(ctx context.Context) discovery.CapabilitiesReport
}

// ActiveNetworkProber is optionally implemented by Scanners that can passively
// report the currently connected network's deterministic identity inputs without scanning.
type ActiveNetworkProber interface {
	CurrentNetworkIdentity(ctx context.Context) discovery.NetworkIdentityInputs
}

// ScanValidator is optionally implemented by Scanners that can validate scan
// options/guardrails synchronously before starting an async background scan.
type ScanValidator interface {
	ValidateScan(ctx context.Context, opts discovery.ScanOptions) error
}

// OnLinkPrefixProber is optionally implemented by Scanners to report currently
// active adapter on-link IPv4 prefixes (filtered to RFC1918 and link-local).
type OnLinkPrefixProber interface {
	ActiveOnLinkPrefixes(ctx context.Context) []netip.Prefix
}

// DiscoveryScanner binds the real discovery package with context cancellation.
type DiscoveryScanner struct{}

// ActiveOnLinkPrefixes returns verified RFC1918/link-local IPv4 prefixes of active adapters.
func (DiscoveryScanner) ActiveOnLinkPrefixes(_ context.Context) []netip.Prefix {
	return discovery.ActiveOnLinkIPv4Prefixes()
}

// ValidateScan checks /24, high-risk, external CIDR, and syntax rules without active probes.
func (DiscoveryScanner) ValidateScan(_ context.Context, opts discovery.ScanOptions) error {
	return discovery.ValidateScanOptions(opts)
}

// Scan runs discovery.RunBasicScanContext without auto-sweeping subnets larger than /24.
func (DiscoveryScanner) Scan(ctx context.Context, opts discovery.ScanOptions) (discovery.BasicScanReport, error) {
	return discovery.RunBasicScanContext(ctx, opts)
}

// Capabilities queries platform and passive wlanapi status (never calls WlanScan).
func (DiscoveryScanner) Capabilities(_ context.Context) discovery.CapabilitiesReport {
	return discovery.ProbeCapabilities()
}

// CurrentNetworkIdentity reads the live primary adapter + passive WLAN identity inputs.
func (DiscoveryScanner) CurrentNetworkIdentity(_ context.Context) discovery.NetworkIdentityInputs {
	return discovery.ProbeCurrentNetworkIdentity()
}

// ServerConfig wires storage, monitor, and scanner dependencies into the v1.0 HTTP server.
type ServerConfig struct {
	EngineVersion string
	Store         *storage.Store
	Monitor       *monitor.Engine
	Scanner       Scanner
	ToolsRunner   ToolsRunner
	RulesPath     string
	OUIDB         *fingerprint.OUIDatabase
	Logger        *slog.Logger
	Now           func() time.Time
}

// Server implements all 18 v1.0.x REST paths (19 operations) plus SSE live streaming behind loopback middleware.
type Server struct {
	engineVersion string
	store         *storage.Store
	monitor       *monitor.Engine
	scanner       Scanner
	tools         ToolsRunner
	ouiDB         *fingerprint.OUIDatabase
	logger        *slog.Logger
	nowFn         func() time.Time

	scanMu            sync.Mutex
	scanning          bool
	scanCancelPending bool
	scanCancel        context.CancelFunc
	lastProgress      generated.ScanProgress
	// scanStartedAt is the wall-clock start of the running scan (live elapsed_ms).
	scanStartedAt time.Time
	activity      *activityTracker
	subMu         sync.Mutex
	subscribers   map[*sseSubscriber]struct{}

	sseHeartbeat time.Duration
}

type sseSubscriber struct {
	ch       chan generated.EventEnvelope
	overflow chan struct{}
}

// NewServer creates a wired v1.0 API Server.
func NewServer(cfg ServerConfig) *Server {
	sc := cfg.Scanner
	if sc == nil {
		sc = DiscoveryScanner{}
	}
	nowFn := cfg.Now
	if nowFn == nil {
		nowFn = time.Now
	}
	mon := cfg.Monitor
	if mon == nil && cfg.Store != nil {
		mon = monitor.New(cfg.Store)
	}
	tr := cfg.ToolsRunner
	if tr == nil {
		tr = DefaultToolsRunner{RulesPath: cfg.RulesPath}
	}
	logger := cfg.Logger
	if logger == nil {
		logger = slog.New(slog.NewJSONHandler(os.Stderr, nil))
	}
	return &Server{
		engineVersion: cfg.EngineVersion,
		store:         cfg.Store,
		monitor:       mon,
		scanner:       sc,
		tools:         tr,
		ouiDB:         cfg.OUIDB,
		logger:        logger,
		nowFn:         nowFn,
		subscribers:   make(map[*sseSubscriber]struct{}),
		activity:      newActivityTracker(),
		sseHeartbeat:  15 * time.Second,
		lastProgress: generated.ScanProgress{
			Active:      false,
			ScanMode:    generated.ScanModeStrategySample,
			RateProfile: generated.Gentle,
			Stage:       generated.ScanProgressStageIdle,
		},
	}
}

// Handler returns the http.ServeMux containing all 19 v1.0.x REST operations.
func (s *Server) Handler() *http.ServeMux {
	mux := http.NewServeMux()
	mux.HandleFunc(http.MethodGet+" /health", s.handleHealth)
	mux.HandleFunc(http.MethodGet+" /capabilities", s.handleCapabilities)
	mux.HandleFunc(http.MethodGet+" /networks", s.handleListNetworks)
	mux.HandleFunc(http.MethodDelete+" /networks/{network_id}", s.handleDeleteNetworkProfile)
	mux.HandleFunc(http.MethodPost+" /networks/{network_id}/approve-gateway-baseline", s.handleApproveGatewayBaseline)
	mux.HandleFunc(http.MethodGet+" /devices", s.handleListDevicesSnapshot)
	mux.HandleFunc(http.MethodGet+" /devices/{device_id}", s.handleGetDevice)
	mux.HandleFunc(http.MethodPatch+" /devices/{device_id}", s.handleUpdateDevice)
	mux.HandleFunc(http.MethodDelete+" /devices/{device_id}", s.handleDeleteDevice)
	mux.HandleFunc(http.MethodPost+" /devices/merge", s.handleMergeDevices)
	mux.HandleFunc(http.MethodPost+" /scans", s.handleStartScan)
	mux.HandleFunc(http.MethodGet+" /scans/progress", s.handleScanProgress)
	mux.HandleFunc(http.MethodPost+" /scans/cancel", s.handleCancelScan)
	mux.HandleFunc(http.MethodPost+" /storage/export", s.handleExportStorage)
	mux.HandleFunc(http.MethodGet+" /storage/purge-preview", s.handlePreviewPurgeStorage)
	mux.HandleFunc(http.MethodPost+" /storage/purge", s.handlePurgeStorage)
	mux.HandleFunc(http.MethodPost+" /storage/cleanup-stale-devices", s.handleCleanupStaleDevices)
	mux.HandleFunc(http.MethodPost+" /storage/reset", s.handleResetStorage)
	mux.HandleFunc(http.MethodGet+" /camera-audit", s.handleCameraAudit)
	mux.HandleFunc(http.MethodPost+" /camera-audit/run", s.handleRunCameraAudit)
	mux.HandleFunc(http.MethodPost+" /tools/ping", s.handleToolPing)
	mux.HandleFunc(http.MethodPost+" /tools/traceroute", s.handleToolTraceroute)
	mux.HandleFunc(http.MethodPost+" /tools/dns", s.handleToolDNS)
	mux.HandleFunc(http.MethodPost+" /tools/portscan", s.handleToolPortScan)
	mux.HandleFunc(http.MethodPost+" /tools/wol", s.handleToolWoL)
	mux.HandleFunc(http.MethodGet+" /tools/progress", s.handleActivityProgress)
	mux.HandleFunc(http.MethodPost+" /tools/cancel", s.handleCancelActivity)
	mux.HandleFunc(http.MethodGet+" /events", s.handleEvents)
	return mux
}

// PublishEvent broadcasts a persisted event to active SSE subscribers.
// If a slow subscriber's buffer overflows, it is signaled to emit resync_required and disconnect.
func (s *Server) PublishEvent(ev generated.EventEnvelope) {
	s.subMu.Lock()
	defer s.subMu.Unlock()
	for sub := range s.subscribers {
		select {
		case sub.ch <- ev:
		default:
			select {
			case sub.overflow <- struct{}{}:
			default:
			}
		}
	}
}

func (s *Server) subscribe() *sseSubscriber {
	sub := &sseSubscriber{
		ch:       make(chan generated.EventEnvelope, 128),
		overflow: make(chan struct{}, 1),
	}
	s.subMu.Lock()
	s.subscribers[sub] = struct{}{}
	s.subMu.Unlock()
	return sub
}

func (s *Server) unsubscribe(sub *sseSubscriber) {
	s.subMu.Lock()
	delete(s.subscribers, sub)
	s.subMu.Unlock()
	close(sub.ch)
}

// syntheticResyncSeq produces a valid (>= 1) synthetic sequence number for resync_required
// frames that never collides with real seq = 1 or any already-known event sequence.
func syntheticResyncSeq(cursor, latestSeq int64) int64 {
	seq := latestSeq + 1
	if seq <= cursor {
		seq = cursor + 1
	}
	if seq <= 1 {
		seq = 2
	}
	return seq
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

func writeAPIError(w http.ResponseWriter, status int, code generated.ErrorResponseCode, msg string, details map[string]any) {
	var detPtr *map[string]any
	if details != nil {
		d := details
		detPtr = &d
	}
	writeJSON(w, status, generated.ErrorResponse{
		Code:    code,
		Message: msg,
		Details: detPtr,
	})
}

func (s *Server) handleHealth(w http.ResponseWriter, r *http.Request) {
	var latestSeq int64
	var curNet sql.NullString
	if s.store != nil {
		_ = s.store.Reader().QueryRowContext(r.Context(), "SELECT COALESCE(MAX(seq), 0) FROM events").Scan(&latestSeq)
		if prober, ok := s.scanner.(ActiveNetworkProber); ok {
			// Bound passive adapter inspection to 1.5s so /health never stalls during scans or slow drivers.
			probeCtx, cancel := context.WithTimeout(r.Context(), 1500*time.Millisecond)
			ch := make(chan discovery.NetworkIdentityInputs, 1)
			go func() {
				ch <- prober.CurrentNetworkIdentity(probeCtx)
			}()
			select {
			case live := <-ch:
				if subnet := strings.TrimSpace(derefStr(live.Subnet)); subnet != "" {
					liveID, _ := reconciliation.DeriveNetworkID(reconciliation.NetworkInput{
						ConnectionType: nonEmptyOrDefault(live.ConnectionType, "unknown"),
						WifiSSIDAccess: nonEmptyOrDefault(live.WifiSSIDAccess, "not_required"),
						SSIDHMAC:       derefStr(live.SSIDHMAC),
						InterfaceGUID:  derefStr(live.InterfaceGUID),
						DNSSuffix:      derefStr(live.DNSSuffix),
						Subnet:         subnet,
						GatewayIP:      derefStr(live.GatewayIP),
						GatewayIPv6:    derefStr(live.GatewayIPv6),
					})
					_ = s.store.Reader().QueryRowContext(
						probeCtx,
						"SELECT network_id FROM network_profiles WHERE network_id = ?",
						liveID,
					).Scan(&curNet)
				}
			case <-probeCtx.Done():
			}
			cancel()
		} else {
			_ = s.store.Reader().QueryRowContext(r.Context(), "SELECT network_id FROM network_profiles ORDER BY last_seen_at DESC LIMIT 1").Scan(&curNet)
		}
	}
	var curNetPtr *string
	if curNet.Valid && curNet.String != "" {
		v := curNet.String
		curNetPtr = &v
	}
	writeJSON(w, http.StatusOK, generated.HealthStatus{
		Status:           generated.Ok,
		EngineVersion:    s.engineVersion,
		CurrentNetworkId: curNetPtr,
		LatestSeq:        latestSeq,
	})
}

func (s *Server) handleCapabilities(w http.ResponseWriter, r *http.Request) {
	rep := s.scanner.Capabilities(r.Context())
	localAccess := generated.AccessState(rep.LocalNetworkAccess)
	if !localAccess.Valid() {
		localAccess = generated.NotRequired
	}
	wifiAccess := generated.AccessState(rep.WifiSSIDAccess)
	if !wifiAccess.Valid() {
		wifiAccess = generated.NotRequired
	}
	trMode := generated.CapabilityFlagsTracerouteMode(rep.TracerouteMode)
	if !trMode.Valid() {
		trMode = generated.CapabilityFlagsTracerouteModeUnavailable
	}
	writeJSON(w, http.StatusOK, generated.Capabilities{
		SchemaVersion:      "1.0.0",
		Engine:             rep.Engine,
		PlatformVersion:    rep.PlatformVersion,
		LocalNetworkAccess: localAccess,
		WifiSsidAccess:     wifiAccess,
		Capabilities: generated.CapabilityFlags{
			MacDiscovery:          rep.MacDiscovery,
			Mdns:                  rep.MDNS,
			Ssdp:                  rep.SSDP,
			OnvifDiscovery:        rep.ONVIFDiscovery,
			RawArp:                rep.RawARP,
			PassiveArpMonitor:     rep.PassiveARPMonitor,
			NeighborTableMonitor:  rep.NeighborTableMonitor,
			TcpScan:               rep.TCPScan,
			IcmpProbe:             rep.ICMPProbe,
			IcmpViaSystemPing:     rep.ICMPViaSystemPing,
			TracerouteMode:        trMode,
			WolAvailable:          rep.WOLAvailable,
			WifiConnectedLinkInfo: rep.WifiConnectedLinkInfo,
			WifiNearbyChannelScan: rep.WifiNearbyChannelScan,
		},
	})
}

func (s *Server) handleListNetworks(w http.ResponseWriter, r *http.Request) {
	rows, err := s.store.Reader().QueryContext(r.Context(), `
		SELECT network_id, connection_type, ssid_hmac, identity_confidence,
		       interface_guid, subnet, gateway_ip, gateway_ipv6,
		       approved_gateway_mac_baseline, current_gateway_mac,
		       wifi_ssid_access, first_seen_at, last_seen_at
		FROM network_profiles
		ORDER BY last_seen_at DESC`)
	if err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}
	defer func() { _ = rows.Close() }()

	out := make([]generated.NetworkProfile, 0)
	for rows.Next() {
		var (
			netID, connType, conf, subnet, wifiAccess, firstStr, lastStr string
			ssid, guid, gwIP, gwIPv6, baseMAC, curMAC                    sql.NullString
		)
		if err := rows.Scan(
			&netID, &connType, &ssid, &conf,
			&guid, &subnet, &gwIP, &gwIPv6,
			&baseMAC, &curMAC,
			&wifiAccess, &firstStr, &lastStr,
		); err != nil {
			writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
			return
		}
		firstAt, _ := time.Parse(time.RFC3339Nano, firstStr)
		lastAt, _ := time.Parse(time.RFC3339Nano, lastStr)
		out = append(out, generated.NetworkProfile{
			NetworkId:                  netID,
			ConnectionType:             generated.NetworkProfileConnectionType(connType),
			SsidHmac:                   nullStrPtr(ssid),
			IdentityConfidence:         generated.NetworkProfileIdentityConfidence(conf),
			InterfaceGuid:              nullStrPtr(guid),
			Subnet:                     subnet,
			GatewayIp:                  nullStrPtr(gwIP),
			GatewayIpv6:                nullStrPtr(gwIPv6),
			ApprovedGatewayMacBaseline: nullStrPtr(baseMAC),
			CurrentGatewayMac:          nullStrPtr(curMAC),
			WifiSsidAccess:             generated.AccessState(wifiAccess),
			FirstSeenAt:                firstAt.UTC(),
			LastSeenAt:                 lastAt.UTC(),
		})
	}
	if err := rows.Err(); err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}
	writeJSON(w, http.StatusOK, out)
}

// handleListDevicesSnapshot reads snapshot_seq and matching devices inside ONE
// query_only ReadOnly transaction to eliminate snapshot/stream race windows.
func (s *Server) handleListDevicesSnapshot(w http.ResponseWriter, r *http.Request) {
	networkIDFilter := strings.TrimSpace(r.URL.Query().Get("network_id"))
	statusFilter := strings.TrimSpace(r.URL.Query().Get("status"))
	if statusFilter != "" && !generated.DeviceStatus(statusFilter).Valid() {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, fmt.Sprintf("invalid status filter: %q", statusFilter), nil)
		return
	}

	tx, err := s.store.Reader().BeginTx(r.Context(), &sql.TxOptions{ReadOnly: true})
	if err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}
	defer func() { _ = tx.Rollback() }()

	var snapshotSeq int64
	if err := tx.QueryRowContext(r.Context(), "SELECT COALESCE(MAX(seq), 0) FROM events").Scan(&snapshotSeq); err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}

	resolvedNetID := networkIDFilter
	if resolvedNetID == "" {
		var latestNet sql.NullString
		if err := tx.QueryRowContext(r.Context(), "SELECT network_id FROM network_profiles ORDER BY last_seen_at DESC LIMIT 1").Scan(&latestNet); err == nil && latestNet.Valid {
			resolvedNetID = latestNet.String
		}
	}

	var conds = []string{"merged_into IS NULL"}
	var args []any
	if networkIDFilter != "" {
		conds = append(conds, "network_id = ?")
		args = append(args, networkIDFilter)
	}
	if statusFilter != "" {
		conds = append(conds, "status = ?")
		args = append(args, statusFilter)
	}
	query := fmt.Sprintf(`
		SELECT device_id, merged_into, trust_state, status,
		       hostname, vendor, mdns_name, ssdp_friendly_name, onvif_model, ssdp_udn,
		       category, rule_version, heuristic_score, calibrated_confidence,
		       first_seen_at, last_seen_at,
		       custom_name, alerts_muted, proxy_arp_label
		FROM devices
		WHERE %s
		ORDER BY last_seen_at DESC, device_id ASC`, strings.Join(conds, " AND "))

	devices, err := loadDevicesWithAddressesTx(r.Context(), tx, query, args...)
	if err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}
	if err := tx.Commit(); err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}

	writeJSON(w, http.StatusOK, generated.DeviceSnapshot{
		SnapshotSeq: snapshotSeq,
		NetworkId:   resolvedNetID,
		GeneratedAt: s.nowFn().UTC(),
		Devices:     devices,
	})
}

func (s *Server) handleGetDevice(w http.ResponseWriter, r *http.Request) {
	rawID := strings.TrimSpace(r.PathValue("device_id"))
	if _, err := uuid.Parse(rawID); err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "invalid device_id UUID", nil)
		return
	}

	tx, err := s.store.Reader().BeginTx(r.Context(), &sql.TxOptions{ReadOnly: true})
	if err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}
	defer func() { _ = tx.Rollback() }()

	dev, found, err := loadDeviceFollowingTombstoneTx(r.Context(), tx, rawID)
	if err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}
	if !found {
		writeAPIError(w, http.StatusNotFound, generated.NotFound, "device not found", nil)
		return
	}
	_ = tx.Commit()
	writeJSON(w, http.StatusOK, dev)
}

func (s *Server) handleMergeDevices(w http.ResponseWriter, r *http.Request) {
	var req generated.MergeDevicesRequest
	dec := json.NewDecoder(http.MaxBytesReader(w, r.Body, 64*1024))
	dec.DisallowUnknownFields()
	if err := dec.Decode(&req); err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "invalid merge request JSON: "+err.Error(), nil)
		return
	}

	rootID, err := reconciliation.MergeDevices(r.Context(), s.store, req.SourceDeviceId.String(), req.TargetDeviceId.String())
	if err != nil {
		switch {
		case errors.Is(err, reconciliation.ErrSelfMerge), errors.Is(err, reconciliation.ErrCrossNetworkMerge):
			writeAPIError(w, http.StatusBadRequest, generated.BadRequest, err.Error(), nil)
		case errors.Is(err, reconciliation.ErrAlreadyMerged):
			writeAPIError(w, http.StatusConflict, generated.Conflict, err.Error(), nil)
		case errors.Is(err, reconciliation.ErrDeviceNotFound):
			writeAPIError(w, http.StatusNotFound, generated.NotFound, err.Error(), nil)
		default:
			writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		}
		return
	}

	tx, err := s.store.Reader().BeginTx(r.Context(), &sql.TxOptions{ReadOnly: true})
	if err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}
	defer func() { _ = tx.Rollback() }()

	dev, found, err := loadDeviceFollowingTombstoneTx(r.Context(), tx, rootID)
	if err != nil || !found {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, "merged root device unavailable", nil)
		return
	}
	_ = tx.Commit()
	writeJSON(w, http.StatusOK, dev)
}

func (s *Server) handleScanProgress(w http.ResponseWriter, _ *http.Request) {
	s.scanMu.Lock()
	snap := s.lastProgress
	if snap.Active && s.scanning && !s.scanStartedAt.IsZero() {
		if live := time.Since(s.scanStartedAt).Milliseconds(); live > snap.ElapsedMs {
			snap.ElapsedMs = live
		}
	}
	s.scanMu.Unlock()
	writeJSON(w, http.StatusOK, snap)
}

func (s *Server) setScanProgress(p generated.ScanProgress) {
	s.scanMu.Lock()
	s.lastProgress = p
	s.scanMu.Unlock()
}

func (s *Server) handleCancelScan(w http.ResponseWriter, _ *http.Request) {
	s.scanMu.Lock()
	cancel := s.scanCancel
	if s.scanning && cancel == nil {
		// Cancel arrived in the startup window before scanCancel was assigned.
		s.scanCancelPending = true
	}
	snap := s.lastProgress
	if s.scanning {
		snap.Cancelled = true
		snap.Stage = generated.ScanProgressStageCancelled
		s.lastProgress = snap
	}
	s.scanMu.Unlock()
	if cancel != nil {
		cancel()
	}
	writeJSON(w, http.StatusOK, snap)
}

func (s *Server) writeScanValidationError(w http.ResponseWriter, scanID string, err error) bool {
	switch {
	case errors.Is(err, discovery.ErrExplicitApprovalRequired):
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest,
			"explicit_approval_required: subnet is larger than /24",
			map[string]any{"reason": "explicit_approval_required", "scan_id": scanID},
		)
		return true
	case errors.Is(err, discovery.ErrHighRiskConfirmationRequired):
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest,
			err.Error(),
			map[string]any{"reason": "high_risk_confirmation_required", "scan_id": scanID},
		)
		return true
	case errors.Is(err, discovery.ErrExternalTargetApprovalRequired):
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest,
			err.Error(),
			map[string]any{"reason": "external_target_approval_required", "scan_id": scanID},
		)
		return true
	case errors.Is(err, discovery.ErrInvalidTargetCIDR):
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest,
			err.Error(),
			map[string]any{"reason": "invalid_target_cidr", "scan_id": scanID},
		)
		return true
	default:
		return false
	}
}

func (s *Server) handleStartScan(w http.ResponseWriter, r *http.Request) {
	var req generated.StartScanRequest
	dec := json.NewDecoder(http.MaxBytesReader(w, r.Body, 64*1024))
	dec.DisallowUnknownFields()
	if err := dec.Decode(&req); err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "invalid scan request JSON: "+err.Error(), nil)
		return
	}
	if !req.Mode.Valid() {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, fmt.Sprintf("invalid scan mode: %q", req.Mode), nil)
		return
	}
	scanModeStr := ""
	if req.ScanMode != nil {
		if !req.ScanMode.Valid() {
			writeAPIError(w, http.StatusBadRequest, generated.BadRequest, fmt.Sprintf("invalid scan_mode: %q", *req.ScanMode), nil)
			return
		}
		scanModeStr = string(*req.ScanMode)
	}
	rateStr := ""
	if req.RateProfile != nil {
		if !req.RateProfile.Valid() {
			writeAPIError(w, http.StatusBadRequest, generated.BadRequest, fmt.Sprintf("invalid rate_profile: %q", *req.RateProfile), nil)
			return
		}
		rateStr = string(*req.RateProfile)
	}

	s.scanMu.Lock()
	if s.scanning {
		s.scanMu.Unlock()
		writeAPIError(w, http.StatusConflict, generated.Conflict, "a scan is already running", nil)
		return
	}
	s.scanning = true
	s.scanCancelPending = false
	s.scanCancel = nil
	s.scanMu.Unlock()

	releaseLock := true
	defer func() {
		if releaseLock {
			s.scanMu.Lock()
			s.scanning = false
			s.scanCancelPending = false
			s.scanCancel = nil
			s.lastProgress.Active = false
			s.scanMu.Unlock()
		}
	}()

	scanID := uuid.New()
	scanIDStr := scanID.String()
	progMode := generated.ScanModeStrategy(nonEmptyOrDefault(scanModeStr, discovery.ScanModeSample))
	progRate := generated.ScanRateProfile(nonEmptyOrDefault(rateStr, discovery.RateProfileGentle))
	startedAt := s.nowFn().UTC()
	initialNetID := ""
	if req.NetworkId != nil {
		initialNetID = strings.TrimSpace(*req.NetworkId)
	}

	explicitApproval := req.ExplicitApproval != nil && *req.ExplicitApproval
	explicitExternal := req.ExplicitExternalTarget != nil && *req.ExplicitExternalTarget
	highRiskConfirmed := req.HighRiskConfirmed != nil && *req.HighRiskConfirmed
	opts := discovery.ScanOptions{
		ScanID:                 scanIDStr,
		SendARPWorkers:         discovery.DefaultSendARPWorkers,
		AllowSampleCap:         explicitApproval,
		ScanMode:               scanModeStr,
		RateProfile:            rateStr,
		TargetCIDR:             derefStr(req.TargetCidr),
		ExplicitApproval:       explicitApproval,
		ExplicitExternalTarget: explicitExternal,
		HighRiskConfirmed:      highRiskConfirmed,
		OnProgress: func(p discovery.ScanProgressSnapshot) {
			sid := p.ScanID
			if sid == "" {
				sid = scanIDStr
			}
			m := generated.ScanModeStrategy(nonEmptyOrDefault(p.ScanMode, string(progMode)))
			if !m.Valid() {
				m = progMode
			}
			rp := generated.ScanRateProfile(nonEmptyOrDefault(p.RateProfile, string(progRate)))
			if !rp.Valid() {
				rp = progRate
			}
			st := generated.ScanProgressStage(nonEmptyOrDefault(p.Stage, discovery.StagePassive))
			if !st.Valid() {
				st = generated.ScanProgressStageStage1Passive
			}
			s.setScanProgress(generated.ScanProgress{
				Active:             p.Active,
				ScanId:             &sid,
				ScanMode:           m,
				RateProfile:        rp,
				Stage:              st,
				BlocksCompleted:    p.BlocksCompleted,
				BlocksTotal:        p.BlocksTotal,
				HostsProcessed:     p.HostsProcessed,
				HostsTotalEstimate: p.HostsTotalEstimate,
				HostsFound:         p.HostsFound,
				ElapsedMs:          p.ElapsedMs,
				Cancelled:          p.Cancelled,
			})
		},
	}

	// Pre-validate synchronously (<5ms, zero active probes) so 400 guardrail errors return immediately.
	if validator, ok := s.scanner.(ScanValidator); ok {
		if err := validator.ValidateScan(r.Context(), opts); err != nil {
			s.scanMu.Lock()
			s.lastProgress.Stage = generated.ScanProgressStageFailed
			s.scanMu.Unlock()
			if s.writeScanValidationError(w, scanIDStr, err) {
				return
			}
			writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
			return
		}
	}

	if _, err := s.store.Writer().ExecContext(r.Context(),
		`INSERT INTO scan_runs (scan_id, network_id, mode, status, started_at, host_count)
		 VALUES (?, ?, ?, 'running', ?, 0)`,
		scanIDStr, initialNetID, string(req.Mode), startedAt.Format(time.RFC3339Nano),
	); err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}

	scanCtx, cancel := context.WithCancel(context.Background())
	initProg := generated.ScanProgress{
		Active:      true,
		ScanId:      &scanIDStr,
		ScanMode:    progMode,
		RateProfile: progRate,
		Stage:       generated.ScanProgressStageStage1Passive,
	}
	s.scanMu.Lock()
	alreadyCancelled := s.scanCancelPending
	s.scanCancelPending = false
	s.scanCancel = cancel
	s.scanStartedAt = time.Now()
	if alreadyCancelled {
		initProg.Cancelled = true
		initProg.Stage = generated.ScanProgressStageCancelled
	}
	s.lastProgress = initProg
	s.scanMu.Unlock()
	if alreadyCancelled {
		cancel()
	}

	// Hand off lock ownership to the background goroutine and return 202 immediately!
	releaseLock = false
	go s.runScanBackground(scanCtx, cancel, scanIDStr, initialNetID, opts)

	var netIDPtr *string
	if initialNetID != "" {
		v := initialNetID
		netIDPtr = &v
	}
	writeJSON(w, http.StatusAccepted, generated.ScanJob{
		ScanId:    scanID,
		NetworkId: netIDPtr,
		Mode:      generated.ScanJobMode(req.Mode),
		Status:    generated.ScanJobStatusRunning,
		StartedAt: startedAt,
		Progress:  &initProg,
	})
}

func (s *Server) runScanBackground(ctx context.Context, cancel context.CancelFunc, scanID, initialNetID string, opts discovery.ScanOptions) {
	defer func() {
		cancel()
		s.scanMu.Lock()
		s.scanning = false
		s.scanCancel = nil
		s.lastProgress.Active = false
		s.scanMu.Unlock()
	}()

	markStatus := func(status string) {
		if _, err := s.store.Writer().ExecContext(context.Background(),
			"UPDATE scan_runs SET status = ?, finished_at = ? WHERE scan_id = ?",
			status, s.nowFn().UTC().Format(time.RFC3339Nano), scanID,
		); err != nil {
			s.logger.Warn("failed to update scan_runs status",
				"event", "scan_status_update_error",
				"scan_id", scanID,
				"status", status,
				"err", err.Error(),
			)
		}
	}

	report, err := s.scanner.Scan(ctx, opts)
	if err != nil {
		if errors.Is(err, context.Canceled) || errors.Is(err, context.DeadlineExceeded) {
			markStatus("cancelled")
			s.scanMu.Lock()
			s.lastProgress.Active = false
			s.lastProgress.Cancelled = true
			s.lastProgress.Stage = generated.ScanProgressStageCancelled
			s.scanMu.Unlock()
			return
		}
		markStatus("failed")
		s.scanMu.Lock()
		s.lastProgress.Active = false
		s.lastProgress.Stage = generated.ScanProgressStageFailed
		s.scanMu.Unlock()
		return
	}

	now := s.nowFn().UTC()
	if _, pErr := s.persistScanReport(context.Background(), scanID, initialNetID, report, now); pErr != nil {
		markStatus("failed")
		s.scanMu.Lock()
		s.lastProgress.Active = false
		s.lastProgress.Stage = generated.ScanProgressStageFailed
		s.scanMu.Unlock()
		return
	}

	finalStage := generated.ScanProgressStageCompleted
	if report.Cancelled || ctx.Err() != nil {
		markStatus("cancelled")
		finalStage = generated.ScanProgressStageCancelled
	}

	s.scanMu.Lock()
	finalProg := s.lastProgress
	finalProg.Active = false
	finalProg.Stage = finalStage
	finalProg.Cancelled = report.Cancelled || ctx.Err() != nil
	if report.BlocksTotal > 0 {
		finalProg.BlocksTotal = report.BlocksTotal
		finalProg.BlocksCompleted = report.BlocksCompleted
	}
	if report.HostsTotalEstimate > 0 {
		finalProg.HostsTotalEstimate = report.HostsTotalEstimate
	}
	if report.HostsProcessed > 0 {
		finalProg.HostsProcessed = report.HostsProcessed
	}
	finalProg.HostsFound = len(report.Hosts)
	finalProg.ElapsedMs = report.DurationMs
	s.lastProgress = finalProg
	s.scanMu.Unlock()
}

type observationEnrichmentPayload struct {
	Services        []discovery.ServiceInfo  `json:"services,omitempty"`
	OpenPorts       []discovery.OpenPortInfo `json:"open_ports,omitempty"`
	MDNSServices    []string                 `json:"mdns_services,omitempty"`
	SSDPDeclared    string                   `json:"ssdp_declared,omitempty"`
	ONVIFProbeMatch bool                     `json:"onvif_probe_match,omitempty"`
	ONVIFScopes     []string                 `json:"onvif_scopes,omitempty"`
}

// merge adds src's evidence to p. One scan writes a row per address of a device, so its
// evidence is only complete once all rows of that scan are combined.
func (p *observationEnrichmentPayload) merge(src observationEnrichmentPayload) {
	for _, sv := range src.Services {
		if !slices.ContainsFunc(p.Services, func(o discovery.ServiceInfo) bool {
			return o.Protocol == sv.Protocol && o.ServiceType == sv.ServiceType && o.Port == sv.Port &&
				derefStr(o.Name) == derefStr(sv.Name)
		}) {
			p.Services = append(p.Services, sv)
		}
	}
	for _, op := range src.OpenPorts {
		if !slices.ContainsFunc(p.OpenPorts, func(o discovery.OpenPortInfo) bool {
			return o.Port == op.Port && o.Transport == op.Transport
		}) {
			p.OpenPorts = append(p.OpenPorts, op)
		}
	}
	for _, name := range src.MDNSServices {
		if !slices.Contains(p.MDNSServices, name) {
			p.MDNSServices = append(p.MDNSServices, name)
		}
	}
	for _, scope := range src.ONVIFScopes {
		if !slices.Contains(p.ONVIFScopes, scope) {
			p.ONVIFScopes = append(p.ONVIFScopes, scope)
		}
	}
	if p.SSDPDeclared == "" {
		p.SSDPDeclared = src.SSDPDeclared
	}
	p.ONVIFProbeMatch = p.ONVIFProbeMatch || src.ONVIFProbeMatch
}

func (s *Server) persistScanReport(ctx context.Context, scanID, requestedNetID string, report discovery.BasicScanReport, now time.Time) (string, error) {
	subnet := derefStr(report.NetworkIdentity.Subnet)
	gwIP := derefStr(report.NetworkIdentity.GatewayIP)
	gwMAC := ""
	for _, h := range report.Hosts {
		if h.IsGateway && h.Family == "ipv4" && h.MAC != nil {
			gwMAC = *h.MAC
			break
		}
	}

	netMatch, err := reconciliation.UpsertNetworkProfile(ctx, s.store, reconciliation.NetworkInput{
		ConnectionType:    nonEmptyOrDefault(report.NetworkIdentity.ConnectionType, "unknown"),
		WifiSSIDAccess:    nonEmptyOrDefault(report.NetworkIdentity.WifiSSIDAccess, "not_required"),
		SSIDHMAC:          derefStr(report.NetworkIdentity.SSIDHMAC),
		InterfaceGUID:     derefStr(report.NetworkIdentity.InterfaceGUID),
		DNSSuffix:         derefStr(report.NetworkIdentity.DNSSuffix),
		Subnet:            nonEmptyOrDefault(subnet, "unknown"),
		GatewayIP:         gwIP,
		GatewayIPv6:       derefStr(report.NetworkIdentity.GatewayIPv6),
		CurrentGatewayMAC: gwMAC,
	}, now)
	if err != nil {
		return "", err
	}
	netID := netMatch.NetworkID
	if requestedNetID != "" && subnet == "" {
		netID = requestedNetID
	}

	if netMatch.GatewayMACChanged {
		if ev, ok, err := s.monitor.EmitGatewayMACChanged(
			ctx, netID, netMatch.IdentityConfidence, netMatch.BaselineGatewayMAC, netMatch.CurrentGatewayMAC, now,
		); err == nil && ok {
			s.PublishEvent(ev)
		}
	}

	scanAddrs := make(reconciliation.ScanAddresses, len(report.Hosts))
	for _, h := range report.Hosts {
		scanAddrs.Add(derefStr(h.MAC), h.IP)
	}

	seen := make(map[string]bool, len(report.Hosts))
	type newDevInfo struct {
		deviceID   string
		ip         string
		mac        string
		vendor     string
		randomized bool
	}
	var newUnknowns []newDevInfo
	for _, h := range report.Hosts {
		macSrc := sanitizeMacSource(derefStr(h.MACSource))
		macStr := derefStr(h.MAC)
		vendor := ""
		if s.ouiDB != nil && macStr != "" {
			if v, ok := s.ouiDB.Lookup(macStr); ok {
				vendor = v
			}
		}
		outcome, err := reconciliation.ReconcileObservation(ctx, s.store, reconciliation.Observation{
			NetworkID:        netID,
			IP:               h.IP,
			Family:           nonEmptyOrDefault(h.Family, "ipv4"),
			Scope:            nonEmptyOrDefault(h.Scope, "on_link"),
			MAC:              macStr,
			MACSource:        macSrc,
			SSDPUDN:          derefStr(h.SSDPUDN),
			Hostname:         derefStr(h.Hostname),
			Vendor:           vendor,
			MDNSName:         derefStr(h.MDNSName),
			SSDPFriendlyName: derefStr(h.SSDPFriendlyName),
			ONVIFModel:       derefStr(h.ONVIFModel),
			ScanAddresses:    scanAddrs,
		}, now)
		if err != nil {
			return "", err
		}
		seen[outcome.DeviceID] = true

		openPortNums := make([]int, 0, len(h.OpenPorts))
		for _, op := range h.OpenPorts {
			openPortNums = append(openPortNums, op.Port)
		}
		inferredCat := discovery.InferDeviceCategory(discovery.CategoryInput{
			IsGateway:       h.IsGateway,
			Vendor:          vendor,
			Hostname:        derefStr(h.Hostname),
			MDNSName:        derefStr(h.MDNSName),
			MDNSServices:    h.MDNSServices,
			SSDPText:        derefStr(h.SSDPDeclaredText),
			ONVIFProbeMatch: h.ONVIFProbeMatch,
			ONVIFScopes:     h.ONVIFScopes,
			OpenPorts:       openPortNums,
		})
		if inferredCat != "unknown" {
			_, _ = s.store.Writer().ExecContext(ctx, `
				UPDATE devices
				SET category = ?
				WHERE device_id = ?
				  AND (category = 'unknown' OR ? IN ('network_camera', 'router_gateway'))`,
				inferredCat, outcome.DeviceID, inferredCat,
			)
		}

		if len(h.Services) > 0 || len(h.OpenPorts) > 0 || len(h.MDNSServices) > 0 ||
			derefStr(h.SSDPDeclaredText) != "" || h.ONVIFProbeMatch || len(h.ONVIFScopes) > 0 || h.RTTMs != nil {
			payload := observationEnrichmentPayload{
				Services:        h.Services,
				OpenPorts:       h.OpenPorts,
				MDNSServices:    h.MDNSServices,
				SSDPDeclared:    derefStr(h.SSDPDeclaredText),
				ONVIFProbeMatch: h.ONVIFProbeMatch,
				ONVIFScopes:     h.ONVIFScopes,
			}
			var rawJSON *string
			if b, jErr := json.Marshal(payload); jErr == nil {
				str := string(b)
				rawJSON = &str
			}
			var scanRunSQL any
			if scanID != "" {
				scanRunSQL = scanID
			}
			obsSource := nonEmptyOrDefault(h.Source, "scan_enrichment")
			_, _ = s.store.Writer().ExecContext(ctx, `
				INSERT INTO device_observations (device_id, scan_run_id, source, rtt_ms, ttl, raw_json, observed_at)
				VALUES (?, ?, ?, ?, NULL, ?, ?)`,
				outcome.DeviceID, scanRunSQL, obsSource, h.RTTMs, rawJSON, now.Format(time.RFC3339Nano),
			)
		}

		if outcome.IsNewDevice {
			vOut := vendor
			if outcome.IsRandomizedMAC {
				vOut = ""
			}
			newUnknowns = append(newUnknowns, newDevInfo{
				deviceID:   outcome.DeviceID,
				ip:         h.IP,
				mac:        macStr,
				vendor:     vOut,
				randomized: outcome.IsRandomizedMAC,
			})
		}
		if outcome.IPChanged {
			d := outcome.DeviceID
			if ev, ok, err := s.monitor.AppendEvent(ctx, monitor.EventInput{
				NetworkID: netID,
				DeviceID:  &d,
				DedupKey:  fmt.Sprintf("%s:ip_changed:%s:%s", netID, outcome.DeviceID, h.IP),
				EventType: generated.IpChanged,
				Severity:  generated.Info,
				Summary:   "Device IP address changed",
				Details:   map[string]any{"previous_ip": outcome.PreviousIP, "current_ip": h.IP},
				ObservedAt: now,
			}); err == nil && ok {
				s.PublishEvent(ev)
			}
		}
		if outcome.MACConflict {
			if ev, ok, err := s.monitor.EmitMACConflict(ctx, netID, outcome.DeviceID, outcome.ConflictIP, derefStr(h.MAC), outcome.ConflictMAC, false, false, now); err == nil && ok {
				s.PublishEvent(ev)
			}
		}
	}

	// Bulk-discovery guard: if >5 new unknown devices appear in a single scan (e.g. initial /22 sweep),
	// emit one summary info event instead of flooding the Event Center with dozens of warning rows.
	if len(newUnknowns) > 5 {
		if ev, ok, err := s.monitor.AppendEvent(ctx, monitor.EventInput{
			NetworkID:  netID,
			DedupKey:   fmt.Sprintf("%s:bulk_new_devices:%s", netID, scanID),
			EventType:  generated.DeviceJoined,
			Severity:   generated.Info,
			Summary:    fmt.Sprintf("Initial or bulk discovery found %d new devices", len(newUnknowns)),
			Details:    map[string]any{"bulk_initial_discovery": true, "new_device_count": len(newUnknowns)},
			ObservedAt: now,
		}); err == nil && ok {
			s.PublishEvent(ev)
		}
	} else {
		for _, nd := range newUnknowns {
			if ev, ok, err := s.monitor.EmitNewUnknownDeviceDetails(ctx, netID, nd.deviceID, "unknown", nd.ip, nd.mac, nd.vendor, nd.randomized, false, now); err == nil && ok {
				s.PublishEvent(ev)
			}
		}
	}

	unverified, err := s.unverifiedDeviceIDs(ctx, netID, report)
	if err != nil {
		return "", err
	}
	emitted, err := s.monitor.ProcessScopedScanPresence(ctx, netID, seen, unverified, false, now)
	if err != nil {
		return "", err
	}
	for _, ev := range emitted {
		s.PublishEvent(ev)
	}

	_, err = s.store.Writer().ExecContext(ctx,
		"UPDATE scan_runs SET network_id = ?, status = 'completed', finished_at = ?, host_count = ? WHERE scan_id = ?",
		netID, now.Format(time.RFC3339Nano), len(report.Hosts), scanID,
	)
	return netID, err
}

// unverifiedDeviceIDs returns the devices whose absence from report proves nothing:
// their IPv4 address belongs to the scanned subnet but was not probed (passive, sample,
// own /24 or custom range scans), or the scan was cancelled before it finished.
// Devices known only from the neighbor table (IPv6-only, other adapters) are read in full
// by every finished scan and therefore stay verifiable.
func (s *Server) unverifiedDeviceIDs(ctx context.Context, netID string, report discovery.BasicScanReport) (map[string]bool, error) {
	probed := make(map[netip.Addr]bool, len(report.ProbedTargets))
	for _, ip := range report.ProbedTargets {
		probed[ip.Unmap()] = true
	}
	subnet, subnetErr := netip.ParsePrefix(derefStr(report.NetworkIdentity.Subnet))

	rows, err := s.store.Reader().QueryContext(ctx, `
		SELECT d.device_id, da.ip
		FROM devices d
		LEFT JOIN device_addresses da
			ON da.device_id = d.device_id AND da.family = 'ipv4' AND da.is_primary = 1
		WHERE d.network_id = ? AND d.merged_into IS NULL`, netID)
	if err != nil {
		return nil, err
	}
	defer func() { _ = rows.Close() }()

	out := make(map[string]bool)
	for rows.Next() {
		var id string
		var ipNull sql.NullString
		if err := rows.Scan(&id, &ipNull); err != nil {
			return nil, err
		}
		if report.Cancelled {
			out[id] = true
			continue
		}
		ip, err := netip.ParseAddr(ipNull.String)
		if err != nil || probed[ip] {
			continue
		}
		if subnetErr != nil || subnet.Contains(ip) {
			out[id] = true
		}
	}
	return out, rows.Err()
}

func (s *Server) handleCameraAudit(w http.ResponseWriter, r *http.Request) {
	networkIDFilter := strings.TrimSpace(r.URL.Query().Get("network_id"))

	tx, err := s.store.Reader().BeginTx(r.Context(), &sql.TxOptions{ReadOnly: true})
	if err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}
	defer func() { _ = tx.Rollback() }()

	var snapshotSeq int64
	if err := tx.QueryRowContext(r.Context(), "SELECT COALESCE(MAX(seq), 0) FROM events").Scan(&snapshotSeq); err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}
	resolvedNetID := networkIDFilter
	if resolvedNetID == "" {
		var latestNet sql.NullString
		if err := tx.QueryRowContext(r.Context(), "SELECT network_id FROM network_profiles ORDER BY last_seen_at DESC LIMIT 1").Scan(&latestNet); err == nil && latestNet.Valid {
			resolvedNetID = latestNet.String
		}
	}

	// Prefer persisted findings from camera_findings table (includes fingerprint_key & watch note).
	fRows, fErr := tx.QueryContext(r.Context(), fmt.Sprintf(`
		SELECT finding_id, device_id, fingerprint_key, risk_level, heuristic_score,
		       ip, mac, mac_source, evidence_json, client_isolation_detected,
		       false_positive_watch_note, observed_at
		FROM camera_findings
		%s
		ORDER BY observed_at DESC, finding_id ASC`, func() string {
		if networkIDFilter != "" {
			return "WHERE network_id = ?"
		}
		return ""
	}()), func() []any {
		if networkIDFilter != "" {
			return []any{networkIDFilter}
		}
		return nil
	}()...)
	persistedFindings := make([]generated.CameraAuditFinding, 0)
	clientIso := false
	if fErr == nil {
		for fRows.Next() {
			var (
				fidStr, riskStr, ip, evJSON, obsStr string
				devNull, fpNull, macNull, macSrcNull, watchNull sql.NullString
				score float64
				isoInt int
			)
			if err := fRows.Scan(&fidStr, &devNull, &fpNull, &riskStr, &score, &ip, &macNull, &macSrcNull, &evJSON, &isoInt, &watchNull, &obsStr); err != nil {
				continue
			}
			fid, _ := uuid.Parse(fidStr)
			var devUUID *uuid.UUID
			if devNull.Valid && devNull.String != "" {
				if p, pErr := uuid.Parse(devNull.String); pErr == nil {
					devUUID = &p
				}
			}
			var msPtr *generated.MacSource
			if macSrcNull.Valid && generated.MacSource(macSrcNull.String).Valid() {
				ms := generated.MacSource(macSrcNull.String)
				msPtr = &ms
			}
			var evItems []generated.EvidenceItem
			_ = json.Unmarshal([]byte(evJSON), &evItems)
			if evItems == nil {
				evItems = []generated.EvidenceItem{}
			}
			obsAt, _ := time.Parse(time.RFC3339Nano, obsStr)
			if isoInt != 0 {
				clientIso = true
			}
			persistedFindings = append(persistedFindings, generated.CameraAuditFinding{
				FindingId:               fid,
				SourceLayer:             generated.CameraAuditFindingSourceLayerLan,
				RiskLevel:               generated.CameraAuditFindingRiskLevel(riskStr),
				HeuristicScore:          float32(score),
				CalibratedConfidence:    nil,
				DeviceId:                devUUID,
				Ip:                      ip,
				Mac:                     nullStrPtr(macNull),
				MacSource:               msPtr,
				SsidOrBleName:           nil,
				RssiDbm:                 nil,
				Evidence:                evItems,
				ClientIsolationDetected: isoInt != 0,
				ObservedAt:              obsAt.UTC(),
				FingerprintKey:          nullStrPtr(fpNull),
				FalsePositiveWatchNote:  nullStrPtr(watchNull),
			})
		}
		_ = fRows.Close()
	}
	if len(persistedFindings) > 0 {
		_ = tx.Commit()
		writeJSON(w, http.StatusOK, generated.CameraAuditReport{
			SnapshotSeq:             snapshotSeq,
			NetworkId:               resolvedNetID,
			ClientIsolationDetected: clientIso,
			Findings:                persistedFindings,
			EvaluatedAt:             s.nowFn().UTC(),
		})
		return
	}

	conds := []string{"merged_into IS NULL", "category = 'network_camera'"}
	var args []any
	if networkIDFilter != "" {
		conds = append(conds, "network_id = ?")
		args = append(args, networkIDFilter)
	}
	rows, err := tx.QueryContext(r.Context(), fmt.Sprintf(`
		SELECT device_id, heuristic_score, last_seen_at
		FROM devices
		WHERE %s
		ORDER BY heuristic_score DESC, device_id ASC`, strings.Join(conds, " AND ")), args...)
	if err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}
	type camRow struct {
		id     string
		score  float64
		lastAt time.Time
	}
	var cams []camRow
	for rows.Next() {
		var id, lastStr string
		var score float64
		if err := rows.Scan(&id, &score, &lastStr); err != nil {
			_ = rows.Close()
			writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
			return
		}
		lastAt, _ := time.Parse(time.RFC3339Nano, lastStr)
		cams = append(cams, camRow{id: id, score: score, lastAt: lastAt})
	}
	_ = rows.Close()

	findings := make([]generated.CameraAuditFinding, 0, len(cams))
	for _, c := range cams {
		var ip string
		var mac, macSrc sql.NullString
		_ = tx.QueryRowContext(r.Context(),
			"SELECT ip, mac, mac_source FROM device_addresses WHERE device_id = ? ORDER BY is_primary DESC, id ASC LIMIT 1",
			c.id,
		).Scan(&ip, &mac, &macSrc)
		if ip == "" {
			continue
		}
		devUUID, _ := uuid.Parse(c.id)
		var msPtr *generated.MacSource
		if macSrc.Valid && generated.MacSource(macSrc.String).Valid() {
			ms := generated.MacSource(macSrc.String)
			msPtr = &ms
		}
		risk := generated.CameraAuditFindingRiskLevelLow
		if c.score >= 70 {
			risk = generated.CameraAuditFindingRiskLevelHigh
		} else if c.score >= 40 {
			risk = generated.CameraAuditFindingRiskLevelMedium
		}
		findings = append(findings, generated.CameraAuditFinding{
			FindingId:               uuid.New(),
			SourceLayer:             generated.CameraAuditFindingSourceLayerLan,
			RiskLevel:               risk,
			HeuristicScore:          float32(c.score),
			CalibratedConfidence:    nil, // MUST remain null until Faz 3 labeled set.
			DeviceId:                &devUUID,
			Ip:                      ip,
			Mac:                     nullStrPtr(mac),
			MacSource:               msPtr,
			SsidOrBleName:           nil,
			RssiDbm:                 nil,
			Evidence:                []generated.EvidenceItem{},
			ClientIsolationDetected: false,
			ObservedAt:              c.lastAt.UTC(),
		})
	}
	_ = tx.Commit()

	writeJSON(w, http.StatusOK, generated.CameraAuditReport{
		SnapshotSeq:             snapshotSeq,
		NetworkId:               resolvedNetID,
		ClientIsolationDetected: false,
		Findings:                findings,
		EvaluatedAt:             s.nowFn().UTC(),
	})
}

func (s *Server) handleEvents(w http.ResponseWriter, r *http.Request) {
	if strings.Contains(strings.ToLower(r.Header.Get("Accept")), "text/event-stream") {
		s.handleEventsSSE(w, r)
		return
	}
	s.handleEventsJSON(w, r)
}

func (s *Server) handleEventsJSON(w http.ResponseWriter, r *http.Request) {
	cursor, _, err := ParseCursor(r.URL.Query().Get("after_seq"), r.Header.Get("Last-Event-ID"))
	if err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, err.Error(), nil)
		return
	}
	limit := 100
	if rawLimit := strings.TrimSpace(r.URL.Query().Get("limit")); rawLimit != "" {
		parsed, pErr := strconv.Atoi(rawLimit)
		if pErr != nil || parsed < 1 || parsed > 500 {
			writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "limit must be between 1 and 500", nil)
			return
		}
		limit = parsed
	}

	oldestSeq, latestSeq, events, err := s.monitor.ListEventsSince(r.Context(), cursor, limit)
	if err != nil {
		if errors.Is(err, monitor.ErrCursorGap) {
			w.Header().Set("Content-Type", "application/json")
			w.WriteHeader(http.StatusGone)
			_ = json.NewEncoder(w).Encode(NewCursorGapError(cursor, oldestSeq, latestSeq))
			return
		}
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}

	writeJSON(w, http.StatusOK, generated.EventsPage{
		OldestSeq: oldestSeq,
		LatestSeq: latestSeq,
		Events:    events,
	})
}

func (s *Server) handleEventsSSE(w http.ResponseWriter, r *http.Request) {
	cursor, _, err := ParseCursor(r.URL.Query().Get("after_seq"), r.Header.Get("Last-Event-ID"))
	if err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, err.Error(), nil)
		return
	}

	flusher, ok := w.(http.Flusher)
	if !ok {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, "streaming unsupported", nil)
		return
	}

	// Subscribe BEFORE reading backlog so concurrent events are never missed.
	sub := s.subscribe()
	defer s.unsubscribe(sub)

	w.Header().Set("Content-Type", "text/event-stream")
	w.Header().Set("Cache-Control", "no-cache")
	w.Header().Set("Connection", "keep-alive")
	w.WriteHeader(http.StatusOK)
	flusher.Flush()

	sendResyncAndClose := func(reqCursor, oldest, latest int64) {
		netID := s.latestNetworkID(r.Context())
		if netID == "" {
			netID = "unknown"
		}
		resyncSeq := syntheticResyncSeq(reqCursor, latest)
		if env, envErr := NewResyncRequiredEvent(netID, resyncSeq, reqCursor, oldest, latest, s.nowFn().UTC()); envErr == nil {
			_ = WriteSSEEvent(w, env)
		}
	}

	const sseBacklogLimit = 500
	oldestSeq, latestSeq, backlog, err := s.monitor.ListEventsSince(r.Context(), cursor, sseBacklogLimit)
	if err != nil {
		if errors.Is(err, monitor.ErrCursorGap) {
			sendResyncAndClose(cursor, oldestSeq, latestSeq)
			return
		}
		return
	}

	lastSeq := cursor
	for _, ev := range backlog {
		if ev.Seq <= lastSeq {
			continue
		}
		if err := WriteSSEEvent(w, ev); err != nil {
			return
		}
		lastSeq = ev.Seq
	}

	// If backlog hit the 500 cap and additional persisted events still remain unseen,
	// emit resync_required and close so the client reloads cleanly without skipping events.
	if len(backlog) >= sseBacklogLimit && lastSeq < latestSeq {
		sendResyncAndClose(lastSeq, oldestSeq, latestSeq)
		return
	}

	ticker := time.NewTicker(s.sseHeartbeat)
	defer ticker.Stop()

	for {
		select {
		case <-sub.overflow:
			var curOldest, curLatest int64
			_ = s.store.Reader().QueryRowContext(r.Context(), "SELECT COALESCE(MIN(seq), 0), COALESCE(MAX(seq), 0) FROM events").Scan(&curOldest, &curLatest)
			sendResyncAndClose(lastSeq, curOldest, curLatest)
			return
		default:
		}
		select {
		case <-r.Context().Done():
			return
		case <-sub.overflow:
			var curOldest, curLatest int64
			_ = s.store.Reader().QueryRowContext(r.Context(), "SELECT COALESCE(MIN(seq), 0), COALESCE(MAX(seq), 0) FROM events").Scan(&curOldest, &curLatest)
			sendResyncAndClose(lastSeq, curOldest, curLatest)
			return
		case ev, open := <-sub.ch:
			if !open {
				return
			}
			if ev.Seq <= lastSeq {
				continue
			}
			if err := WriteSSEEvent(w, ev); err != nil {
				return
			}
			lastSeq = ev.Seq
		case <-ticker.C:
			if _, err := w.Write([]byte(": keepalive\n\n")); err != nil {
				return
			}
			flusher.Flush()
		}
	}
}

func (s *Server) latestNetworkID(ctx context.Context) string {
	var netID sql.NullString
	_ = s.store.Reader().QueryRowContext(ctx,
		"SELECT network_id FROM network_profiles ORDER BY last_seen_at DESC LIMIT 1",
	).Scan(&netID)
	return netID.String
}

func loadDeviceFollowingTombstoneTx(ctx context.Context, tx *sql.Tx, id string) (generated.Device, bool, error) {
	curID := id
	for depth := 0; depth < 16; depth++ {
		var merged sql.NullString
		err := tx.QueryRowContext(ctx, "SELECT merged_into FROM devices WHERE device_id = ?", curID).Scan(&merged)
		if errors.Is(err, sql.ErrNoRows) {
			return generated.Device{}, false, nil
		}
		if err != nil {
			return generated.Device{}, false, err
		}
		if !merged.Valid || merged.String == "" {
			break
		}
		curID = merged.String
	}

	devs, err := loadDevicesWithAddressesTx(ctx, tx, `
		SELECT device_id, merged_into, trust_state, status,
		       hostname, vendor, mdns_name, ssdp_friendly_name, onvif_model, ssdp_udn,
		       category, rule_version, heuristic_score, calibrated_confidence,
		       first_seen_at, last_seen_at,
		       custom_name, alerts_muted, proxy_arp_label
		FROM devices
		WHERE device_id = ?`, curID)
	if err != nil {
		return generated.Device{}, false, err
	}
	if len(devs) == 0 {
		return generated.Device{}, false, nil
	}
	return devs[0], true, nil
}

func loadDevicesWithAddressesTx(ctx context.Context, tx *sql.Tx, query string, args ...any) ([]generated.Device, error) {
	rows, err := tx.QueryContext(ctx, query, args...)
	if err != nil {
		return nil, err
	}

	devices := make([]generated.Device, 0)
	idxByID := make(map[string]int)
	ids := make([]any, 0)

	for rows.Next() {
		var (
			idStr, trustStr, statusStr, catStr, ruleVer, firstStr, lastStr           string
			mergedNull, hostNull, vendorNull, mdnsNull, ssdpNull, onvifNull, udnNull sql.NullString
			customNameNull                                                           sql.NullString
			alertsMutedInt, proxyArpInt                                              int
			score                                                                    float64
			calConf                                                                  sql.NullFloat64
		)
		if err := rows.Scan(
			&idStr, &mergedNull, &trustStr, &statusStr,
			&hostNull, &vendorNull, &mdnsNull, &ssdpNull, &onvifNull, &udnNull,
			&catStr, &ruleVer, &score, &calConf,
			&firstStr, &lastStr,
			&customNameNull, &alertsMutedInt, &proxyArpInt,
		); err != nil {
			_ = rows.Close()
			return nil, err
		}
		devUUID, _ := uuid.Parse(idStr)
		var mergedPtr *uuid.UUID
		if mergedNull.Valid && mergedNull.String != "" {
			if p, pErr := uuid.Parse(mergedNull.String); pErr == nil {
				mergedPtr = &p
			}
		}
		var calPtr *float32
		if calConf.Valid {
			v := float32(calConf.Float64)
			calPtr = &v
		}
		firstAt, _ := time.Parse(time.RFC3339Nano, firstStr)
		lastAt, _ := time.Parse(time.RFC3339Nano, lastStr)
		cat := generated.DeviceClassificationCategory(catStr)
		if !cat.Valid() {
			cat = generated.DeviceClassificationCategoryUnknown
		}
		alertsMuted := alertsMutedInt != 0
		proxyArp := proxyArpInt != 0
		devices = append(devices, generated.Device{
			DeviceId:      devUUID,
			MergedInto:    mergedPtr,
			TrustState:    generated.TrustState(trustStr),
			CustomName:    nullStrPtr(customNameNull),
			AlertsMuted:   &alertsMuted,
			ProxyArpLabel: &proxyArp,
			Addresses:     make([]generated.DeviceAddress, 0),
			Identity: generated.DeviceIdentity{
				Hostname:         nullStrPtr(hostNull),
				Vendor:           nullStrPtr(vendorNull),
				MdnsName:         nullStrPtr(mdnsNull),
				SsdpFriendlyName: nullStrPtr(ssdpNull),
				OnvifModel:       nullStrPtr(onvifNull),
				UuidUdn:          nullStrPtr(udnNull),
			},
			Classification: generated.DeviceClassification{
				RuleVersion:          ruleVer,
				Category:             cat,
				HeuristicScore:       float32(score),
				CalibratedConfidence: calPtr,
				Evidence:             make([]generated.EvidenceItem, 0),
			},
			Services:          make([]generated.DiscoveredService, 0),
			OpenPorts:         make([]generated.OpenPort, 0),
			LatestMeasurement: nil,
			Status:            generated.DeviceStatus(statusStr),
			FirstSeenAt:       firstAt.UTC(),
			LastSeenAt:        lastAt.UTC(),
		})
		idxByID[idStr] = len(devices) - 1
		ids = append(ids, idStr)
	}
	if err := rows.Close(); err != nil {
		return nil, err
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}

	if len(ids) == 0 {
		return devices, nil
	}

	placeholders := strings.TrimRight(strings.Repeat("?,", len(ids)), ",")
	addrRows, err := tx.QueryContext(ctx, fmt.Sprintf(`
		SELECT device_id, ip, family, scope, mac, mac_source, is_primary
		FROM device_addresses
		WHERE device_id IN (%s)
		ORDER BY is_primary DESC, id ASC`, placeholders), ids...)
	if err != nil {
		return nil, err
	}
	defer func() { _ = addrRows.Close() }()

	for addrRows.Next() {
		var (
			devID, ip, family, scope string
			macNull, macSrcNull      sql.NullString
			isPrimary                int
		)
		if err := addrRows.Scan(&devID, &ip, &family, &scope, &macNull, &macSrcNull, &isPrimary); err != nil {
			return nil, err
		}
		idx, ok := idxByID[devID]
		if !ok {
			continue
		}
		var msPtr *generated.MacSource
		if macSrcNull.Valid && generated.MacSource(macSrcNull.String).Valid() {
			ms := generated.MacSource(macSrcNull.String)
			msPtr = &ms
		}
		devices[idx].Addresses = append(devices[idx].Addresses, generated.DeviceAddress{
			Ip:        ip,
			Family:    generated.DeviceAddressFamily(family),
			Scope:     generated.DeviceAddressScope(scope),
			Mac:       nullStrPtr(macNull),
			MacSource: msPtr,
			IsPrimary: isPrimary != 0,
		})
	}
	if err := addrRows.Err(); err != nil {
		return nil, err
	}

	// Hydrate services[], open_ports[], and latest_measurement from each device's latest scan.
	// All rows of that scan share observed_at; id ASC reads the IPv4 rows before the IPv6 ones.
	obsRows, obsErr := tx.QueryContext(ctx, fmt.Sprintf(`
		SELECT device_id, rtt_ms, ttl, raw_json, observed_at
		FROM device_observations
		WHERE device_id IN (%s)
		ORDER BY observed_at DESC, id ASC`, placeholders), ids...)
	if obsErr == nil {
		defer func() { _ = obsRows.Close() }()
		latestObs := make(map[string]string, len(ids))
		payloads := make(map[int]*observationEnrichmentPayload, len(ids))
		for obsRows.Next() {
			var (
				devID   string
				rttNull sql.NullFloat64
				ttlNull sql.NullInt64
				rawNull sql.NullString
				obsStr  string
			)
			if err := obsRows.Scan(&devID, &rttNull, &ttlNull, &rawNull, &obsStr); err != nil {
				break
			}
			if latest, seen := latestObs[devID]; seen && latest != obsStr {
				continue
			}
			latestObs[devID] = obsStr
			idx, ok := idxByID[devID]
			if !ok {
				continue
			}
			if devices[idx].LatestMeasurement == nil && (rttNull.Valid || ttlNull.Valid) {
				var rttPtr *float32
				if rttNull.Valid {
					v := float32(rttNull.Float64)
					rttPtr = &v
				}
				var ttlPtr *int
				if ttlNull.Valid {
					v := int(ttlNull.Int64)
					ttlPtr = &v
				}
				measuredAt, _ := time.Parse(time.RFC3339Nano, obsStr)
				devices[idx].LatestMeasurement = &generated.DeviceMeasurement{
					RttMs:      rttPtr,
					Ttl:        ttlPtr,
					MeasuredAt: measuredAt.UTC(),
				}
			}
			var payload observationEnrichmentPayload
			if rawNull.String != "" && json.Unmarshal([]byte(rawNull.String), &payload) == nil {
				if payloads[idx] == nil {
					payloads[idx] = &observationEnrichmentPayload{}
				}
				payloads[idx].merge(payload)
			}
		}
		for idx, payload := range payloads {
			for _, sv := range payload.Services {
				proto := generated.DiscoveredServiceProtocol(sv.Protocol)
				if !proto.Valid() || sv.Port < 1 || sv.Port > 65535 {
					continue
				}
				devices[idx].Services = append(devices[idx].Services, generated.DiscoveredService{
					Protocol:    proto,
					ServiceType: sv.ServiceType,
					Port:        sv.Port,
					Name:        sv.Name,
				})
			}
			for _, op := range payload.OpenPorts {
				tr := generated.OpenPortTransport(op.Transport)
				if !tr.Valid() || op.Port < 1 || op.Port > 65535 {
					continue
				}
				devices[idx].OpenPorts = append(devices[idx].OpenPorts, generated.OpenPort{
					Port:        op.Port,
					Transport:   tr,
					ServiceHint: op.ServiceHint,
					Banner:      op.Banner,
				})
			}
		}
	}
	return devices, nil
}

func sanitizeMacSource(s string) string {
	switch strings.ToLower(strings.TrimSpace(s)) {
	case "arp", "ndp", "dhcp", "manual", "neighbor_table", "mdns_txt", "ssdp", "onvif", "pc_sync":
		return strings.ToLower(strings.TrimSpace(s))
	default:
		return ""
	}
}

func nullStrPtr(ns sql.NullString) *string {
	if !ns.Valid || ns.String == "" {
		return nil
	}
	v := ns.String
	return &v
}

func derefStr(p *string) string {
	if p == nil {
		return ""
	}
	return *p
}

func nonEmptyOrDefault(s, def string) string {
	if strings.TrimSpace(s) == "" {
		return def
	}
	return strings.TrimSpace(s)
}
