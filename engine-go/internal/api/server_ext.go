package api

import (
	"bytes"
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/netip"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"

	"netpulse/engine/internal/api/generated"
	"netpulse/engine/internal/discovery"
	"netpulse/engine/internal/fingerprint"
	"netpulse/engine/internal/storage"
	"netpulse/engine/internal/tools/camera_audit"
	"netpulse/engine/internal/tools/dns"
	"netpulse/engine/internal/tools/ping"
	"netpulse/engine/internal/tools/portscan"
	"netpulse/engine/internal/tools/traceroute"
	"netpulse/engine/internal/tools/wol"
)

// ToolsRunner abstracts Faz 3a diagnostic and Layer-1 camera audit engines so
// HTTP and E2E tests stay deterministic without external/multicast traffic.
type ToolsRunner interface {
	RunPing(ctx context.Context, req generated.PingToolRequest) (generated.PingToolReport, error)
	RunTraceroute(ctx context.Context, req generated.TracerouteToolRequest) (generated.TracerouteToolReport, error)
	RunDNS(ctx context.Context, req generated.DnsToolRequest) (generated.DnsToolReport, error)
	RunPortScan(ctx context.Context, req generated.PortScanToolRequest, allowedOnLink []netip.Prefix) (generated.PortScanToolReport, error)
	RunWoL(ctx context.Context, req generated.WolToolRequest) (generated.WolToolReport, error)
	RunCameraAudit(ctx context.Context, targets []camera_audit.Target, opts camera_audit.Options) (camera_audit.AuditReport, error)
}

// DefaultToolsRunner binds the real Faz 3a Go packages.
type DefaultToolsRunner struct {
	RulesPath string
}

func (d DefaultToolsRunner) RunPing(ctx context.Context, req generated.PingToolRequest) (generated.PingToolReport, error) {
	addr, err := netip.ParseAddr(strings.TrimSpace(req.Target))
	if err != nil {
		return generated.PingToolReport{}, fmt.Errorf("invalid target IP: %w", err)
	}
	opts := ping.Options{}
	if req.Count != nil {
		opts.Count = *req.Count
	}
	if req.TimeoutMs != nil {
		opts.Timeout = time.Duration(*req.TimeoutMs) * time.Millisecond
	}
	if req.IntervalMs != nil {
		iv := *req.IntervalMs
		if iv < 100 {
			iv = 100 // Safe anti-flood floor.
		}
		if iv > 5000 {
			iv = 5000
		}
		opts.Interval = time.Duration(iv) * time.Millisecond
	}
	if req.ScopeId != nil && *req.ScopeId > 0 {
		opts.ScopeID = uint32(*req.ScopeId)
	}
	opts.OnProgress = func(stage string, completed, total, found int, liveItem string) {
		ReportActivity(ctx, stage, completed, total, found, liveItem)
	}
	rep, err := ping.Run(ctx, addr, opts)
	if err != nil {
		return generated.PingToolReport{}, err
	}
	return generated.PingToolReport{
		Target:        rep.Target,
		Sent:          rep.Sent,
		Received:      rep.Received,
		PacketLossPct: float32(rep.PacketLossPct),
		MinMs:         f64ToF32Ptr(rep.MinMs),
		AvgMs:         f64ToF32Ptr(rep.AvgMs),
		MaxMs:         f64ToF32Ptr(rep.MaxMs),
		P50Ms:         f64ToF32Ptr(rep.P50Ms),
		P95Ms:         f64ToF32Ptr(rep.P95Ms),
		JitterMs:      f64ToF32Ptr(rep.JitterMs),
		JitterFormula: rep.JitterFormula,
		RttsMs:        f64SliceToF32(rep.RTTsMs),
		Notice:        rep.Notice,
	}, nil
}

func (d DefaultToolsRunner) RunTraceroute(ctx context.Context, req generated.TracerouteToolRequest) (generated.TracerouteToolReport, error) {
	addr, err := netip.ParseAddr(strings.TrimSpace(req.Target))
	if err != nil {
		return generated.TracerouteToolReport{}, fmt.Errorf("invalid target IP: %w", err)
	}
	opts := traceroute.Options{}
	if req.MaxHops != nil {
		opts.MaxHops = *req.MaxHops
	}
	if req.TimeoutMs != nil {
		opts.Timeout = time.Duration(*req.TimeoutMs) * time.Millisecond
	}
	opts.OnProgress = func(stage string, completed, total, found int, liveItem string) {
		ReportActivity(ctx, stage, completed, total, found, liveItem)
	}
	rep, err := traceroute.Run(ctx, addr, opts)
	if err != nil {
		return generated.TracerouteToolReport{}, err
	}
	hops := make([]generated.TracerouteHop, 0, len(rep.Hops))
	for _, h := range rep.Hops {
		hops = append(hops, generated.TracerouteHop{
			Ttl:         int(h.TTL),
			Responder:   h.Responder,
			RttMs:       f64ToF32Ptr(h.RTTMs),
			TimedOut:    h.TimedOut,
			ReachedDest: h.ReachedDest,
		})
	}
	return generated.TracerouteToolReport{
		Target:           rep.Target,
		TracerouteMode:   generated.TracerouteToolReportTracerouteMode(rep.TracerouteMode),
		Reached:          rep.Reached,
		Hops:             hops,
		ControlPlaneNote: rep.ControlPlaneNote,
	}, nil
}

