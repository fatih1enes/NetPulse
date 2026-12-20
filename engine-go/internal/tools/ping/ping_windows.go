//go:build windows

package ping

import (
	"context"
	"net/netip"
	"time"

	win "netpulse/engine/internal/adapters/windows"
)

func defaultEcho(ctx context.Context, target netip.Addr, scopeID uint32, timeout time.Duration) EchoResult {
	if err := ctx.Err(); err != nil {
		return EchoResult{Err: err}
	}
	if target.Is4() {
		rtt, ok, err := win.ICMPEchoV4(target, timeout)
		return EchoResult{OK: ok, RTTMs: rtt, Err: err}
	}
	if target.Is6() {
		// Strictly synchronous Icmp6SendEcho2 (Event=0, ApcRoutine=0).
		rtt, ok, err := win.ICMPEchoV6Sync(target, scopeID, timeout)
		return EchoResult{OK: ok, RTTMs: rtt, Err: err}
	}
	return EchoResult{}
}
