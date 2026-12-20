//go:build !windows

package ping

import (
	"context"
	"net"
	"net/netip"
	"time"
)

// defaultEcho provides a non-Windows TCP fallback (full Linux ICMP arrives in v2.0).
func defaultEcho(ctx context.Context, target netip.Addr, _ uint32, timeout time.Duration) EchoResult {
	dialer := net.Dialer{Timeout: timeout}
	start := time.Now()
	conn, err := dialer.DialContext(ctx, "tcp", net.JoinHostPort(target.String(), "80"))
	if err != nil {
		return EchoResult{OK: false, Err: err}
	}
	_ = conn.Close()
	return EchoResult{OK: true, RTTMs: float64(time.Since(start).Microseconds()) / 1000.0}
}
