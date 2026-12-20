package portscan_test

import (
	"context"
	"errors"
	"net"
	"net/netip"
	"strings"
	"syscall"
	"testing"
	"time"

	"netpulse/engine/internal/tools/portscan"
)

func TestPortScanRefusesExternalAndClassifiesErrors(t *testing.T) {
	_, err := portscan.Scan(context.Background(), netip.MustParseAddr("198.51.100.10"), portscan.Options{
		Ports:                 []int{80},
		AllowedOnLinkPrefixes: []netip.Prefix{netip.MustParsePrefix("192.168.1.0/24")},
	})
	if !errors.Is(err, portscan.ErrExternalTargetDenied) {
		t.Fatalf("expected ErrExternalTargetDenied, got %v", err)
	}

	if got := portscan.ClassifyDialError(syscall.Errno(10061)); got != "closed" {
		t.Fatalf("expected WSAECONNREFUSED -> closed, got %q", got)
	}
	if got := portscan.ClassifyDialError(syscall.Errno(10060)); got != "closed_or_filtered" {
		t.Fatalf("expected WSAETIMEDOUT -> closed_or_filtered, got %q", got)
	}

	// Open loopback listener + closed ephemeral port
	ln, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("Listen: %v", err)
	}
	defer func() { _ = ln.Close() }()
	openPort := ln.Addr().(*net.TCPAddr).Port

	ln2, _ := net.Listen("tcp4", "127.0.0.1:0")
	closedPort := ln2.Addr().(*net.TCPAddr).Port
	_ = ln2.Close()

	rep, err := portscan.Scan(context.Background(), netip.MustParseAddr("127.0.0.1"), portscan.Options{
		Ports:                []int{openPort, closedPort},
		AllowLoopbackForTest: true,
		Timeout:              400 * time.Millisecond,
	})
	if err != nil {
		t.Fatalf("Scan loopback: %v", err)
	}
	if !strings.Contains(rep.Notice, "Açık port") {
		t.Fatalf("missing safety notice: %q", rep.Notice)
	}
	states := map[int]string{}
	for _, r := range rep.Results {
		states[r.Port] = r.State
	}
	if states[openPort] != "open" {
		t.Fatalf("expected open port %d -> open, got %q", openPort, states[openPort])
	}
	if states[closedPort] != "closed" && states[closedPort] != "closed_or_filtered" {
		t.Fatalf("unexpected closed port state: %q", states[closedPort])
	}
}