func (d DefaultToolsRunner) RunDNS(ctx context.Context, req generated.DnsToolRequest) (generated.DnsToolReport, error) {
	timeout := 2 * time.Second
	if req.TimeoutMs != nil {
		timeout = time.Duration(*req.TimeoutMs) * time.Millisecond
	}
	recType := "A"
	if req.RecordType != nil && req.RecordType.Valid() {
		recType = string(*req.RecordType)
	}
	checkSec := req.CheckDnssec != nil && *req.CheckDnssec && len(req.Resolvers) > 0
	totalSteps := len(req.Resolvers)
	if checkSec {
		totalSteps += 2
	}
	baseFound := 0
	bench := dns.BenchmarkResolversWithProgress(ctx, req.Domain, recType, req.Resolvers, timeout, func(stage string, completed, _, found int, liveItem string) {
		baseFound = found
		ReportActivity(ctx, stage, completed, totalSteps, found, liveItem)
	})
	results := make([]generated.DnsResolverResult, 0, len(bench.Results))
	for _, r := range bench.Results {
		results = append(results, generated.DnsResolverResult{
			Resolver: r.Resolver,
			RttMs:    float32(r.RTTMs),
			Answers:  r.Answers,
			Rcode:    r.Rcode,
			Error:    r.Error,
		})
	}
	out := generated.DnsToolReport{
		Domain:     bench.Domain,
		Consistent: bench.Consistent,
		Results:    results,
	}
	if checkSec {
		validDom := derefStr(req.DnssecValidDomain)
		if validDom == "" {
			validDom = req.Domain
		}
		bogusDom := derefStr(req.DnssecBogusDomain)
		if bogusDom == "" {
			bogusDom = "dnssec-failed.org"
		}
		sec := dns.CheckDNSSECWithProgress(ctx, req.Resolvers[0], validDom, bogusDom, timeout, len(req.Resolvers), totalSteps, baseFound, func(stage string, completed, total, found int, liveItem string) {
			ReportActivity(ctx, stage, completed, total, found, liveItem)
		})
		var errPtr *string
		if sec.Error != "" {
			e := sec.Error
			errPtr = &e
		}
		out.Dnssec = &generated.DnssecResult{
			Resolver:    sec.Resolver,
			ValidDomain: sec.ValidDomain,
			BogusDomain: sec.BogusDomain,
			ValidAdBit:  sec.ValidADBit,
			ValidRcode:  sec.ValidRcode,
			BogusRcode:  sec.BogusRcode,
			Status:      generated.DnssecResultStatus(sec.Status),
			Error:       errPtr,
		}
	}
	return out, nil
}

func (d DefaultToolsRunner) RunPortScan(ctx context.Context, req generated.PortScanToolRequest, allowedOnLink []netip.Prefix) (generated.PortScanToolReport, error) {
	addr, err := netip.ParseAddr(strings.TrimSpace(req.Target))
	if err != nil {
		return generated.PortScanToolReport{}, fmt.Errorf("invalid target IP: %w", err)
	}
	opts := portscan.Options{
		Ports:                 req.Ports,
		AllowedOnLinkPrefixes: allowedOnLink,
	}
	if req.ExplicitExternalTarget != nil {
		opts.ExplicitExternalTarget = *req.ExplicitExternalTarget
	}
	if req.RateProfile != nil {
		switch *req.RateProfile {
		case generated.Gentle:
			opts.Concurrency = 8
			opts.InterProbeDelay = 10 * time.Millisecond
		case generated.Balanced:
			opts.Concurrency = 16
			opts.InterProbeDelay = 3 * time.Millisecond
		case generated.FastLan:
			opts.Concurrency = 32
			opts.InterProbeDelay = 0
		}
	}
	if req.Concurrency != nil {
		opts.Concurrency = *req.Concurrency
	}
	if req.TimeoutMs != nil {
		opts.Timeout = time.Duration(*req.TimeoutMs) * time.Millisecond
	}
	opts.OnProgress = func(stage string, completed, total, found int, liveItem string) {
		ReportActivity(ctx, stage, completed, total, found, liveItem)
	}
	rep, err := portscan.Scan(ctx, addr, opts)
	if err != nil {
		return generated.PortScanToolReport{}, err
	}
	outRes := make([]generated.PortScanPortResult, 0, len(rep.Results))
	for _, r := range rep.Results {
		var detPtr *string
		if r.Detail != "" {
			v := r.Detail
			detPtr = &v
		}
		outRes = append(outRes, generated.PortScanPortResult{
			Port:   r.Port,
			State:  generated.PortScanPortResultState(r.State),
			Detail: detPtr,
		})
	}
	return generated.PortScanToolReport{
		Target:  rep.Target,
		Results: outRes,
		Notice:  rep.Notice,
	}, nil
}

func (d DefaultToolsRunner) RunWoL(_ context.Context, req generated.WolToolRequest) (generated.WolToolReport, error) {
	pref, err := netip.ParsePrefix(strings.TrimSpace(req.InterfacePrefix))
	if err != nil {
		return generated.WolToolReport{}, fmt.Errorf("invalid interface_prefix: %w", err)
	}
	port := wol.DefaultWoLPort
	if req.Port != nil {
		port = *req.Port
	}
	res, err := wol.Send(pref, req.TargetMac, port, nil)
	if err != nil {
		return generated.WolToolReport{}, err
	}
	return generated.WolToolReport{
		TargetMac:         res.TargetMAC,
		DirectedBroadcast: res.DirectedBroadcast,
		Port:              res.Port,
		BytesSent:         res.BytesSent,
	}, nil
}

func (d DefaultToolsRunner) RunCameraAudit(ctx context.Context, targets []camera_audit.Target, opts camera_audit.Options) (camera_audit.AuditReport, error) {
	var (
		eng *fingerprint.RuleEngine
		err error
	)
	if strings.TrimSpace(d.RulesPath) != "" {
		eng, err = fingerprint.LoadRuleEngine(d.RulesPath)
	} else {
		eng, err = fingerprint.LoadDefaultRuleEngine()
	}
	if err != nil {
		return camera_audit.AuditReport{}, fmt.Errorf("load fingerprint rules: %w", err)
	}
	if opts.OnProgress == nil {
		opts.OnProgress = func(stage string, completed, total, found int, liveItem string) {
			ReportActivity(ctx, stage, completed, total, found, liveItem)
		}
	}
	return camera_audit.AuditTargets(ctx, eng, targets, opts)
}

