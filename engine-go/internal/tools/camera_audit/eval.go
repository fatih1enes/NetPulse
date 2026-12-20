package camera_audit

import (
	"encoding/json"
	"os"
	"path/filepath"
	"strings"

	"netpulse/engine/internal/fingerprint"
)

const (
	// MinCameraManufacturers enforces the locked Phase 3 gate (>= 3 manufacturers).
	MinCameraManufacturers = 3
	// MinNegativeClasses enforces the locked Phase 3 gate (>= 5 negative classes).
	MinNegativeClasses = 5
)

// LabeledSample describes one real captured device record in fixtures/labeled_devices/.
type LabeledSample struct {
	SampleID        string `json:"sample_id"`
	IsCamera        bool   `json:"is_camera"`
	Manufacturer    string `json:"manufacturer"`
	DeviceClass     string `json:"device_class"` // router, generic_iot_soc, printer_nas, computer_phone, media_device, etc.
	Vendor          string `json:"vendor"`
	OpenPorts       []int  `json:"open_ports"`
	ONVIFProbeMatch bool   `json:"onvif_probe_match"`
	RTSPStatus      *int   `json:"rtsp_status"`
	HTTPServer      string `json:"http_server"`
	HTTPAuth        string `json:"http_www_authenticate"`
	RTSPServer      string `json:"rtsp_server"`
	MDNSServices    []string `json:"mdns_services"`
}

// EvaluationReport summarizes precision, recall, FPR, and class coverage.
type EvaluationReport struct {
	Status                string         `json:"status"` // pending_real_captures | ready_for_calibration_review
	CalibratedConfidence  *float64       `json:"calibrated_confidence"`
	TotalSamples          int            `json:"total_samples"`
	CameraManufacturers   int            `json:"camera_manufacturers"`
	NegativeClasses       int            `json:"negative_classes"`
	TruePositives         int            `json:"true_positives"`
	FalsePositives        int            `json:"false_positives"`
	TrueNegatives         int            `json:"true_negatives"`
	FalseNegatives        int            `json:"false_negatives"`
	Precision             *float64       `json:"precision"`
	Recall                *float64       `json:"recall"`
	FalsePositiveRate     *float64       `json:"false_positive_rate"`
	ClassCounts           map[string]int `json:"class_counts"`
	Reason                string         `json:"reason,omitempty"`
}

// EvaluateLabeledDir evaluates real device samples in dir against engine.
// When dir does not exist or lacks >= 3 camera manufacturers + >= 5 negative classes,
// it honestly reports status="pending_real_captures" and calibrated_confidence=nil.
func EvaluateLabeledDir(dir string, engine *fingerprint.RuleEngine) EvaluationReport {
	rep := EvaluationReport{
		Status:               "pending_real_captures",
		CalibratedConfidence: nil,
		ClassCounts:          map[string]int{},
	}

	entries, err := os.ReadDir(dir)
	if err != nil {
		rep.Reason = "labeled_devices directory missing; real captures required before calibration"
		return rep
	}

	camMfrs := map[string]bool{}
	negClasses := map[string]bool{}
	var samples []LabeledSample

	for _, e := range entries {
		if e.IsDir() || !strings.HasSuffix(strings.ToLower(e.Name()), ".json") {
			continue
		}
		raw, rErr := os.ReadFile(filepath.Join(dir, e.Name()))
		if rErr != nil {
			continue
		}
		var s LabeledSample
		if uErr := json.Unmarshal(raw, &s); uErr != nil {
			continue
		}
		samples = append(samples, s)
		if s.IsCamera && strings.TrimSpace(s.Manufacturer) != "" {
			camMfrs[strings.ToLower(strings.TrimSpace(s.Manufacturer))] = true
		}
		if !s.IsCamera && strings.TrimSpace(s.DeviceClass) != "" {
			negClasses[strings.ToLower(strings.TrimSpace(s.DeviceClass))] = true
		}
		if cls := strings.TrimSpace(s.DeviceClass); cls != "" {
			rep.ClassCounts[cls]++
		}
	}

	rep.TotalSamples = len(samples)
	rep.CameraManufacturers = len(camMfrs)
	rep.NegativeClasses = len(negClasses)

	for _, s := range samples {
		res := engine.Evaluate(fingerprint.EvaluationInput{
			Vendor:          s.Vendor,
			TrustState:      "unknown",
			OpenPorts:       s.OpenPorts,
			ONVIFProbeMatch: s.ONVIFProbeMatch,
			RTSPStatus:      s.RTSPStatus,
			Headers: fingerprint.HeaderSet{
				HTTPServer:          s.HTTPServer,
				HTTPWWWAuthenticate: s.HTTPAuth,
				RTSPServer:          s.RTSPServer,
			},
			MDNSServices: s.MDNSServices,
		})
		predictedCam := res.RiskLevel == "high" || res.RiskLevel == "medium"
		switch {
		case s.IsCamera && predictedCam:
			rep.TruePositives++
		case !s.IsCamera && predictedCam:
			rep.FalsePositives++
		case !s.IsCamera && !predictedCam:
			rep.TrueNegatives++
		default:
			rep.FalseNegatives++
		}
	}

	if rep.TruePositives+rep.FalsePositives > 0 {
		p := float64(rep.TruePositives) / float64(rep.TruePositives+rep.FalsePositives)
		rep.Precision = &p
	}
	if rep.TruePositives+rep.FalseNegatives > 0 {
		r := float64(rep.TruePositives) / float64(rep.TruePositives+rep.FalseNegatives)
		rep.Recall = &r
	}
	if rep.FalsePositives+rep.TrueNegatives > 0 {
		fpr := float64(rep.FalsePositives) / float64(rep.FalsePositives+rep.TrueNegatives)
		rep.FalsePositiveRate = &fpr
	}

	if rep.CameraManufacturers >= MinCameraManufacturers && rep.NegativeClasses >= MinNegativeClasses {
		rep.Status = "ready_for_calibration_review"
	} else {
		rep.Status = "pending_real_captures"
		rep.Reason = "minimum gate not met (requires >= 3 camera/NVR manufacturers and >= 5 negative classes)"
	}
	return rep
}
