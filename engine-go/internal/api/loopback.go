package api

import (
	"crypto/subtle"
	"encoding/json"
	"fmt"
	"net/http"
	"strings"

	"netpulse/engine/internal/api/generated"
)

// LoopbackConfig controls the hardened v1.0 loopback HTTP middleware.
type LoopbackConfig struct {
	BoundPort     int
	BearerToken   string
	EngineVersion string
}

// NewLoopbackHandler wraps mux with strict loopback-only security checks:
//   - Host MUST match exact "127.0.0.1:<BoundPort>" (localhost and others rejected).
//   - Origin and any Sec-Fetch-* headers are rejected (403 Forbidden).
//   - CORS headers are never emitted (OPTIONS returns 403 Forbidden).
//   - Query-string tokens (?token=..., ?access_token=..., ?bearer=...) are rejected (400 Bad Request).
//   - Token is accepted strictly via "Authorization: Bearer <token>" using constant-time compare.
func NewLoopbackHandler(cfg LoopbackConfig, next http.Handler) http.Handler {
	expectedHost := fmt.Sprintf("127.0.0.1:%d", cfg.BoundPort)
	expectedToken := []byte(strings.TrimSpace(cfg.BearerToken))

	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		// Never emit CORS headers.
		if r.Method == http.MethodOptions {
			writeLoopbackError(w, http.StatusForbidden, generated.BadRequest, "CORS preflight is disabled on loopback API")
			return
		}

		// Host allowlist: exact 127.0.0.1:<port> only ("localhost" rejected).
		if r.Host != expectedHost {
			writeLoopbackError(w, http.StatusForbidden, generated.BadRequest, "Invalid Host header")
			return
		}

		// Reject browser-originated headers unconditionally.
		if r.Header.Get("Origin") != "" {
			writeLoopbackError(w, http.StatusForbidden, generated.BadRequest, "Origin header is forbidden on loopback API")
			return
		}
		for headerName := range r.Header {
			if strings.HasPrefix(strings.ToLower(headerName), "sec-fetch-") {
				writeLoopbackError(w, http.StatusForbidden, generated.BadRequest, "Sec-Fetch-* headers are forbidden on loopback API")
				return
			}
		}

		// Reject tokens passed in URL query string.
		query := r.URL.Query()
		for _, forbidden := range []string{"token", "access_token", "bearer", "auth"} {
			if query.Has(forbidden) {
				writeLoopbackError(w, http.StatusBadRequest, generated.BadRequest, "Token must be sent in Authorization header, never query string")
				return
			}
		}

		// Require exact Authorization: Bearer <token>.
		authHeader := r.Header.Get("Authorization")
		const prefix = "Bearer "
		if !strings.HasPrefix(authHeader, prefix) {
			writeLoopbackError(w, http.StatusUnauthorized, generated.BadRequest, "Missing or invalid Bearer token")
			return
		}
		gotToken := []byte(strings.TrimSpace(authHeader[len(prefix):]))
		if len(expectedToken) == 0 || len(gotToken) != len(expectedToken) ||
			subtle.ConstantTimeCompare(gotToken, expectedToken) != 1 {
			writeLoopbackError(w, http.StatusUnauthorized, generated.BadRequest, "Invalid Bearer token")
			return
		}

		next.ServeHTTP(w, r)
	})
}

// NewSidecarMux registers the minimal v1.0 Faz 0b health endpoint.
func NewSidecarMux(engineVersion string) *http.ServeMux {
	mux := http.NewServeMux()
	mux.HandleFunc(http.MethodGet+" /health", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusOK)
		_ = json.NewEncoder(w).Encode(generated.HealthStatus{
			Status:           generated.Ok,
			EngineVersion:    engineVersion,
			CurrentNetworkId: nil,
			LatestSeq:        0,
		})
	})
	return mux
}

func writeLoopbackError(w http.ResponseWriter, status int, code generated.ErrorResponseCode, msg string) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(generated.ErrorResponse{
		Code:    code,
		Message: msg,
		Details: nil,
	})
}