func (s *Server) handleUpdateDevice(w http.ResponseWriter, r *http.Request) {
	rawID := strings.TrimSpace(r.PathValue("device_id"))
	if _, err := uuid.Parse(rawID); err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "invalid device_id UUID", nil)
		return
	}
	bodyBytes, err := io.ReadAll(http.MaxBytesReader(w, r.Body, 64*1024))
	if err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "invalid request body", nil)
		return
	}
	var rawMap map[string]json.RawMessage
	if err := json.Unmarshal(bodyBytes, &rawMap); err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "invalid JSON: "+err.Error(), nil)
		return
	}
	var req generated.UpdateDeviceRequest
	dec := json.NewDecoder(bytes.NewReader(bodyBytes))
	dec.DisallowUnknownFields()
	if err := dec.Decode(&req); err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "invalid update payload: "+err.Error(), nil)
		return
	}
	var trailing struct{}
	if err := dec.Decode(&trailing); !errors.Is(err, io.EOF) {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "invalid update payload: unexpected trailing data", nil)
		return
	}

	patch := storage.DevicePatch{
		AlertsMuted:   req.AlertsMuted,
		ProxyARPLabel: req.ProxyArpLabel,
	}
	if _, has := rawMap["custom_name"]; has {
		patch.HasCustomName = true
		patch.CustomName = req.CustomName
	}
	if req.TrustState != nil {
		if !req.TrustState.Valid() {
			writeAPIError(w, http.StatusBadRequest, generated.BadRequest, fmt.Sprintf("invalid trust_state: %q", *req.TrustState), nil)
			return
		}
		ts := string(*req.TrustState)
		patch.TrustState = &ts
	}

	if err := s.store.UpdateDevice(r.Context(), rawID, patch); err != nil {
		if errors.Is(err, storage.ErrDeviceNotFound) {
			writeAPIError(w, http.StatusNotFound, generated.NotFound, "device not found", nil)
			return
		}
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}

	tx, err := s.store.Reader().BeginTx(r.Context(), &sql.TxOptions{ReadOnly: true})
	if err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}
	defer func() { _ = tx.Rollback() }()
	dev, found, err := loadDeviceFollowingTombstoneTx(r.Context(), tx, rawID)
	if err != nil || !found {
		writeAPIError(w, http.StatusNotFound, generated.NotFound, "device not found", nil)
		return
	}
	_ = tx.Commit()
	writeJSON(w, http.StatusOK, dev)
}

func (s *Server) handleApproveGatewayBaseline(w http.ResponseWriter, r *http.Request) {
	networkID := strings.TrimSpace(r.PathValue("network_id"))
	if networkID == "" {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "missing network_id", nil)
		return
	}
	var req generated.ApproveGatewayBaselineRequest
	if err := decodeStrictJSON(w, r, &req); err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, err.Error(), nil)
		return
	}
	_, normMAC, err := wol.ParseTargetMAC(req.ApprovedGatewayMac)
	if err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "invalid approved_gateway_mac: "+err.Error(), nil)
		return
	}
	if err := s.store.ApproveGatewayBaseline(r.Context(), networkID, normMAC); err != nil {
		if errors.Is(err, storage.ErrNetworkNotFound) {
			writeAPIError(w, http.StatusNotFound, generated.NotFound, "network profile not found", nil)
			return
		}
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}

	var (
		connType, conf, subnet, wifiAccess, firstStr, lastStr string
		ssid, guid, gwIP, gwIPv6, baseMAC, curMAC             sql.NullString
	)
	err = s.store.Reader().QueryRowContext(r.Context(), `
		SELECT connection_type, ssid_hmac, identity_confidence, interface_guid,
		       subnet, gateway_ip, gateway_ipv6, approved_gateway_mac_baseline,
		       current_gateway_mac, wifi_ssid_access, first_seen_at, last_seen_at
		FROM network_profiles WHERE network_id = ?`, networkID).Scan(
		&connType, &ssid, &conf, &guid,
		&subnet, &gwIP, &gwIPv6, &baseMAC,
		&curMAC, &wifiAccess, &firstStr, &lastStr,
	)
	if err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}
	firstAt, _ := time.Parse(time.RFC3339Nano, firstStr)
	lastAt, _ := time.Parse(time.RFC3339Nano, lastStr)
	writeJSON(w, http.StatusOK, generated.NetworkProfile{
		NetworkId:                  networkID,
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

func (s *Server) handleExportStorage(w http.ResponseWriter, r *http.Request) {
	// Never accept arbitrary file paths in POST /storage/export.
	if r.Body != nil {
		raw, err := io.ReadAll(http.MaxBytesReader(w, r.Body, 4096))
		if err != nil {
			writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "export accepts no file path parameters", nil)
			return
		}
		trimmed := strings.TrimSpace(string(raw))
		if trimmed != "" && trimmed != "{}" {
			writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "export does not accept arbitrary parameters or file paths", nil)
			return
		}
	}
	data, err := s.store.ExportJSON(r.Context())
	if err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write(data)
}

func (s *Server) handlePreviewPurgeStorage(w http.ResponseWriter, r *http.Request) {
	policy := storage.DefaultRetentionPolicy()
	if raw := strings.TrimSpace(r.URL.Query().Get("standard_days")); raw != "" {
		v, err := strconv.Atoi(raw)
		if err != nil || v < 1 {
			writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "invalid standard_days", nil)
			return
		}
		policy.StandardDays = v
	}
	if raw := strings.TrimSpace(r.URL.Query().Get("random_mac_days")); raw != "" {
		v, err := strconv.Atoi(raw)
		if err != nil || v < 1 {
			writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "invalid random_mac_days", nil)
			return
		}
		policy.RandomMACDays = v
	}
	prev, err := s.store.PreviewPurge(r.Context(), s.nowFn().UTC(), policy)
	if err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}
	writeJSON(w, http.StatusOK, generated.PurgePreview{
		StandardCutoff:        prev.StandardCutoff,
		RandomMacCutoff:       prev.RandomMACCutoff,
		ExpiredEvents:         prev.ExpiredEvents,
		ExpiredObservations:   prev.ExpiredObservations,
		ExpiredScanRuns:       prev.ExpiredScanRuns,
		ExpiredCameraFindings: prev.ExpiredCameraFindings,
		ExpiredRandomDevices:  prev.ExpiredRandomDevices,
		ExpiredBackupFiles:    prev.ExpiredBackupFiles,
		RetainedBackupFiles:   prev.RetainedBackupFiles,
		RetainedTablesNote:    prev.RetainedTablesNote,
	})
}

