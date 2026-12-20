package api

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"

	"netpulse/engine/internal/api/generated"
)

var (
	// ErrInvalidCursor indicates a malformed or negative event sequence cursor.
	ErrInvalidCursor = errors.New("invalid event cursor")
	// ErrCursorGap indicates oldest retained event seq > requested cursor + 1.
	ErrCursorGap = errors.New("event cursor gap")
)

// EncodeEventEnvelope strictly marshals a validated EventEnvelope to JSON.
func EncodeEventEnvelope(env generated.EventEnvelope) ([]byte, error) {
	if err := ValidateEventEnvelope(env); err != nil {
		return nil, err
	}
	return json.Marshal(env)
}

// DecodeEventEnvelope strictly unmarshals JSON into a validated EventEnvelope.
func DecodeEventEnvelope(raw []byte) (generated.EventEnvelope, error) {
	var env generated.EventEnvelope
	dec := json.NewDecoder(bytes.NewReader(raw))
	dec.DisallowUnknownFields()
	if err := dec.Decode(&env); err != nil {
		return generated.EventEnvelope{}, fmt.Errorf("decode event envelope: %w", err)
	}
	if err := ValidateEventEnvelope(env); err != nil {
		return generated.EventEnvelope{}, err
	}
	return env, nil
}

// ValidateEventEnvelope checks contract invariants for EventEnvelope.
func ValidateEventEnvelope(env generated.EventEnvelope) error {
	if env.Seq < 1 {
		return fmt.Errorf("seq must be >= 1, got %d", env.Seq)
	}
	if strings.TrimSpace(env.DedupKey) == "" {
		return errors.New("dedup_key must not be empty")
	}
	if strings.TrimSpace(env.NetworkId) == "" {
		return errors.New("network_id must not be empty")
	}
	if !env.EventType.Valid() {
		return fmt.Errorf("invalid event_type: %q", env.EventType)
	}
	if !env.Severity.Valid() {
		return fmt.Errorf("invalid severity: %q", env.Severity)
	}
	if env.Details == nil {
		return errors.New("details must not be nil")
	}
	if env.ObservedAt.IsZero() {
		return errors.New("observed_at must not be zero")
	}
	return nil
}

// FormatSSEFrame encodes an EventEnvelope as a single SSE frame with id/event/data fields.
func FormatSSEFrame(env generated.EventEnvelope) ([]byte, error) {
	payload, err := EncodeEventEnvelope(env)
	if err != nil {
		return nil, err
	}
	var b bytes.Buffer
	fmt.Fprintf(&b, "id: %d\n", env.Seq)
	fmt.Fprintf(&b, "event: %s\n", env.EventType)
	fmt.Fprintf(&b, "data: %s\n\n", payload)
	return b.Bytes(), nil
}

// WriteSSEEvent writes and flushes a single SSE event frame on an http.ResponseWriter.
func WriteSSEEvent(w http.ResponseWriter, env generated.EventEnvelope) error {
	frame, err := FormatSSEFrame(env)
	if err != nil {
		return err
	}
	if _, err := w.Write(frame); err != nil {
		return err
	}
	if flusher, ok := w.(http.Flusher); ok {
		flusher.Flush()
	}
	return nil
}

// ParseCursor reads the event cursor from query `after_seq` or header `Last-Event-ID`.
// When both are absent, it returns (0, false, nil).
func ParseCursor(afterSeqQuery, lastEventIDHeader string) (int64, bool, error) {
	raw := strings.TrimSpace(afterSeqQuery)
	if raw == "" {
		raw = strings.TrimSpace(lastEventIDHeader)
	}
	if raw == "" {
		return 0, false, nil
	}
	cursor, err := strconv.ParseInt(raw, 10, 64)
	if err != nil || cursor < 0 {
		return 0, false, fmt.Errorf("%w: %q", ErrInvalidCursor, raw)
	}
	return cursor, true, nil
}

// CheckCursorGap returns ErrCursorGap if oldestSeq > cursor + 1.
func CheckCursorGap(cursor, oldestSeq int64) error {
	if cursor < 0 || oldestSeq < 0 {
		return ErrInvalidCursor
	}
	if oldestSeq > cursor+1 {
		return fmt.Errorf("%w: oldest_seq=%d cursor=%d", ErrCursorGap, oldestSeq, cursor)
	}
	return nil
}

// NewCursorGapError constructs the standard 410 Gone ErrorResponse payload.
func NewCursorGapError(cursor, oldestSeq, latestSeq int64) generated.ErrorResponse {
	details := map[string]any{
		"requested_after_seq": cursor,
		"oldest_seq":          oldestSeq,
		"latest_seq":          latestSeq,
	}
	return generated.ErrorResponse{
		Code:    generated.CursorGap,
		Message: "Requested cursor is older than retained event history",
		Details: &details,
	}
}

// NewResyncRequiredEvent constructs a live-stream resync_required envelope.
func NewResyncRequiredEvent(networkID string, seq, requestedAfterSeq, oldestSeq, latestSeq int64, observedAt time.Time) (generated.EventEnvelope, error) {
	env := generated.EventEnvelope{
		EventId:    uuid.New(),
		Seq:        seq,
		DedupKey:   fmt.Sprintf("%s:resync_required:%d", networkID, seq),
		NetworkId:  networkID,
		DeviceId:   nil,
		EventType:  generated.ResyncRequired,
		Severity:   generated.Warning,
		Summary:    "Event cursor expired; client must fetch a fresh snapshot",
		Details: map[string]any{
			"requested_after_seq": requestedAfterSeq,
			"oldest_seq":          oldestSeq,
			"latest_seq":          latestSeq,
		},
		ObservedAt: observedAt.UTC(),
	}
	if err := ValidateEventEnvelope(env); err != nil {
		return generated.EventEnvelope{}, err
	}
	return env, nil
}

// FilterEventsAfterSnapshot keeps only events strictly newer than snapshotSeq.
func FilterEventsAfterSnapshot(events []generated.EventEnvelope, snapshotSeq int64) []generated.EventEnvelope {
	out := make([]generated.EventEnvelope, 0, len(events))
	for _, ev := range events {
		if ev.Seq > snapshotSeq {
			out = append(out, ev)
		}
	}
	return out
}

// WriteEventsHistoryResponse writes either 200 EventsPage or 410 Gone cursor_gap ErrorResponse.
func WriteEventsHistoryResponse(w http.ResponseWriter, r *http.Request, oldestSeq, latestSeq int64, retained []generated.EventEnvelope) {
	w.Header().Set("Content-Type", "application/json")
	cursor, _, err := ParseCursor(r.URL.Query().Get("after_seq"), r.Header.Get("Last-Event-ID"))
	if err != nil {
		w.WriteHeader(http.StatusBadRequest)
		_ = json.NewEncoder(w).Encode(generated.ErrorResponse{
			Code:    generated.BadRequest,
			Message: err.Error(),
		})
		return
	}
	if err := CheckCursorGap(cursor, oldestSeq); err != nil {
		w.WriteHeader(http.StatusGone)
		_ = json.NewEncoder(w).Encode(NewCursorGapError(cursor, oldestSeq, latestSeq))
		return
	}
	page := generated.EventsPage{
		OldestSeq: oldestSeq,
		LatestSeq: latestSeq,
		Events:    FilterEventsAfterSnapshot(retained, cursor),
	}
	w.WriteHeader(http.StatusOK)
	_ = json.NewEncoder(w).Encode(page)
}
