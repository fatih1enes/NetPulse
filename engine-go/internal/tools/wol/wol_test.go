package wol_test

import (
	"bytes"
	"errors"
	"net/netip"
	"testing"

	"netpulse/engine/internal/tools/wol"
)

func TestWoLMagicPacketAndDirectedBroadcastOnly(t *testing.T) {
	// Reject invalid/multicast/broadcast MACs
	for _, bad := range []string{"", "ZZ:11:22:33:44:55", "00:00:00:00:00:00", "FF:FF:FF:FF:FF:FF", "01:00:5E:00:00:01"} {
		if _, err := wol.Send(netip.MustParsePrefix("192.168.1.42/24"), bad, 9, nil); !errors.Is(err, wol.ErrInvalidMAC) {
			t.Fatalf("expected ErrInvalidMAC for %q, got %v", bad, err)
		}
	}

	// Reject /32, /0, and IPv6
	for _, badPref := range []string{"192.168.1.1/32", "0.0.0.0/0", "fe80::1/64"} {
		if _, err := wol.SubnetDirectedBroadcast(netip.MustParsePrefix(badPref)); err == nil {
			t.Fatalf("expected error for prefix %q", badPref)
		}
	}

	var gotDst netip.Addr
	var gotPort int
	var gotPkt []byte
	res, err := wol.Send(
		netip.MustParsePrefix("10.20.0.50/22"),
		"aa:bb:cc:11:22:33",
		9,
		func(_ netip.Addr, dst netip.Addr, port int, pkt []byte) error {
			gotDst = dst
			gotPort = port
			gotPkt = append([]byte(nil), pkt...)
			return nil
		},
	)
	if err != nil {
		t.Fatalf("Send: %v", err)
	}
	if gotDst.String() != "10.20.3.255" || gotDst.String() == "255.255.255.255" {
		t.Fatalf("expected subnet directed broadcast 10.20.3.255, got %s", gotDst)
	}
	if gotPort != 9 || len(gotPkt) != 102 || res.BytesSent != 102 {
		t.Fatalf("unexpected port/len: port=%d len=%d", gotPort, len(gotPkt))
	}
	if !bytes.Equal(gotPkt[:6], []byte{0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF}) {
		t.Fatalf("missing 6-byte FF sync stream")
	}
	macBytes := []byte{0xAA, 0xBB, 0xCC, 0x11, 0x22, 0x33}
	for rep := 0; rep < 16; rep++ {
		off := 6 + rep*6
		if !bytes.Equal(gotPkt[off:off+6], macBytes) {
			t.Fatalf("mac mismatch at repetition %d", rep)
		}
	}
}
