package wol

import (
	"errors"
	"fmt"
	"net"
	"net/netip"
	"regexp"
	"strconv"
	"strings"
)

const (
	// MagicPacketLen is 6 bytes of 0xFF followed by 16 repetitions of the 6-byte target MAC.
	MagicPacketLen = 102
	// DefaultWoLPort is UDP discard port 9.
	DefaultWoLPort = 9
)

var (
	// ErrInvalidMAC rejects malformed, multicast, or broadcast MAC targets.
	ErrInvalidMAC = errors.New("invalid Wake-on-LAN target MAC")
	// ErrLimitedBroadcastForbidden enforces subnet-directed broadcast only (never 255.255.255.255).
	ErrLimitedBroadcastForbidden = errors.New("255.255.255.255 limited broadcast is forbidden")

	macCleanRe = regexp.MustCompile(`[^0-9A-Fa-f]`)
)

// UDPSender abstracts UDP packet transmission for offline unit tests.
type UDPSender func(localAddr netip.Addr, dstAddr netip.Addr, port int, packet []byte) error

// SendResult reports the exact subnet-directed broadcast target and packet length.
type SendResult struct {
	TargetMAC          string `json:"target_mac"`
	DirectedBroadcast  string `json:"directed_broadcast"`
	Port               int    `json:"port"`
	BytesSent          int    `json:"bytes_sent"`
}

// ParseTargetMAC validates a unicast 48-bit MAC (rejects multicast and broadcast).
func ParseTargetMAC(raw string) ([6]byte, string, error) {
	var out [6]byte
	cleaned := strings.ToUpper(macCleanRe.ReplaceAllString(strings.TrimSpace(raw), ""))
	if len(cleaned) != 12 {
		return out, "", fmt.Errorf("%w: expected 12 hex digits", ErrInvalidMAC)
	}
	for i := 0; i < 6; i++ {
		v, err := strconv.ParseUint(cleaned[i*2:i*2+2], 16, 8)
		if err != nil {
			return out, "", ErrInvalidMAC
		}
		out[i] = byte(v)
	}
	if out == [6]byte{0, 0, 0, 0, 0, 0} {
		return out, "", fmt.Errorf("%w: all-zero MAC", ErrInvalidMAC)
	}
	if out == [6]byte{0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF} {
		return out, "", fmt.Errorf("%w: broadcast MAC forbidden", ErrInvalidMAC)
	}
	if (out[0] & 0x01) != 0 {
		return out, "", fmt.Errorf("%w: multicast MAC forbidden", ErrInvalidMAC)
	}
	norm := fmt.Sprintf("%02X:%02X:%02X:%02X:%02X:%02X", out[0], out[1], out[2], out[3], out[4], out[5])
	return out, norm, nil
}

// BuildMagicPacket constructs the standard 102-byte WoL magic packet.
func BuildMagicPacket(mac [6]byte) [MagicPacketLen]byte {
	var pkt [MagicPacketLen]byte
	for i := 0; i < 6; i++ {
		pkt[i] = 0xFF
	}
	for rep := 0; rep < 16; rep++ {
		copy(pkt[6+rep*6:], mac[:])
	}
	return pkt
}

// SubnetDirectedBroadcast computes the IPv4 subnet directed broadcast address.
// Strictly rejects 255.255.255.255, IPv6, and /31+/32 prefixes.
func SubnetDirectedBroadcast(prefix netip.Prefix) (netip.Addr, error) {
	if !prefix.IsValid() || !prefix.Addr().Is4() {
		return netip.Addr{}, errors.New("valid IPv4 interface prefix required")
	}
	if prefix.Bits() >= 31 || prefix.Bits() <= 0 {
		return netip.Addr{}, fmt.Errorf("prefix /%d does not have a valid directed broadcast", prefix.Bits())
	}
	masked := prefix.Masked().Addr().As4()
	hostBits := uint(32 - prefix.Bits())
	ipNum := uint32(masked[0])<<24 | uint32(masked[1])<<16 | uint32(masked[2])<<8 | uint32(masked[3])
	bcastNum := ipNum | ((uint32(1) << hostBits) - 1)
	bcast := netip.AddrFrom4([4]byte{
		byte(bcastNum >> 24),
		byte(bcastNum >> 16),
		byte(bcastNum >> 8),
		byte(bcastNum),
	})
	if bcast == netip.AddrFrom4([4]byte{255, 255, 255, 255}) {
		return netip.Addr{}, ErrLimitedBroadcastForbidden
	}
	return bcast, nil
}

// Send transmits a 102-byte magic packet strictly to the subnet directed broadcast.
func Send(localPrefix netip.Prefix, targetMAC string, port int, sender UDPSender) (SendResult, error) {
	mac, norm, err := ParseTargetMAC(targetMAC)
	if err != nil {
		return SendResult{}, err
	}
	bcast, err := SubnetDirectedBroadcast(localPrefix)
	if err != nil {
		return SendResult{}, err
	}
	if port <= 0 || port > 65535 {
		port = DefaultWoLPort
	}
	pkt := BuildMagicPacket(mac)
	if sender == nil {
		sender = defaultUDPSender
	}
	if err := sender(localPrefix.Addr(), bcast, port, pkt[:]); err != nil {
		return SendResult{}, err
	}
	return SendResult{
		TargetMAC:         norm,
		DirectedBroadcast: bcast.String(),
		Port:              port,
		BytesSent:         len(pkt),
	}, nil
}

func defaultUDPSender(localAddr, dstAddr netip.Addr, port int, packet []byte) error {
	laddr := &net.UDPAddr{IP: net.IP(localAddr.AsSlice()), Port: 0}
	raddr := &net.UDPAddr{IP: net.IP(dstAddr.AsSlice()), Port: port}
	conn, err := net.DialUDP("udp4", laddr, raddr)
	if err != nil {
		return err
	}
	defer func() { _ = conn.Close() }()
	_, err = conn.Write(packet)
	return err
}
