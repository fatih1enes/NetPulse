package camera_audit

import (
	"bufio"
	"context"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/netip"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"netpulse/engine/internal/discovery"
	"netpulse/engine/internal/fingerprint"
)

// DefaultCameraPorts lists spec §2.B Layer-1 LAN camera/NVR candidate ports.
var DefaultCameraPorts = []int{554, 8554, 80, 8080, 8000, 8899, 37777, 34567}

// Target describes a single LAN host evaluated by Layer-1 camera_audit.
type Target struct {
	DeviceID         *string
	IP               netip.Addr
	MAC              *string
	MACSource        *string
	Vendor           string
	TrustState       string // unknown, known, ignored
	ONVIFProbeMatch  bool
	ONVIFScopes      []string
	MDNSServices     []string
	SSDPDeclaredText string
	RTSPPorts        []int
	HTTPPorts        []int
	VendorPorts      []int
	ExtraOpenPorts   []int
}

// Finding is the structured Layer-1 audit result for one target.
type Finding struct {
	SourceLayer             string                 `json:"source_layer"`
	RiskLevel               string                 `json:"risk_level"`
	Category                string                 `json:"category"`
	HeuristicScore          float64                `json:"heuristic_score"`
	CalibratedConfidence    *float64               `json:"calibrated_confidence"` // Always nil until real labeled set passes
	DeviceID                *string                `json:"device_id"`
	FingerprintKey          string                 `json:"fingerprint_key"`
	IP                      string                 `json:"ip"`
	MAC                     *string                `json:"mac"`
	MACSource               *string                `json:"mac_source"`
	Evidence                []fingerprint.Evidence `json:"evidence"`
	EmitsCameraEvent        bool                   `json:"emits_camera_device_detected"`
	SuppressedByMuteKey     bool                   `json:"suppressed_by_mute_key"`
	ClientIsolationDetected bool                   `json:"client_isolation_detected"`
	FalsePositiveWatchNote  string                 `json:"false_positive_watch_note,omitempty"`
}

// AuditReport summarizes a Layer-1 camera_audit pass.
type AuditReport struct {
	RuleVersion             string    `json:"rule_version"`
	ClientIsolationDetected bool      `json:"client_isolation_detected"`
	Findings                []Finding `json:"findings"`
	ResponsibleUseNotice    string    `json:"responsible_use_notice"`
	OfflineCameraNotice     string    `json:"offline_camera_notice"`
}

// Options configures SSRF-safe, rate-limited Layer-1 probes (zero credential attempts).
type Options struct {
	SSRFPolicy           discovery.SSRFPolicy
	Timeout              time.Duration
	InterTargetDelay     time.Duration
	Concurrency          int      // Bounded target worker pool (default 6, capped at 24)
	Layers               []string // Optional subset: mdns, ssdp, onvif, port_probe, http_rtsp_banner; empty=all
	MutedFingerprintKeys map[string]bool
	ObservedOtherDevices int // Used to flag client_isolation_detected when 0 on LAN.
	OnProgress           func(stage string, completed, total, found int, liveItem string)
}

func layerEnabled(layers []string, name string) bool {
	if len(layers) == 0 {
		return true
	}
	for _, l := range layers {
		if strings.EqualFold(strings.TrimSpace(l), name) {
			return true
		}
	}
	return false
}

// FingerprintKey computes the local suppression key when device_id is nil (Mod A / unmatched).
func FingerprintKey(sourceLayer, ip string) string {
	return fmt.Sprintf("%s:%s", strings.ToLower(strings.TrimSpace(sourceLayer)), strings.TrimSpace(ip))
}

