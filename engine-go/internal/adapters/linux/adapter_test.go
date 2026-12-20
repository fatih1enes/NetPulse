package linux_test

import (
	"testing"

	"netpulse/engine/internal/adapters/linux"
)

func TestPlatformName(t *testing.T) {
	if got := linux.PlatformName(); got != "linux-stub" {
		t.Fatalf("unexpected platform name: %q", got)
	}
}