func (s *Server) handlePurgeStorage(w http.ResponseWriter, r *http.Request) {
	var req generated.PurgeStorageRequest
	if err := decodeStrictJSON(w, r, &req); err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "invalid purge request: "+err.Error(), nil)
		return
	}
	if !bool(req.Confirm) {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "confirm=true is required to purge storage", nil)
		return
	}
	policy := storage.DefaultRetentionPolicy()
	if req.StandardDays != nil {
		if *req.StandardDays < 1 {
			writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "standard_days must be >= 1", nil)
			return
		}
		policy.StandardDays = *req.StandardDays
	}
	if req.RandomMacDays != nil {
		if *req.RandomMacDays < 1 {
			writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "random_mac_days must be >= 1", nil)
			return
		}
		policy.RandomMACDays = *req.RandomMacDays
	}
	delBackups := req.DeleteBackups != nil && *req.DeleteBackups
	rep, err := s.store.Purge(r.Context(), s.nowFn().UTC(), policy, delBackups)
	if err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}
	writeJSON(w, http.StatusOK, generated.PurgeReport{
		ExecutedAt:           rep.ExecutedAt,
		StandardCutoff:       rep.StandardCutoff,
		RandomMacCutoff:      rep.RandomMACCutoff,
		DeletedEvents:         rep.DeletedEvents,
		DeletedObservations:   rep.DeletedObservations,
		DeletedScanRuns:       rep.DeletedScanRuns,
		DeletedCameraFindings: rep.DeletedCameraFindings,
		DeletedRandomDevices:  rep.DeletedRandomDevices,
		DeletedBackupFiles:   rep.DeletedBackupFiles,
		RetainedBackupFiles:  rep.RetainedBackupFiles,
		RetainedTablesNote:   rep.RetainedTablesNote,
	})
}

