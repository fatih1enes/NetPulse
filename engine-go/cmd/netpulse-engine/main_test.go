package main

import (
	"strings"
	"testing"
)

func TestEngineInfoAndRaceSafety(t *testing.T) {
	if got := EngineInfo(); !strings.HasPrefix(got, "netpulse-engine ") {
		t.Fatalf("unexpected EngineInfo output: %q", got)
	}
	if got := runConcurrentCheck(); got != 4 {
		t.Fatalf("expected concurrent count 4, got %d", got)
	}
}
