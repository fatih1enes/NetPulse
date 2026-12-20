package fingerprint

import (
	_ "embed"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"strings"
)

//go:embed fingerprint_rules.json
var embeddedRulesJSON []byte

// EmbeddedRulesJSON returns the embedded copy of data/fingerprint_rules.json.
func EmbeddedRulesJSON() []byte {
	return append([]byte(nil), embeddedRulesJSON...)
}

// RulesConfig mirrors data/fingerprint_rules.json v0.
type RulesConfig struct {
	RuleVersion             string   `json:"rule_version"`
	SchemaAlignment         string   `json:"schema_alignment"`
	CalibratedConfidence    *float64 `json:"calibrated_confidence"`
	AllowedSourceLayersV1   []string `json:"allowed_source_layers_v1"`
	CameraPorts             struct {
		RTSP              []int `json:"rtsp"`
		HTTPONVIF         []int `json:"http_onvif"`
		VendorProprietary []int `json:"vendor_proprietary"`
	} `json:"camera_ports"`
	CameraProtocolEvidence struct {
		BannerMatchHeadersOnly     []string `json:"banner_match_headers_only"`
		EvidenceCodes              []string `json:"evidence_codes"`
		CameraSpecificBanners      []string `json:"camera_specific_banners"`
		ExcludedGenericHTTPBanners []string `json:"excluded_generic_http_banners"`
	} `json:"camera_protocol_evidence"`
	CameraOUIMatch struct {
		EvidenceCode string   `json:"evidence_code"`
		Vendors      []string `json:"vendors"`
	} `json:"camera_oui_match"`
	CameraVendorDeclared struct {
		EvidenceCode       string   `json:"evidence_code"`
		MDNSServiceTypes   []string `json:"mdns_service_types"`
		ONVIFScopePrefixes []string `json:"onvif_scope_prefixes"`
		CameraKeywords     []string `json:"camera_keywords"`
	} `json:"camera_vendor_declared"`
	GenericIoTSoC struct {
		EvidenceCode                   string   `json:"evidence_code"`
		Category                       string   `json:"category"`
		MaxRiskLevel                   string   `json:"max_risk_level"`
		CanEmitCameraDeviceDetectAlone bool     `json:"can_emit_camera_device_detected_alone"`
		Vendors                        []string `json:"vendors"`
	} `json:"generic_iot_soc"`
	RiskThresholds struct {
		Medium struct {
			RequiresOpenCameraPort []int `json:"requires_open_camera_port"`
		} `json:"medium"`
	} `json:"risk_thresholds"`
}

// Evidence captures a single verifiable LAN rule match.
type Evidence struct {
	Code   string  `json:"code"`
	Layer  string  `json:"layer"`
	Weight float64 `json:"weight"`
	Detail string  `json:"detail"`
}

// HeaderSet carries strictly protocol headers — NEVER arbitrary HTTP body text.
type HeaderSet struct {
	HTTPServer          string
	HTTPWWWAuthenticate string
	RTSPServer          string
	RTSPWWWAuthenticate string
}

// EvaluationInput feeds verified Layer-1 LAN observations into the rule engine.
type EvaluationInput struct {
	Vendor          string
	TrustState      string // unknown, known, ignored
	OpenPorts       []int
	ONVIFProbeMatch bool
	RTSPStatus      *int
	Headers         HeaderSet
	MDNSServices    []string
	SSDPText        string // manufacturer / modelName / modelDescription / deviceType ONLY
	ONVIFScopes     []string
}

// EvaluationResult reports rule-based classification with calibrated_confidence strictly nil.
type EvaluationResult struct {
	RuleVersion             string     `json:"rule_version"`
	SourceLayer             string     `json:"source_layer"`
	Category                string     `json:"category"`
	RiskLevel               string     `json:"risk_level"` // low, medium, high
	HeuristicScore          float64    `json:"heuristic_score"`
	CalibratedConfidence    *float64   `json:"calibrated_confidence"` // Always nil until Phase 3 labeled eval
	EmitsCameraEvent        bool       `json:"emits_camera_device_detected"`
	Evidence                []Evidence `json:"evidence"`
	FalsePositiveWatchNote  string     `json:"false_positive_watch_note,omitempty"`
}

// RuleEngine evaluates Layer-1 observations using data/fingerprint_rules.json.
type RuleEngine struct {
	cfg RulesConfig
}