// AuditTargets probes candidate RTSP/HTTP headers safely (never body text, never credentials)
// and evaluates each target via fingerprint.RuleEngine.
func AuditTargets(ctx context.Context, engine *fingerprint.RuleEngine, targets []Target, opts Options) (AuditReport, error) {
	timeout := opts.Timeout
	if timeout <= 0 {
		timeout = 1200 * time.Millisecond
	}
	clientIsolation := opts.ObservedOtherDevices == 0 && len(targets) == 0

	rep := AuditReport{
		RuleVersion:             engine.Version(),
		ClientIsolationDetected: clientIsolation,
		Findings:                make([]Finding, 0, len(targets)),
		ResponsibleUseNotice:    "Yalnızca sahibi olduğunuz veya tarama izniniz bulunan ağlarda kullanın.",
		OfflineCameraNotice:     "Ağa bağlı olmayan (çevrimdışı / SD kartlı) kameralar ağ veya radyo taramasıyla tespit edilemez. Parola denemesi yapılmaz.",
	}

	activeLayers := make([]string, 0, 5)
	for _, name := range []string{"mdns", "ssdp", "onvif", "port_probe", "http_rtsp_banner"} {
		if layerEnabled(opts.Layers, name) {
			activeLayers = append(activeLayers, name)
		}
	}
	totalSteps := len(targets)
	if totalSteps == 0 {
		totalSteps = len(activeLayers)
	}
	if opts.OnProgress != nil {
		if len(targets) == 0 {
			for i, l := range activeLayers {
				opts.OnProgress(l, i+1, totalSteps, 0, fmt.Sprintf("Katman: %s (0 hedef)", l))
			}
		} else {
			opts.OnProgress("preparing", 0, totalSteps, 0, fmt.Sprintf("%d hedef, katmanlar: %s", len(targets), strings.Join(activeLayers, ", ")))
		}
	}

	if len(targets) == 0 {
		return rep, ctx.Err()
	}

	workers := opts.Concurrency
	if workers <= 0 {
		workers = 6
	}
	if workers > 24 {
		workers = 24
	}
	if workers > len(targets) {
		workers = len(targets)
	}

	enableBanner := layerEnabled(opts.Layers, "http_rtsp_banner")
	enableMDNS := layerEnabled(opts.Layers, "mdns")
	enableSSDP := layerEnabled(opts.Layers, "ssdp")
	enableONVIF := layerEnabled(opts.Layers, "onvif")
	enablePortProbe := layerEnabled(opts.Layers, "port_probe")

	findings := make([]Finding, len(targets))
	completedFlags := make([]bool, len(targets))

	var mu sync.Mutex
	completed := 0
	candidates := 0
	var lastEmitNs atomic.Int64

	sem := make(chan struct{}, workers)
	var wg sync.WaitGroup

	for idx, t := range targets {
		if ctx.Err() != nil {
			break
		}
		if idx > 0 && opts.InterTargetDelay > 0 {
			timer := time.NewTimer(opts.InterTargetDelay)
			select {
			case <-ctx.Done():
				timer.Stop()
				break
			case <-timer.C:
			}
			if ctx.Err() != nil {
				break
			}
		}

		wg.Add(1)
		sem <- struct{}{}
		go func(i int, target Target) {
			defer wg.Done()
			defer func() { <-sem }()
			if ctx.Err() != nil {
				return
			}

			openPorts := make([]int, 0)
			if enablePortProbe {
				openPorts = append(openPorts, target.ExtraOpenPorts...)
				for _, port := range target.VendorPorts {
					if ctx.Err() != nil {
						return
					}
					if port < 1 || port > 65535 {
						continue
					}
					urlStr := "http://" + net.JoinHostPort(target.IP.String(), strconv.Itoa(port)) + "/"
					if _, err := opts.SSRFPolicy.ValidateDiscoveryURL(urlStr); err != nil {
						continue
					}
					if probeTCPPortOpen(ctx, target.IP, port, timeout) {
						openPorts = append(openPorts, port)
					}
				}
			}
			var headers fingerprint.HeaderSet
			var rtspStatus *int

			// Probe RTSP OPTIONS strictly without credentials or brute-force attempts.
			if enableBanner {
				for _, port := range target.RTSPPorts {
					if ctx.Err() != nil {
						return
					}
					urlStr := "http://" + net.JoinHostPort(target.IP.String(), strconv.Itoa(port)) + "/"
					if _, err := opts.SSRFPolicy.ValidateDiscoveryURL(urlStr); err != nil {
						continue
					}
					st, srvHdr, authHdr, ok := probeRTSPOptions(ctx, target.IP, port, timeout)
					if ok {
						openPorts = append(openPorts, port)
						stCopy := st
						rtspStatus = &stCopy
						if headers.RTSPServer == "" {
							headers.RTSPServer = srvHdr
						}
						if headers.RTSPWWWAuthenticate == "" {
							headers.RTSPWWWAuthenticate = authHdr
						}
					}
				}

				// Probe HTTP HEAD/GET headers ONLY (response body is intentionally discarded).
				for _, port := range target.HTTPPorts {
					if ctx.Err() != nil {
						return
					}
					urlStr := "http://" + net.JoinHostPort(target.IP.String(), strconv.Itoa(port)) + "/"
					if _, err := opts.SSRFPolicy.ValidateDiscoveryURL(urlStr); err != nil {
						continue
					}
					srvHdr, authHdr, ok := probeHTTPHeadersOnly(ctx, opts.SSRFPolicy, urlStr, timeout)
					if ok {
						openPorts = append(openPorts, port)
						if headers.HTTPServer == "" {
							headers.HTTPServer = srvHdr
						}
						if headers.HTTPWWWAuthenticate == "" {
							headers.HTTPWWWAuthenticate = authHdr
						}
					}
				}
			}

			if ctx.Err() != nil {
				return
			}

			var mdnsSvcs []string
			if enableMDNS {
				mdnsSvcs = target.MDNSServices
			}
			var ssdpText string
			if enableSSDP {
				ssdpText = target.SSDPDeclaredText
			}
			var onvifMatch bool
			var onvifScopes []string
			if enableONVIF {
				onvifMatch = target.ONVIFProbeMatch
				onvifScopes = target.ONVIFScopes
			}

			eval := engine.Evaluate(fingerprint.EvaluationInput{
				Vendor:          target.Vendor,
				TrustState:      target.TrustState,
				OpenPorts:       openPorts,
				ONVIFProbeMatch: onvifMatch,
				RTSPStatus:      rtspStatus,
				Headers:         headers,
				MDNSServices:    mdnsSvcs,
				SSDPText:        ssdpText,
				ONVIFScopes:     onvifScopes,
			})

			fpKey := FingerprintKey("lan", target.IP.String())
			emits := eval.EmitsCameraEvent
			suppressed := false
			if target.DeviceID == nil && opts.MutedFingerprintKeys != nil && opts.MutedFingerprintKeys[fpKey] {
				emits = false
				suppressed = true
			}

			findings[i] = Finding{
				SourceLayer:             "lan",
				RiskLevel:               eval.RiskLevel,
				Category:                eval.Category,
				HeuristicScore:          eval.HeuristicScore,
				CalibratedConfidence:    nil, // Always nil until real labeled set passes
				DeviceID:                target.DeviceID,
				FingerprintKey:          fpKey,
				IP:                      target.IP.String(),
				MAC:                     target.MAC,
				MACSource:               target.MACSource,
				Evidence:                eval.Evidence,
				EmitsCameraEvent:        emits,
				SuppressedByMuteKey:     suppressed,
				ClientIsolationDetected: clientIsolation,
				FalsePositiveWatchNote:  eval.FalsePositiveWatchNote,
			}

			mu.Lock()
			completedFlags[i] = true
			completed++
			isCandidate := eval.RiskLevel == "medium" || eval.RiskLevel == "high"
			if isCandidate {
				candidates++
			}
			cDone, cTotal, cFound := completed, totalSteps, candidates
			nowNs := time.Now().UnixNano()
			shouldEmit := opts.OnProgress != nil && (isCandidate || cDone == cTotal || nowNs-lastEmitNs.Load() >= int64(100*time.Millisecond))
			if shouldEmit {
				lastEmitNs.Store(nowNs)
			}
			mu.Unlock()

			if shouldEmit {
				opts.OnProgress("auditing", cDone, cTotal, cFound, fmt.Sprintf("%s: risk=%s", target.IP.String(), eval.RiskLevel))
			}
		}(idx, t)
	}

	wg.Wait()

	for i, done := range completedFlags {
		if done {
			rep.Findings = append(rep.Findings, findings[i])
		}
	}
	if err := ctx.Err(); err != nil {
		return rep, err
	}
	return rep, nil
}

