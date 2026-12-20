package sidecar

import (
	"io"
	"log/slog"
	"os"
	"strings"
)

// NewJSONLogger builds a structured JSON logger locked to stderr by default
// using the shared schema: ts, level, component, event, msg, error_code, redacted.
func NewJSONLogger(w io.Writer, component string, secrets ...string) *slog.Logger {
	if w == nil {
		w = os.Stderr
	}
	redactedSecrets := make([]string, 0, len(secrets))
	for _, s := range secrets {
		if trimmed := strings.TrimSpace(s); trimmed != "" {
			redactedSecrets = append(redactedSecrets, trimmed)
		}
	}

	opts := &slog.HandlerOptions{
		Level: slog.LevelInfo,
		ReplaceAttr: func(groups []string, a slog.Attr) slog.Attr {
			switch a.Key {
			case slog.TimeKey:
				a.Key = "ts"
			case slog.LevelKey:
				a.Key = "level"
				a.Value = slog.StringValue(strings.ToLower(a.Value.String()))
			case slog.MessageKey:
				a.Key = "msg"
				a.Value = slog.StringValue(redactString(a.Value.String(), redactedSecrets))
			default:
				if isSensitiveKey(a.Key) {
					a.Value = slog.StringValue("[REDACTED]")
				} else if a.Value.Kind() == slog.KindString {
					a.Value = slog.StringValue(redactString(a.Value.String(), redactedSecrets))
				}
			}
			return a
		},
	}

	handler := slog.NewJSONHandler(w, opts).WithAttrs([]slog.Attr{
		slog.String("component", component),
		slog.Bool("redacted", true),
	})
	return slog.New(handler)
}

func isSensitiveKey(k string) bool {
	lk := strings.ToLower(k)
	for _, needle := range []string{"token", "authorization", "secret", "password", "webhook", "bearer"} {
		if strings.Contains(lk, needle) {
			return true
		}
	}
	return false
}

func redactString(val string, secrets []string) string {
	out := val
	for _, sec := range secrets {
		if sec != "" && strings.Contains(out, sec) {
			out = strings.ReplaceAll(out, sec, "[REDACTED]")
		}
	}
	return out
}