// LoadDefaultRuleEngine parses the embedded fingerprint_rules.json so the
// engine works regardless of process working directory.
func LoadDefaultRuleEngine() (*RuleEngine, error) {
	return parseRuleEngine(embeddedRulesJSON)
}

// LoadRuleEngine reads and validates a fingerprint_rules.json file from disk.
func LoadRuleEngine(path string) (*RuleEngine, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	return parseRuleEngine(raw)
}

func parseRuleEngine(raw []byte) (*RuleEngine, error) {
	var cfg RulesConfig
	if err := json.Unmarshal(raw, &cfg); err != nil {
		return nil, fmt.Errorf("parse fingerprint rules: %w", err)
	}
	if strings.TrimSpace(cfg.RuleVersion) == "" {
		return nil, errors.New("fingerprint rules missing rule_version")
	}
	return &RuleEngine{cfg: cfg}, nil
}

// Version returns the active rule_version string.
func (e *RuleEngine) Version() string { return e.cfg.RuleVersion }

// Config returns a copy of the loaded configuration.
func (e *RuleEngine) Config() RulesConfig { return e.cfg }

// Evaluate applies v0 Layer-1 rules strictly without inspecting HTTP response bodies.
func (e *RuleEngine) Evaluate(in EvaluationInput) EvaluationResult {
	evidence := make([]Evidence, 0)
	hasHighProto := false
	hasCameraOUI := false
	hasVendorDeclared := false
	hasGenericIoT := false
	hasExcludedBannerOnly := false
	hasOpenCameraPort := false
	hasRTSPOnly := false

	// 1. ONVIF WS-Discovery match
	if in.ONVIFProbeMatch {
		hasHighProto = true
		evidence = append(evidence, Evidence{
			Code:   "onvif_probe_match",
			Layer:  "lan",
			Weight: 0.45,
			Detail: "WS-Discovery ONVIF match",
		})
	}

	// 2. RTSP 200 or 401
	if in.RTSPStatus != nil && (*in.RTSPStatus == 200 || *in.RTSPStatus == 401) {
		hasHighProto = true
		hasRTSPOnly = !in.ONVIFProbeMatch
		evidence = append(evidence, Evidence{
			Code:   "rtsp_200_or_401",
			Layer:  "lan",
			Weight: 0.35,
			Detail: fmt.Sprintf("RTSP responded %d", *in.RTSPStatus),
		})
	}

	// 3. Camera-specific banner strictly on HTTP Server/WWW-Authenticate or RTSP headers.
	headerValues := []string{
		in.Headers.HTTPServer,
		in.Headers.HTTPWWWAuthenticate,
		in.Headers.RTSPServer,
		in.Headers.RTSPWWWAuthenticate,
	}
	matchedBanner := ""
	excludedBanner := ""
	for _, hv := range headerValues {
		trimmed := strings.TrimSpace(hv)
		if trimmed == "" {
			continue
		}
		if e.matchesAnyFold(trimmed, e.cfg.CameraProtocolEvidence.CameraSpecificBanners) {
			matchedBanner = trimmed
			break
		}
		if excludedBanner == "" && e.matchesAnyFold(trimmed, e.cfg.CameraProtocolEvidence.ExcludedGenericHTTPBanners) {
			excludedBanner = trimmed
		}
	}
	if matchedBanner != "" {
		hasHighProto = true
		hasRTSPOnly = false
		evidence = append(evidence, Evidence{
			Code:   "camera_banner",
			Layer:  "lan",
			Weight: 0.15,
			Detail: "Camera-specific banner " + matchedBanner,
		})
	} else if excludedBanner != "" {
		hasExcludedBannerOnly = true
		evidence = append(evidence, Evidence{
			Code:   "generic_http_banner_only",
			Layer:  "lan",
			Weight: 0.05,
			Detail: excludedBanner + " is excluded from camera_banner",
		})
	}

	// 4. Vendor classification (camera OUI vs generic IoT SoC)
	if v := strings.TrimSpace(in.Vendor); v != "" {
		if e.matchesAnyFold(v, e.cfg.CameraOUIMatch.Vendors) {
			hasCameraOUI = true
			evidence = append(evidence, Evidence{
				Code:   "camera_oui_match",
				Layer:  "lan",
				Weight: 0.25,
				Detail: "Camera OUI vendor: " + v,
			})
		} else if e.matchesAnyFold(v, e.cfg.GenericIoTSoC.Vendors) {
			hasGenericIoT = true
			evidence = append(evidence, Evidence{
				Code:   "generic_iot_soc",
				Layer:  "lan",
				Weight: 0.15,
				Detail: "Generic IoT SoC vendor: " + v,
			})
		}
	}

	// 5. Vendor-declared metadata (mDNS service types, SSDP declared fields, ONVIF scopes)
	hasMediaMDNS := false
	for _, svc := range in.MDNSServices {
		lower := strings.ToLower(strings.TrimSpace(svc))
		if strings.Contains(lower, "_airplay.") || strings.Contains(lower, "_googlecast.") || strings.Contains(lower, "_raop.") {
			hasMediaMDNS = true
		}
		if e.matchesAnyFold(svc, e.cfg.CameraVendorDeclared.MDNSServiceTypes) && !hasVendorDeclared {
			hasVendorDeclared = true
			evidence = append(evidence, Evidence{
				Code:   "camera_vendor_declared",
				Layer:  "lan",
				Weight: 0.20,
				Detail: "mDNS service: " + svc,
			})
		}
	}
	if strings.TrimSpace(in.SSDPText) != "" && e.matchesAnyFold(in.SSDPText, e.cfg.CameraVendorDeclared.CameraKeywords) && !hasVendorDeclared {
		hasVendorDeclared = true
		evidence = append(evidence, Evidence{
			Code:   "camera_vendor_declared",
			Layer:  "lan",
			Weight: 0.20,
			Detail: "SSDP declared camera keyword",
		})
	}
	for _, scope := range in.ONVIFScopes {
		if e.matchesAnyFold(scope, e.cfg.CameraVendorDeclared.ONVIFScopePrefixes) && !hasVendorDeclared {
			hasVendorDeclared = true
			evidence = append(evidence, Evidence{
				Code:   "camera_vendor_declared",
				Layer:  "lan",
				Weight: 0.20,
				Detail: "ONVIF scope: " + scope,
			})
		}
	}

	// 6. Open camera port check for medium threshold
	camPortSet := make(map[int]bool, len(e.cfg.RiskThresholds.Medium.RequiresOpenCameraPort))
	for _, p := range e.cfg.RiskThresholds.Medium.RequiresOpenCameraPort {
		camPortSet[p] = true
	}
	for _, p := range in.OpenPorts {
		if camPortSet[p] {
			hasOpenCameraPort = true
			break
		}
	}

	score := 0.0
	for _, ev := range evidence {
		score += ev.Weight
	}
	if score > 1.0 {
		score = 1.0
	}

	res := EvaluationResult{
		RuleVersion:          e.cfg.RuleVersion,
		SourceLayer:          "lan",
		Category:             "unknown",
		RiskLevel:            "low",
		HeuristicScore:       score,
		CalibratedConfidence: nil, // Locked null until Phase 3 labeled evaluation
		Evidence:             evidence,
	}

	switch {
	case hasHighProto:
		res.RiskLevel = "high"
		res.Category = "network_camera"
		res.EmitsCameraEvent = in.TrustState == "unknown"
		if hasRTSPOnly && (hasMediaMDNS || hasExcludedBannerOnly) {
			res.FalsePositiveWatchNote = "rtsp_200_or_401 alone triggered high under v0 rules despite non-camera banner or media mDNS hint (VLC/GStreamer/TV box false-positive watch)"
		}
	case (hasCameraOUI || hasVendorDeclared) && hasOpenCameraPort:
		res.RiskLevel = "medium"
		res.Category = "network_camera"
		res.EmitsCameraEvent = in.TrustState == "unknown"
	default:
		res.RiskLevel = "low"
		res.EmitsCameraEvent = false
		if hasGenericIoT {
			res.Category = "generic_iot_soc"
		} else if hasMediaMDNS {
			res.Category = "media_device"
		} else if hasExcludedBannerOnly && !hasOpenCameraPort {
			res.Category = "unknown"
		} else if hasOpenCameraPort {
			evidence = append(evidence, Evidence{
				Code:   "open_camera_port_only",
				Layer:  "lan",
				Weight: 0.10,
				Detail: "Open RTSP/camera port without vendor or protocol verification",
			})
			res.Evidence = evidence
			res.HeuristicScore = min(1.0, score+0.10)
		}
	}
	return res
}

func (e *RuleEngine) matchesAnyFold(value string, patterns []string) bool {
	lowerVal := strings.ToLower(value)
	for _, p := range patterns {
		if p != "" && strings.Contains(lowerVal, strings.ToLower(p)) {
			return true
		}
	}
	return false
}
