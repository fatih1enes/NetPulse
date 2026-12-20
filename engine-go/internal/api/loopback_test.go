package api_test

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"netpulse/engine/internal/api"
	"netpulse/engine/internal/api/generated"
)

func TestLoopbackMiddlewareSecurityMatrix(t *testing.T) {
	const (
		token = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
		port  = 41234
		host  = "127.0.0.1:41234"
	)
	handler := api.NewLoopbackHandler(
		api.LoopbackConfig{BoundPort: port, BearerToken: token, EngineVersion: "0.1.0-test"},
		api.NewSidecarMux("0.1.0-test"),
	)

	cases := []struct {
		name       string
		method     string
		target     string
		host       string
		headers    map[string]string
		wantStatus int
	}{
		{
			name:       "valid health request",
			method:     http.MethodGet,
			target:     "/health",
			host:       host,
			headers:    map[string]string{"Authorization": "Bearer " + token},
			wantStatus: http.StatusOK,
		},
		{
			name:       "reject localhost host",
			method:     http.MethodGet,
			target:     "/health",
			host:       "localhost:41234",
			headers:    map[string]string{"Authorization": "Bearer " + token},
			wantStatus: http.StatusForbidden,
		},
		{
			name:       "reject wrong port host",
			method:     http.MethodGet,
			target:     "/health",
			host:       "127.0.0.1:9999",
			headers:    map[string]string{"Authorization": "Bearer " + token},
			wantStatus: http.StatusForbidden,
		},
		{
			name:       "reject Origin header",
			method:     http.MethodGet,
			target:     "/health",
			host:       host,
			headers:    map[string]string{"Authorization": "Bearer " + token, "Origin": "https://evil.example"},
			wantStatus: http.StatusForbidden,
		},
		{
			name:       "reject Sec-Fetch-Site header",
			method:     http.MethodGet,
			target:     "/health",
			host:       host,
			headers:    map[string]string{"Authorization": "Bearer " + token, "Sec-Fetch-Site": "cross-site"},
			wantStatus: http.StatusForbidden,
		},
		{
			name:       "reject OPTIONS CORS preflight",
			method:     http.MethodOptions,
			target:     "/health",
			host:       host,
			headers:    map[string]string{"Origin": "https://evil.example"},
			wantStatus: http.StatusForbidden,
		},
		{
			name:       "reject query string token",
			method:     http.MethodGet,
			target:     "/health?token=" + token,
			host:       host,
			headers:    map[string]string{"Authorization": "Bearer " + token},
			wantStatus: http.StatusBadRequest,
		},
		{
			name:       "reject missing authorization header",
			method:     http.MethodGet,
			target:     "/health",
			host:       host,
			headers:    map[string]string{},
			wantStatus: http.StatusUnauthorized,
		},
		{
			name:       "reject wrong bearer token",
			method:     http.MethodGet,
			target:     "/health",
			host:       host,
			headers:    map[string]string{"Authorization": "Bearer " + strings.Repeat("a", 64)},
			wantStatus: http.StatusUnauthorized,
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			req := httptest.NewRequest(tc.method, tc.target, nil)
			req.Host = tc.host
			for k, v := range tc.headers {
				req.Header.Set(k, v)
			}
			rec := httptest.NewRecorder()
			handler.ServeHTTP(rec, req)

			if rec.Code != tc.wantStatus {
				t.Fatalf("status=%d want=%d body=%s", rec.Code, tc.wantStatus, rec.Body.String())
			}
			if rec.Header().Get("Access-Control-Allow-Origin") != "" {
				t.Fatalf("CORS header must never be emitted")
			}
			if tc.wantStatus == http.StatusOK {
				var hs generated.HealthStatus
				if err := json.Unmarshal(rec.Body.Bytes(), &hs); err != nil {
					t.Fatalf("decode HealthStatus: %v", err)
				}
				if hs.Status != generated.Ok || hs.CurrentNetworkId != nil {
					t.Fatalf("unexpected HealthStatus: %+v", hs)
				}
			}
		})
	}
}