// probeRTSPOptions sends an unauthenticated RTSP OPTIONS request and reads headers only.
func probeRTSPOptions(ctx context.Context, ip netip.Addr, port int, timeout time.Duration) (status int, serverHdr, authHdr string, ok bool) {
	dialer := net.Dialer{Timeout: timeout}
	conn, err := dialer.DialContext(ctx, "tcp", net.JoinHostPort(ip.String(), strconv.Itoa(port)))
	if err != nil {
		return 0, "", "", false
	}
	defer func() { _ = conn.Close() }()
	_ = conn.SetDeadline(time.Now().Add(timeout))

	req := fmt.Sprintf("OPTIONS rtsp://%s/ RTSP/1.0\r\nCSeq: 1\r\nUser-Agent: NetPulse/1.0\r\n\r\n", net.JoinHostPort(ip.String(), strconv.Itoa(port)))
	if _, err := io.WriteString(conn, req); err != nil {
		return 0, "", "", false
	}

	reader := bufio.NewReader(io.LimitReader(conn, 8192))
	statusLine, err := reader.ReadString('\n')
	if err != nil || !strings.HasPrefix(strings.ToUpper(statusLine), "RTSP/") {
		return 0, "", "", false
	}
	parts := strings.Fields(statusLine)
	if len(parts) < 2 {
		return 0, "", "", false
	}
	code, err := strconv.Atoi(parts[1])
	if err != nil {
		return 0, "", "", false
	}
	for i := 0; i < 32; i++ {
		line, err := reader.ReadString('\n')
		if err != nil {
			break
		}
		trimmed := strings.TrimSpace(line)
		if trimmed == "" {
			break
		}
		colon := strings.IndexByte(trimmed, ':')
		if colon <= 0 {
			continue
		}
		k := strings.ToLower(strings.TrimSpace(trimmed[:colon]))
		v := strings.TrimSpace(trimmed[colon+1:])
		switch k {
		case "server":
			serverHdr = v
		case "www-authenticate":
			authHdr = v
		}
	}
	return code, serverHdr, authHdr, true
}