func (s *Server) handleRunCameraAudit(w http.ResponseWriter, r *http.Request) {
	var req generated.RunCameraAuditRequest
	if err := decodeStrictJSON(w, r, &req); err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "invalid camera-audit request: "+err.Error(), nil)
		return
	}
	if req.TargetIps != nil && len(*req.TargetIps) > 64 {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "target_ips cannot exceed 64 addresses", nil)
		return
	}

	// Enforce valid v1.0.0 contract layer scope (all 5 Layer-1 LAN layers are wired).
	allSupportedLayers := []string{"mdns", "ssdp", "onvif", "port_probe", "http_rtsp_banner"}
	supportedLayers := allSupportedLayers
	if req.Layers != nil && len(*req.Layers) > 0 {
		selected := make([]string, 0, len(*req.Layers))
		seenLayer := make(map[string]bool, len(*req.Layers))
		for _, l := range *req.Layers {
			if !l.Valid() {
				writeAPIError(w, http.StatusBadRequest, generated.BadRequest,
					fmt.Sprintf("unsupported camera audit layer: %q", l),
					map[string]any{"reason": "unsupported_layers", "supported_layers": allSupportedLayers})
				return
			}
			ls := string(l)
			if !seenLayer[ls] {
				seenLayer[ls] = true
				selected = append(selected, ls)
			}
		}
		supportedLayers = selected
	}

	allowedPrefixes := s.activeOnLinkPrefixes(r.Context())
	if len(allowedPrefixes) == 0 {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest,
			"no active on-link IPv4 interface scope available for camera audit",
			map[string]any{"reason": "no_on_link_scope"})
		return
	}

	netID := strings.TrimSpace(derefStr(req.NetworkId))
	if netID == "" {
		netID = s.latestNetworkID(r.Context())
	}
	if netID == "" {
		netID = "unknown"
	}

	// Load muted fingerprint keys for device_id == null suppression.
	muted := map[string]bool{}
	mRows, _ := s.store.Reader().QueryContext(r.Context(), "SELECT fingerprint_key FROM muted_fingerprints")
	if mRows != nil {
		for mRows.Next() {
			var k string
			if mRows.Scan(&k) == nil {
				muted[k] = true
			}
		}
		_ = mRows.Close()
	}

	layerEnabled := func(name string) bool {
		for _, l := range supportedLayers {
			if l == name {
				return true
			}
		}
		return false
	}
	wantPortProbe := layerEnabled("port_probe")
	vendorCamPorts := []int{}
	if wantPortProbe {
		vendorCamPorts = []int{37777, 34567}
	}

	targets := make([]camera_audit.Target, 0)
	if req.TargetIps != nil {
		for _, ipStr := range *req.TargetIps {
			addr, err := netip.ParseAddr(strings.TrimSpace(ipStr))
			if err != nil {
				writeAPIError(w, http.StatusBadRequest, generated.BadRequest, fmt.Sprintf("invalid target IP: %q", ipStr), nil)
				return
			}
			targets = append(targets, camera_audit.Target{
				IP:          addr,
				TrustState:  "unknown",
				RTSPPorts:   []int{554, 8554},
				HTTPPorts:   []int{80, 8080, 8000, 8899},
				VendorPorts: vendorCamPorts,
			})
		}
	}

	storedNetDeviceCount := 0
	_ = s.store.Reader().QueryRowContext(r.Context(),
		"SELECT COUNT(*) FROM devices WHERE merged_into IS NULL AND network_id = ?",
		netID,
	).Scan(&storedNetDeviceCount)

	// When target_ips is omitted, audit up to 64 active/known IPv4 hosts from the current network
	// instead of running 0 targets in 0 ms and falsely flagging client isolation.
	if len(targets) == 0 && storedNetDeviceCount > 0 {
		tRows, tErr := s.store.Reader().QueryContext(r.Context(), `
			SELECT d.device_id, da.ip, d.primary_mac, da.mac_source, d.vendor, d.trust_state
			FROM devices d
			JOIN device_addresses da ON da.device_id = d.device_id AND da.family = 'ipv4'
			WHERE d.merged_into IS NULL AND d.network_id = ? AND d.status IN ('online', 'stale')
			ORDER BY da.is_primary DESC, d.last_seen_at DESC
			LIMIT 64`, netID)
		if tErr == nil {
			seenIP := map[string]bool{}
			for tRows.Next() {
				var devID, ipStr, trustState string
				var macNull, macSrcNull, vendorNull sql.NullString
				if tRows.Scan(&devID, &ipStr, &macNull, &macSrcNull, &vendorNull, &trustState) != nil {
					continue
				}
				if seenIP[ipStr] {
					continue
				}
				addr, pErr := netip.ParseAddr(strings.TrimSpace(ipStr))
				if pErr != nil || !addr.Is4() {
					continue
				}
				seenIP[ipStr] = true
				devIDCopy := devID
				targets = append(targets, camera_audit.Target{
					DeviceID:    &devIDCopy,
					IP:          addr,
					MAC:         nullStrPtr(macNull),
					MACSource:   nullStrPtr(macSrcNull),
					Vendor:      vendorNull.String,
					TrustState:  trustState,
					RTSPPorts:   []int{554, 8554},
					HTTPPorts:   []int{80, 8080, 8000, 8899},
					VendorPorts: vendorCamPorts,
				})
			}
			_ = tRows.Close()
		}
	}

	// Hydrate cached mDNS/SSDP/ONVIF/open_ports metadata from the latest scan's device_observations
	// for any target matching a known device_id (so scan enrichment feeds directly into camera audit).
	if len(targets) > 0 && (layerEnabled("mdns") || layerEnabled("ssdp") || layerEnabled("onvif") || wantPortProbe) {
		for i := range targets {
			if targets[i].DeviceID == nil || *targets[i].DeviceID == "" {
				continue
			}
			payload, err := s.latestScanEvidence(r.Context(), *targets[i].DeviceID)
			if err != nil {
				s.logger.Warn("failed to load stored scan evidence",
					"event", "scan_evidence_load_error", "device_id", *targets[i].DeviceID, "err", err.Error())
				continue
			}
			if layerEnabled("mdns") && len(payload.MDNSServices) > 0 {
				targets[i].MDNSServices = append(targets[i].MDNSServices, payload.MDNSServices...)
			}
			if layerEnabled("ssdp") && payload.SSDPDeclared != "" {
				targets[i].SSDPDeclaredText = payload.SSDPDeclared
			}
			if layerEnabled("onvif") {
				if payload.ONVIFProbeMatch {
					targets[i].ONVIFProbeMatch = true
				}
				if len(payload.ONVIFScopes) > 0 {
					targets[i].ONVIFScopes = append(targets[i].ONVIFScopes, payload.ONVIFScopes...)
				}
			}
			if wantPortProbe && len(payload.OpenPorts) > 0 {
				for _, op := range payload.OpenPorts {
					targets[i].ExtraOpenPorts = append(targets[i].ExtraOpenPorts, op.Port)
				}
			}
		}
	}

	auditTimeout := 400 * time.Millisecond
	interDelay := 5 * time.Millisecond
	concurrency := 10
	if req.RateProfile != nil {
		if !req.RateProfile.Valid() {
			writeAPIError(w, http.StatusBadRequest, generated.BadRequest, fmt.Sprintf("invalid rate_profile: %q", *req.RateProfile), nil)
			return
		}
		switch *req.RateProfile {
		case generated.Gentle:
			auditTimeout = 450 * time.Millisecond
			interDelay = 15 * time.Millisecond
			concurrency = 6
		case generated.FastLan:
			auditTimeout = 350 * time.Millisecond
			interDelay = 0
			concurrency = 18
		}
	}
	observedDevices := len(targets)
	if storedNetDeviceCount > observedDevices {
		observedDevices = storedNetDeviceCount
	}
	opts := camera_audit.Options{
		SSRFPolicy: discovery.SSRFPolicy{
			AllowedOnLinkPrefixes: allowedPrefixes,
			Timeout:               auditTimeout,
		},
		Timeout:              auditTimeout,
		InterTargetDelay:     interDelay,
		Concurrency:          concurrency,
		Layers:               supportedLayers,
		MutedFingerprintKeys: muted,
		ObservedOtherDevices: observedDevices,
	}

	totalSteps := len(targets)
	if totalSteps == 0 {
		totalSteps = len(supportedLayers)
	}
	estMaxMs := int64(500) + (int64(totalSteps)*6*int64(auditTimeout/time.Millisecond))/int64(concurrency) + 1000
	actCtx, _, finish := s.activity.begin(r.Context(), generated.CameraAudit, "preparing", totalSteps, 500, estMaxMs)
	auditRep, err := s.tools.RunCameraAudit(actCtx, targets, opts)
	if err != nil {
		if errors.Is(err, context.Canceled) || actCtx.Err() != nil {
			finish(true, "Kamera denetimi durduruldu.")
			writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "camera audit cancelled", map[string]any{"reason": "cancelled"})
			return
		}
		finish(false, err.Error())
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}
	finish(false, fmt.Sprintf("%d bulgu", len(auditRep.Findings)))

	now := s.nowFn().UTC()
	nowStr := now.Format(time.RFC3339Nano)
	apiFindings := make([]generated.CameraAuditFinding, 0, len(auditRep.Findings))

	type pendingCameraEvent struct {
		devID      string
		trustState string
		fpKey      string
		riskLevel  string
	}
	var pendingEvents []pendingCameraEvent

	tx, err := s.store.Writer().BeginTx(r.Context(), nil)
	if err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, "begin camera findings tx: "+err.Error(), nil)
		return
	}
	defer func() { _ = tx.Rollback() }()

	for _, f := range auditRep.Findings {
		findingID := uuid.New()
		evJSONBytes, err := json.Marshal(f.Evidence)
		if err != nil {
			writeAPIError(w, http.StatusInternalServerError, generated.InternalError, "marshal camera evidence: "+err.Error(), nil)
			return
		}
		var devIDPtr *uuid.UUID
		trustState := "unknown"
		if f.DeviceID != nil && *f.DeviceID != "" {
			if parsed, pErr := uuid.Parse(*f.DeviceID); pErr == nil {
				devIDPtr = &parsed
			}
			_ = tx.QueryRowContext(r.Context(),
				"SELECT trust_state FROM devices WHERE device_id = ?", *f.DeviceID,
			).Scan(&trustState)
		}
		macSrc := sanitizeMacSource(derefStr(f.MACSource))
		var macSrcSQL any
		if macSrc != "" {
			macSrcSQL = macSrc
		}
		var devIDSQL any
		if f.DeviceID != nil && *f.DeviceID != "" {
			devIDSQL = *f.DeviceID
		}
		var fpWatchSQL any
		var fpWatchPtr *string
		if f.FalsePositiveWatchNote != "" {
			fpWatchSQL = f.FalsePositiveWatchNote
			v := f.FalsePositiveWatchNote
			fpWatchPtr = &v
		}
		if _, err := tx.ExecContext(r.Context(), `
			INSERT INTO camera_findings (
				finding_id, network_id, device_id, fingerprint_key, source_layer,
				risk_level, heuristic_score, calibrated_confidence, ip, mac, mac_source,
				evidence_json, client_isolation_detected, false_positive_watch_note, observed_at
			) VALUES (?, ?, ?, ?, 'lan', ?, ?, NULL, ?, ?, ?, ?, ?, ?, ?)`,
			findingID.String(), netID, devIDSQL, f.FingerprintKey,
			f.RiskLevel, f.HeuristicScore, f.IP, f.MAC, macSrcSQL,
			string(evJSONBytes), boolToIntLocal(f.ClientIsolationDetected), fpWatchSQL, nowStr,
		); err != nil {
			writeAPIError(w, http.StatusInternalServerError, generated.InternalError, "persist camera finding: "+err.Error(), nil)
			return
		}

		// Queue camera_device_detected ONLY when trust_state == unknown and not muted by fingerprint_key.
		if f.EmitsCameraEvent && !f.SuppressedByMuteKey && trustState == "unknown" {
			devIDStr := ""
			if f.DeviceID != nil {
				devIDStr = *f.DeviceID
			}
			pendingEvents = append(pendingEvents, pendingCameraEvent{
				devID:      devIDStr,
				trustState: trustState,
				fpKey:      f.FingerprintKey,
				riskLevel:  f.RiskLevel,
			})
		}

		evItems := make([]generated.EvidenceItem, 0, len(f.Evidence))
		for _, e := range f.Evidence {
			evItems = append(evItems, generated.EvidenceItem{
				Code:   e.Code,
				Layer:  generated.EvidenceItemLayerLan,
				Weight: float32(e.Weight),
				Detail: e.Detail,
			})
		}
		var msPtr *generated.MacSource
		if macSrc != "" && generated.MacSource(macSrc).Valid() {
			ms := generated.MacSource(macSrc)
			msPtr = &ms
		}
		fpKey := f.FingerprintKey
		apiFindings = append(apiFindings, generated.CameraAuditFinding{
			FindingId:               findingID,
			SourceLayer:             generated.CameraAuditFindingSourceLayerLan,
			RiskLevel:               generated.CameraAuditFindingRiskLevel(f.RiskLevel),
			HeuristicScore:          float32(f.HeuristicScore),
			CalibratedConfidence:    nil,
			DeviceId:                devIDPtr,
			Ip:                      f.IP,
			Mac:                     f.MAC,
			MacSource:               msPtr,
			SsidOrBleName:           nil,
			RssiDbm:                 nil,
			Evidence:                evItems,
			ClientIsolationDetected: f.ClientIsolationDetected,
			ObservedAt:              now,
			FingerprintKey:          &fpKey,
			FalsePositiveWatchNote:  fpWatchPtr,
		})
	}
	if err := tx.Commit(); err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, "commit camera findings: "+err.Error(), nil)
		return
	}

	// Emit queued events AFTER committing the writer transaction (single-writer SQLite pool).
	for _, pe := range pendingEvents {
		if ev, ok, eErr := s.monitor.EmitCameraDetected(r.Context(), netID, pe.devID, pe.trustState, pe.fpKey, pe.riskLevel, now); eErr == nil && ok {
			s.PublishEvent(ev)
		}
	}

	var latestSeq int64
	_ = s.store.Reader().QueryRowContext(r.Context(), "SELECT COALESCE(MAX(seq), 0) FROM events").Scan(&latestSeq)
	writeJSON(w, http.StatusOK, generated.CameraAuditReport{
		SnapshotSeq:             latestSeq,
		NetworkId:               netID,
		ClientIsolationDetected: auditRep.ClientIsolationDetected,
		Findings:                apiFindings,
		EvaluatedAt:             now,
	})
}

