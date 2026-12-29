package discovery

import (
	"context"
	"net"
	"net/netip"
	"strconv"
	"sync"
	"time"
)

func tcpPort(port int, hint string) OpenPortInfo {
	return OpenPortInfo{Port: port, Transport: "tcp", ServiceHint: &hint}
}

// probeTCPPorts returns those of ports that accept a TCP connection, in the given order.
// Connections are closed right away; nothing is sent.
func probeTCPPorts(ctx context.Context, ip netip.Addr, ports []OpenPortInfo, timeout time.Duration) []OpenPortInfo {
	if ctx.Err() != nil {
		return nil
	}
	dialer := net.Dialer{Timeout: timeout}
	open := make([]bool, len(ports))
	var wg sync.WaitGroup
	for i, p := range ports {
		wg.Add(1)
		go func() {
			defer wg.Done()
			conn, err := dialer.DialContext(ctx, "tcp4", net.JoinHostPort(ip.String(), strconv.Itoa(p.Port)))
			if err == nil {
				_ = conn.Close()
				open[i] = true
			}
		}()
	}
	wg.Wait()
	var out []OpenPortInfo
	for i, p := range ports {
		if open[i] {
			out = append(out, p)
		}
	}
	return out
}
