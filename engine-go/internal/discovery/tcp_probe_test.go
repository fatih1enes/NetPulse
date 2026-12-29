package discovery

import (
	"context"
	"net"
	"net/netip"
	"testing"
	"time"
)

func TestProbeTCPPortsReportsEveryOpenPort(t *testing.T) {
	listen := func() (net.Listener, int) {
		ln, err := net.Listen("tcp4", "127.0.0.1:0")
		if err != nil {
			t.Fatal(err)
		}
		return ln, ln.Addr().(*net.TCPAddr).Port
	}
	a, portA := listen()
	defer func() { _ = a.Close() }()
	closed, portClosed := listen()
	_ = closed.Close()
	b, portB := listen()
	defer func() { _ = b.Close() }()

	ports := []OpenPortInfo{tcpPort(portA, "http"), tcpPort(portClosed, "https"), tcpPort(portB, "rtsp")}
	ip := netip.MustParseAddr("127.0.0.1")
	got := probeTCPPorts(context.Background(), ip, ports, 2*time.Second)
	if len(got) != 2 || got[0].Port != portA || got[1].Port != portB || *got[1].ServiceHint != "rtsp" {
		t.Fatalf("want ports %d and %d, got %+v", portA, portB, got)
	}

	// A device that answers ping still reports its open ports.
	if h := MergeNeighborWithProbe(DiscoveredHost{}, true, 1.5, got); h.Source != "icmp_echo" || len(h.OpenPorts) != 2 {
		t.Fatalf("open ports lost on a host that answers ping: %+v", h)
	}

	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if got := probeTCPPorts(ctx, ip, ports, time.Second); got != nil {
		t.Fatalf("want no probes after cancel, got %+v", got)
	}
}