func (s *Server) handleToolPing(w http.ResponseWriter, r *http.Request) {
	var req generated.PingToolRequest
	if err := decodeStrictJSON(w, r, &req); err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, err.Error(), nil)
		return
	}
	if req.Count != nil && (*req.Count < 1 || *req.Count > 50) {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "count must be between 1 and 50", nil)
		return
	}
	if req.TimeoutMs != nil && (*req.TimeoutMs < 100 || *req.TimeoutMs > 5000) {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "timeout_ms must be between 100 and 5000", nil)
		return
	}
	if req.IntervalMs != nil && (*req.IntervalMs < 100 || *req.IntervalMs > 5000) {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "interval_ms must be between 100 and 5000", nil)
		return
	}
	if req.ScopeId != nil && *req.ScopeId < 0 {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "scope_id must be >= 0", nil)
		return
	}
	count := 4
	if req.Count != nil {
		count = *req.Count
	}
	timeoutMs := int64(1000)
	if req.TimeoutMs != nil {
		timeoutMs = int64(*req.TimeoutMs)
	}
	intervalMs := int64(250)
	if req.IntervalMs != nil {
		intervalMs = int64(*req.IntervalMs)
	}
	estMin := int64(count-1)*intervalMs + int64(count)*15
	estMax := int64(count-1)*intervalMs + int64(count)*timeoutMs
	actCtx, _, finish := s.activity.begin(r.Context(), generated.Ping, "probing", count, estMin, estMax)
	rep, err := s.tools.RunPing(actCtx, req)
	if err != nil {
		cancelled := errors.Is(err, context.Canceled) || actCtx.Err() != nil
		finish(cancelled, err.Error())
		reason := ""
		if cancelled {
			reason = "cancelled"
		}
		var det map[string]any
		if reason != "" {
			det = map[string]any{"reason": reason}
		}
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, err.Error(), det)
		return
	}
	finish(false, fmt.Sprintf("%d/%d yanıt", rep.Received, rep.Sent))
	writeJSON(w, http.StatusOK, rep)
}

