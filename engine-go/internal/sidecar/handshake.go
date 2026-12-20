package sidecar

import (
	"bufio"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"strings"
)

const (
	// MinBearerTokenBytes enforces a 256-bit (32-byte) session bearer token.
	MinBearerTokenBytes = 32
	maxHandshakeBytes   = 4096
)

var (
	// ErrTokenInCLIArgs indicates forbidden CLI token passing.
	ErrTokenInCLIArgs = errors.New("bearer token must not be passed via CLI arguments")
	// ErrInvalidHandshake indicates malformed or weak stdin handshake JSON.
	ErrInvalidHandshake = errors.New("invalid stdin handshake")
)

// HandshakeRequest is read as a single JSON line from stdin.
type HandshakeRequest struct {
	Token  string `json:"token"`
	DBPath string `json:"db_path"`
}

// ReadyMessage is written as the sole JSON line to stdout.
type ReadyMessage struct {
	Event string `json:"event"`
	Port  int    `json:"port"`
	PID   int    `json:"pid"`
}

// RejectTokenInArgs fails fast if any CLI argument attempts to supply a token.
func RejectTokenInArgs(args []string) error {
	for _, arg := range args {
		lower := strings.ToLower(strings.TrimSpace(arg))
		if lower == "--token" || lower == "-token" ||
			strings.HasPrefix(lower, "--token=") ||
			strings.HasPrefix(lower, "-token=") ||
			strings.HasPrefix(lower, "--bearer") ||
			strings.HasPrefix(lower, "-bearer") {
			return ErrTokenInCLIArgs
		}
	}
	return nil
}

// ReadHandshake reads and validates the single-line JSON handshake from stdin.
func ReadHandshake(r io.Reader) (HandshakeRequest, error) {
	limited := io.LimitReader(r, maxHandshakeBytes)
	scanner := bufio.NewScanner(limited)
	if !scanner.Scan() {
		if err := scanner.Err(); err != nil {
			return HandshakeRequest{}, fmt.Errorf("%w: %v", ErrInvalidHandshake, err)
		}
		return HandshakeRequest{}, fmt.Errorf("%w: empty stdin", ErrInvalidHandshake)
	}
	var req HandshakeRequest
	if err := json.Unmarshal(scanner.Bytes(), &req); err != nil {
		return HandshakeRequest{}, fmt.Errorf("%w: %v", ErrInvalidHandshake, err)
	}
	rawToken := strings.TrimSpace(req.Token)
	decoded, err := hex.DecodeString(rawToken)
	if err != nil || len(decoded) < MinBearerTokenBytes {
		return HandshakeRequest{}, fmt.Errorf("%w: token must be hex-encoded >= %d bytes (256-bit)", ErrInvalidHandshake, MinBearerTokenBytes)
	}
	req.Token = rawToken
	return req, nil
}

// WriteReady writes exactly one JSON line announcing the bound loopback port.
func WriteReady(w io.Writer, port, pid int) error {
	if port <= 0 || port > 65535 {
		return fmt.Errorf("invalid loopback port: %d", port)
	}
	payload, err := json.Marshal(ReadyMessage{
		Event: "ready",
		Port:  port,
		PID:   pid,
	})
	if err != nil {
		return err
	}
	payload = append(payload, '\n')
	_, err = w.Write(payload)
	return err
}
