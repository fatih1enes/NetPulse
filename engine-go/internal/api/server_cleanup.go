package api

import (
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/google/uuid"

	"netpulse/engine/internal/api/generated"
	"netpulse/engine/internal/reconciliation"
	"netpulse/engine/internal/storage"
)

func (s *Server) handleDeleteDevice(w http.ResponseWriter, r *http.Request) {
	rawID := strings.TrimSpace(r.PathValue("device_id"))
	parsedID, err := uuid.Parse(rawID)
	if err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "invalid device_id UUID", nil)
		return
	}
	if err := s.store.DeleteDevice(r.Context(), rawID); err != nil {
		switch {
		case errors.Is(err, storage.ErrDeviceNotFound):
			writeAPIError(w, http.StatusNotFound, generated.NotFound, "device not found", nil)
		case errors.Is(err, storage.ErrDeviceProtected):
			reason := "device_protected"
			if strings.Contains(err.Error(), "known_device_protected") {
				reason = "known_device_protected"
			} else if strings.Contains(err.Error(), "referenced_by_merged_tombstone") {
				reason = "referenced_by_merged_tombstone"
			}
			writeAPIError(w, http.StatusConflict, generated.Conflict, err.Error(), map[string]any{"reason": reason})
		default:
			writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		}
		return
	}
	writeJSON(w, http.StatusOK, generated.DeleteDeviceResponse{
		DeletedDeviceId: parsedID,
	})
}

func (s *Server) handleDeleteNetworkProfile(w http.ResponseWriter, r *http.Request) {
	networkID := strings.TrimSpace(r.PathValue("network_id"))
	if networkID == "" {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "missing network_id", nil)
		return
	}
	allowActive := strings.EqualFold(strings.TrimSpace(r.URL.Query().Get("allow_active")), "true") ||
		strings.TrimSpace(r.URL.Query().Get("allow_active")) == "1"

	if !allowActive {
		if prober, ok := s.scanner.(ActiveNetworkProber); ok {
			live := prober.CurrentNetworkIdentity(r.Context())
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
				if liveID == networkID {
					writeAPIError(w, http.StatusConflict, generated.Conflict,
						"cannot delete the currently active network without allow_active=true",
						map[string]any{"reason": "active_network"})
					return
				}
			}
		}
	}

	rep, err := s.store.DeleteNetworkProfile(r.Context(), networkID, s.nowFn().UTC())
	if err != nil {
		if errors.Is(err, storage.ErrNetworkNotFound) {
			writeAPIError(w, http.StatusNotFound, generated.NotFound, "network profile not found", nil)
			return
		}
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}
	writeJSON(w, http.StatusOK, generated.DeleteNetworkReport{
		ExecutedAt:            rep.ExecutedAt,
		NetworkId:             rep.NetworkID,
		DeletedDevices:        rep.DeletedDevices,
		DeletedScanRuns:       rep.DeletedScanRuns,
		DeletedEvents:         rep.DeletedEvents,
		DeletedCameraFindings: rep.DeletedCameraFindings,
	})
}

func (s *Server) handleCleanupStaleDevices(w http.ResponseWriter, r *http.Request) {
	var req generated.CleanupStaleDevicesRequest
	if err := decodeStrictJSON(w, r, &req); err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "invalid cleanup request: "+err.Error(), nil)
		return
	}
	if !req.Confirm {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "confirm=true is required to cleanup stale devices", nil)
		return
	}
	rep, err := s.store.CleanupStaleDevices(r.Context(), s.nowFn().UTC())
	if err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}
	writeJSON(w, http.StatusOK, generated.CleanupStaleDevicesReport{
		ExecutedAt:               rep.ExecutedAt,
		DeletedDevices:           rep.DeletedDevices,
		DeletedAddresses:         rep.DeletedAddresses,
		DeletedObservations:      rep.DeletedObservations,
		RetainedKnownOrNamedNote: rep.RetainedKnownOrNamedNote,
	})
}

func (s *Server) handleResetStorage(w http.ResponseWriter, r *http.Request) {
	var req generated.ResetStorageRequest
	if err := decodeStrictJSON(w, r, &req); err != nil {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "invalid reset request: "+err.Error(), nil)
		return
	}
	if !req.Confirm {
		writeAPIError(w, http.StatusBadRequest, generated.BadRequest, "confirm=true is required to reset all storage data", nil)
		return
	}
	delBackups := req.DeleteBackups != nil && *req.DeleteBackups
	delExports := req.DeleteExports != nil && *req.DeleteExports

	rep, err := s.store.ResetAllData(r.Context(), s.nowFn().UTC(), delBackups, delExports)
	if err != nil {
		writeAPIError(w, http.StatusInternalServerError, generated.InternalError, err.Error(), nil)
		return
	}

	// Notify SSE subscribers to resync against the clean empty database.
	if env, envErr := NewResyncRequiredEvent("unknown", syntheticResyncSeq(0, 0), 0, 0, 0, time.Now().UTC()); envErr == nil {
		s.PublishEvent(env)
	}

	writeJSON(w, http.StatusOK, generated.ResetStorageReport{
		ExecutedAt:            rep.ExecutedAt,
		DeletedNetworks:       rep.DeletedNetworks,
		DeletedDevices:        rep.DeletedDevices,
		DeletedScanRuns:       rep.DeletedScanRuns,
		DeletedEvents:         rep.DeletedEvents,
		DeletedCameraFindings: rep.DeletedCameraFindings,
		DeletedBackupFiles:    rep.DeletedBackupFiles,
		DeletedExportFiles:    rep.DeletedExportFiles,
		Warnings:              rep.Warnings,
	})
}