func (s *Server) handleToolTraceroute(w http.ResponseWriter, r *http.Request) {
	var req generated.TracerouteToolRequest
	if err := decodeStrictJSON(w, r, &req); err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, err.Error(), nil)
		return
	}
	if req.MaxHops != nil && (*req.MaxHops < 1 || *req.MaxHops > 30) {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "max_hops must be between 1 and 30", nil)
		return
	}
	if req.TimeoutMs != nil && (*req.TimeoutMs < 100 || *req.TimeoutMs > 5000) {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "timeout_ms must be between 100 and 5000", nil)
		return
	}
	maxHops := 20
	if req.MaxHops != nil {
		maxHops = *req.MaxHops
	}
	timeoutMs := int64(700)
	if req.TimeoutMs != nil {
		timeoutMs = int64(*req.TimeoutMs)
	}
	estMax := int64(maxHops) * timeoutMs
	actCtx, _, finish := s.activity.begin(r.Context(), generated.Traceroute, "tracing", maxHops, 500, estMax)
	rep, err := s.tools.RunTraceroute(actCtx, req)
	if err != nil {
		cancelled := errors.Is(err, context.Canceled) || actCtx.Err() != nil
		finish(cancelled, err.Error())
		var det map[string]any
		if cancelled {
			det = map[string]any{"reason": "cancelled"}
		}
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, err.Error(), det)
		return
	}
	finish(false, fmt.Sprintf("%d hop", len(rep.Hops)))
	writeJSON(w, http.StatusOK, rep)
}

func (s *Server) handleToolDNS(w http.ResponseWriter, r *http.Request) {
	var req generated.DnsToolRequest
	if err := decodeStrictJSON(w, r, &req); err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, err.Error(), nil)
		return
	}
	if strings.TrimSpace(req.Domain) == "" || len(req.Resolvers) == 0 {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "domain and at least one resolver are required", nil)
		return
	}
	if req.TimeoutMs != nil && (*req.TimeoutMs < 100 || *req.TimeoutMs > 5000) {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "timeout_ms must be between 100 and 5000", nil)
		return
	}
	if req.RecordType != nil && !req.RecordType.Valid() {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, fmt.Sprintf("invalid record_type: %q", *req.RecordType), nil)
		return
	}
	for _, res := range req.Resolvers {
		if err := validateDNSResolverEndpoint(res); err != nil {
			writeAPIError(w, http.StatusBadRequest, generated.BadRequest, err.Error(), nil)
			return
		}
	}
	timeoutMs := int64(2000)
	if req.TimeoutMs != nil {
		timeoutMs = int64(*req.TimeoutMs)
	}
	total := len(req.Resolvers)
	if req.CheckDnssec != nil && *req.CheckDnssec {
		total += 2
	}
	actCtx, _, finish := s.activity.begin(r.Context(), generated.Dns, "resolving", total, int64(total)*40, int64(total)*timeoutMs)
	rep, err := s.tools.RunDNS(actCtx, req)
	if err != nil {
		cancelled := errors.Is(err, context.Canceled) || actCtx.Err() != nil
		finish(cancelled, err.Error())
		var det map[string]any
		if cancelled {
			det = map[string]any{"reason": "cancelled"}
		}
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, err.Error(), det)
		return
	}
	finish(false, fmt.Sprintf("%d çözücü", len(rep.Results)))
	writeJSON(w, http.StatusOK, rep)
}

func (s *Server) handleToolPortScan(w http.ResponseWriter, r *http.Request) {
	var req generated.PortScanToolRequest
	if err := decodeStrictJSON(w, r, &req); err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, err.Error(), nil)
		return
	}
	if len(req.Ports) == 0 {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "at least one port is required", nil)
		return
	}
	for _, p := range req.Ports {
		if p < 1 || p > 65535 {
			writeAPIError(w, http.StatusBadRequest, generated.BadRequest, fmt.Sprintf("invalid port %d: must be between 1 and 65535", p), nil)
			return
		}
	}
	if req.Concurrency != nil && (*req.Concurrency < 1 || *req.Concurrency > 32) {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "concurrency must be between 1 and 32", nil)
		return
	}
	if req.TimeoutMs != nil && (*req.TimeoutMs < 50 || *req.TimeoutMs > 5000) {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "timeout_ms must be between 50 and 5000", nil)
		return
	}
	if req.RateProfile != nil && !req.RateProfile.Valid() {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, fmt.Sprintf("invalid rate_profile: %q", *req.RateProfile), nil)
		return
	}
	if len(req.Ports) > 64 && (req.HighRiskConfirmed == nil || !*req.HighRiskConfirmed) {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest,
			"high_risk_confirmation_required: scanning more than 64 ports requires high_risk_confirmed=true",
			map[string]any{"reason": "high_risk_confirmation_required", "port_count": len(req.Ports)})
		return
	}
	conc := int64(16)
	if req.RateProfile != nil {
		switch *req.RateProfile {
		case generated.Gentle:
			conc = 8
		case generated.FastLan:
			conc = 32
		}
	}
	if req.Concurrency != nil {
		conc = int64(*req.Concurrency)
	}
	timeoutMs := int64(350)
	if req.TimeoutMs != nil {
		timeoutMs = int64(*req.TimeoutMs)
	}
	estMin := (int64(len(req.Ports)) * 15) / conc
	if estMin < 200 {
		estMin = 200
	}
	estMax := (int64(len(req.Ports))*timeoutMs)/conc + 500
	prefixes := s.activeOnLinkPrefixes(r.Context())
	actCtx, _, finish := s.activity.begin(r.Context(), generated.Portscan, "scanning", len(req.Ports), estMin, estMax)
	rep, err := s.tools.RunPortScan(actCtx, req, prefixes)
	if err != nil {
		cancelled := errors.Is(err, context.Canceled) || actCtx.Err() != nil
		finish(cancelled, err.Error())
		if cancelled {
			writeAPIError(w, http.StatusBadRequest, generated.BadRequest, err.Error(),
				map[string]any{"reason": "cancelled"})
			return
		}
		if errors.Is(err, portscan.ErrExternalTargetDenied) {
			writeAPIError(w, http.StatusBadRequest, generated.BadRequest, err.Error(),
				map[string]any{"reason": "explicit_external_target_required"})
			return
		}
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, err.Error(), nil)
		return
	}
	openCnt := 0
	for _, pr := range rep.Results {
		if pr.State == generated.Open {
			openCnt++
		}
	}
	finish(false, fmt.Sprintf("%d açık port", openCnt))
	writeJSON(w, http.StatusOK, rep)
}