// probeHTTPHeadersOnly fetches ONLY Server and WWW-Authenticate headers with SSRF/redirect guards.
// The HTTP response body is NEVER read or searched for keywords like "AXIS" or "ONVIF".
func probeHTTPHeadersOnly(ctx context.Context, policy discovery.SSRFPolicy, rawURL string, timeout time.Duration) (serverHdr, authHdr string, ok bool) {
	u, err := policy.ValidateDiscoveryURL(rawURL)
	if err != nil {
		return "", "", false
	}
	reqCtx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()

	client := discovery.NewSafeDiscoveryHTTPClient(policy, timeout)
	req, err := http.NewRequestWithContext(reqCtx, http.MethodHead, u.String(), nil)
	if err != nil {
		return "", "", false
	}
	resp, err := client.Do(req)
	if err != nil {
		return "", "", false
	}
	// Intentionally discard body without inspecting contents.
	_ = resp.Body.Close()

	if resp.StatusCode == http.StatusMethodNotAllowed {
		getReq, gErr := http.NewRequestWithContext(reqCtx, http.MethodGet, u.String(), nil)
		if gErr != nil {
			return "", "", false
		}
		getResp, gErr := client.Do(getReq)
		if gErr != nil {
			return "", "", false
		}
		_ = getResp.Body.Close()
		resp = getResp
	}

	return strings.TrimSpace(resp.Header.Get("Server")), strings.TrimSpace(resp.Header.Get("WWW-Authenticate")), true
}

// probeTCPPortOpen checks whether a proprietary camera/NVR TCP port (e.g. 37777, 34567)
// accepts a connection without sending credentials or payload bytes.
func probeTCPPortOpen(ctx context.Context, ip netip.Addr, port int, timeout time.Duration) bool {
	dialer := net.Dialer{Timeout: timeout}
	conn, err := dialer.DialContext(ctx, "tcp", net.JoinHostPort(ip.String(), strconv.Itoa(port)))
	if err != nil {
		return false
	}
	_ = conn.Close()
	return true
}