func (s *Server) handleToolWoL(w http.ResponseWriter, r *http.Request) {
	var req generated.WolToolRequest
	if err := decodeStrictJSON(w, r, &req); err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, err.Error(), nil)
		return
	}
	if req.Port != nil && (*req.Port < 1 || *req.Port > 65535) {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "port must be between 1 and 65535", nil)
		return
	}
	rep, err := s.tools.RunWoL(r.Context(), req)
	if err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, err.Error(), nil)
		return
	}
	writeJSON(w, http.StatusOK, rep)
}

// activeOnLinkPrefixes resolves verified RFC1918/link-local IPv4 prefixes strictly from
// currently active network adapters (never from historical network_profiles rows).
func (s *Server) activeOnLinkPrefixes(ctx context.Context) []netip.Prefix {
	prober, ok := s.scanner.(OnLinkPrefixProber)
	if !ok {
		return nil
	}
	raw := prober.ActiveOnLinkPrefixes(ctx)
	var out []netip.Prefix
	seen := make(map[netip.Prefix]bool)
	for _, p := range raw {
		if !p.IsValid() || !p.Addr().Is4() {
			continue
		}
		m := p.Masked()
		if !discovery.IsPrivateOrLinkLocalPrefix(m) {
			continue
		}
		if !seen[m] {
			seen[m] = true
			out = append(out, m)
		}
	}
	return out
}

// validateDNSResolverEndpoint allows public and local DNS resolvers (e.g., 1.1.1.1, 8.8.8.8)
// on port 53 (implicit or explicit), while permitting ephemeral ports only on loopback for tests/local stubs.
func validateDNSResolverEndpoint(raw string) error {
	t := strings.TrimSpace(raw)
	if t == "" {
		return errors.New("resolver cannot be empty")
	}
	// Bare IP address (IPv4 or IPv6) implies port 53.
	if _, err := netip.ParseAddr(t); err == nil {
		return nil
	}
	// Check host:port form.
	if host, portStr, err := net.SplitHostPort(t); err == nil {
		port, pErr := strconv.Atoi(portStr)
		if pErr != nil || port < 1 || port > 65535 {
			return fmt.Errorf("invalid resolver port in %q", raw)
		}
		if port == 53 {
			return nil
		}
		if addr, aErr := netip.ParseAddr(host); aErr == nil && addr.IsLoopback() {
			return nil
		}
		return fmt.Errorf("non-loopback DNS resolver %q must use port 53", raw)
	}
	// Bare hostname (without port) implies port 53.
	if strings.ContainsAny(t, " \t\r\n/") {
		return fmt.Errorf("invalid DNS resolver %q", raw)
	}
	return nil
}

func decodeStrictJSON(w http.ResponseWriter, r *http.Request, dst any) error {
	dec := json.NewDecoder(http.MaxBytesReader(w, r.Body, 64*1024))
	dec.DisallowUnknownFields()
	if err := dec.Decode(dst); err != nil {
		return fmt.Errorf("invalid JSON: %w", err)
	}
	var trailing struct{}
	if err := dec.Decode(&trailing); !errors.Is(err, io.EOF) {
		return errors.New("invalid JSON: unexpected trailing data")
	}
	return nil
}

func f64ToF32Ptr(v *float64) *float32 {
	if v == nil {
		return nil
	}
	f := float32(*v)
	return &f
}

func f64SliceToF32(in []float64) []float32 {
	out := make([]float32, len(in))
	for i, v := range in {
		out[i] = float32(v)
	}
	return out
}

func boolToIntLocal(v bool) int {
	if v {
		return 1
	}
	return 0
}

// latestScanEvidence combines the stored evidence of every address the device had in its
// latest scan.
func (s *Server) latestScanEvidence(ctx context.Context, deviceID string) (observationEnrichmentPayload, error) {
	var merged observationEnrichmentPayload
	rows, err := s.store.Reader().QueryContext(ctx, `
		SELECT raw_json FROM device_observations
		WHERE device_id = ?1 AND raw_json IS NOT NULL AND observed_at = (
			SELECT MAX(observed_at) FROM device_observations WHERE device_id = ?1 AND raw_json IS NOT NULL
		)
		ORDER BY id ASC`, deviceID)
	if err != nil {
		return merged, err
	}
	defer func() { _ = rows.Close() }()
	for rows.Next() {
		var raw string
		if err := rows.Scan(&raw); err != nil {
			return merged, err
		}
		var payload observationEnrichmentPayload
		if json.Unmarshal([]byte(raw), &payload) == nil {
			merged.merge(payload)
		}
	}
	return merged, rows.Err()
}
