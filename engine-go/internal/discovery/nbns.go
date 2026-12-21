package discovery

import (
	"context"
	"encoding/binary"
	"net"
	"net/netip"
	"strings"
	"time"
)

const (
	nbnsPort       = 137
	maxNBNSPacket  = 1024
	nbnsNameLen    = 15
	nbnsEntryBytes = 18
)

// ResolveHostnamePTR performs a bounded reverse DNS PTR lookup and strips any trailing dot.
// Returns "" on timeout, error, or empty result (never fabricates hostnames).
func ResolveHostnamePTR(ctx context.Context, ip string, timeout time.Duration) string {
	addr, err := netip.ParseAddr(strings.TrimSpace(ip))
	if err != nil || !addr.IsValid() {
		return ""
	}
	if timeout <= 0 {
		timeout = 500 * time.Millisecond
	}
	lookupCtx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()

	names, err := net.DefaultResolver.LookupAddr(lookupCtx, addr.String())
	if err != nil || len(names) == 0 {
		return ""
	}
	for _, raw := range names {
		cleaned := strings.TrimSuffix(strings.TrimSpace(raw), ".")
		if cleaned != "" && cleaned != addr.String() {
			return cleaned
		}
	}
	return ""
}

// BuildNBNSNodeStatusQuery builds a minimal RFC 1002 NetBIOS Node Status (NBSTAT) UDP 137 request.
func BuildNBNSNodeStatusQuery(txID uint16) []byte {
	// 12-byte header + 34-byte encoded "*" wildcard name + 4-byte QTYPE/QCLASS = 50 bytes.
	pkt := make([]byte, 50)
	binary.BigEndian.PutUint16(pkt[0:2], txID)
	binary.BigEndian.PutUint16(pkt[2:4], 0x0000) // Standard query
	binary.BigEndian.PutUint16(pkt[4:6], 1)      // QDCOUNT = 1

	// Length byte (32) + first-level encoded "*" followed by 15 null bytes.
	pkt[12] = 32
	// '*' = 0x2A -> 'C' (0x43), 'K' (0x4B)
	pkt[13] = 'C'
	pkt[14] = 'K'
	for i := 0; i < 15; i++ {
		// 0x00 -> 'A' (0x41), 'A' (0x41)
		pkt[15+i*2] = 'A'
		pkt[15+i*2+1] = 'A'
	}
	pkt[45] = 0x00 // Root label terminator

	binary.BigEndian.PutUint16(pkt[46:48], 0x0021) // QTYPE = NBSTAT (33)
	binary.BigEndian.PutUint16(pkt[48:50], 0x0001) // QCLASS = IN (1)
	return pkt
}

// ParseNBNSNodeStatusResponse safely parses an RFC 1002 NBSTAT reply and extracts
// the first unique Workstation (0x00) or File Server (0x20) NetBIOS name.
// Malformed or truncated packets return "" without panicking.
func ParseNBNSNodeStatusResponse(raw []byte) string {
	if len(raw) < 57 || len(raw) > maxNBNSPacket {
		return ""
	}
	// Check QR=1 (response) and ANCOUNT >= 1.
	flags := binary.BigEndian.Uint16(raw[2:4])
	if flags&0x8000 == 0 {
		return ""
	}
	ancount := binary.BigEndian.Uint16(raw[6:8])
	if ancount == 0 {
		return ""
	}

	// Walk past the question/answer name (supporting either label sequence or compression pointer).
	pos := 12
	skipName := func() bool {
		for steps := 0; steps < 64 && pos < len(raw); steps++ {
			b := raw[pos]
			if b == 0 {
				pos++
				return true
			}
			if b&0xC0 == 0xC0 {
				if pos+1 >= len(raw) {
					return false
				}
				pos += 2
				return true
			}
			pos += int(b) + 1
		}
		return false
	}

	qdcount := binary.BigEndian.Uint16(raw[4:6])
	for range qdcount {
		if !skipName() || pos+4 > len(raw) {
			return ""
		}
		pos += 4 // QTYPE + QCLASS
	}

	for range ancount {
		if !skipName() || pos+10 > len(raw) {
			return ""
		}
		rrType := binary.BigEndian.Uint16(raw[pos : pos+2])
		rdLen := int(binary.BigEndian.Uint16(raw[pos+8 : pos+10]))
		pos += 10
		if pos+rdLen > len(raw) {
			return ""
		}
		if rrType == 0x0021 && rdLen >= 1 {
			numNames := int(raw[pos])
			namesStart := pos + 1
			maxAvail := (rdLen - 1) / nbnsEntryBytes
			if numNames > maxAvail {
				numNames = maxAvail
			}
			var fallback string
			for i := 0; i < numNames; i++ {
				off := namesStart + i*nbnsEntryBytes
				nameBytes := raw[off : off+nbnsNameLen]
				suffix := raw[off+nbnsNameLen]
				nameFlags := binary.BigEndian.Uint16(raw[off+16 : off+18])
				if nameFlags&0x8000 != 0 {
					// Group name (e.g. WORKGROUP) — skip.
					continue
				}
				name := strings.TrimSpace(cleanASCII(nameBytes))
				if name == "" {
					continue
				}
				if suffix == 0x00 {
					return name
				}
				if suffix == 0x20 && fallback == "" {
					fallback = name
				}
			}
			return fallback
		}
		pos += rdLen
	}
	return ""
}

func cleanASCII(b []byte) string {
	var sb strings.Builder
	for _, c := range b {
		if c >= 0x20 && c <= 0x7E {
			sb.WriteByte(c)
		}
	}
	return sb.String()
}

// QueryNBNS sends a single bounded UDP 137 NBSTAT query to targetAddr (IP or IP:port).
// Never broadcasts; returns "" on timeout or error.
func QueryNBNS(ctx context.Context, targetAddr string, timeout time.Duration) string {
	trimmed := strings.TrimSpace(targetAddr)
	if trimmed == "" {
		return ""
	}
	if _, _, err := net.SplitHostPort(trimmed); err != nil {
		addr, aErr := netip.ParseAddr(trimmed)
		if aErr != nil || !addr.Is4() {
			return ""
		}
		trimmed = net.JoinHostPort(addr.String(), "137")
	}
	if timeout <= 0 {
		timeout = 350 * time.Millisecond
	}
	dst, err := net.ResolveUDPAddr("udp4", trimmed)
	if err != nil {
		return ""
	}
	conn, err := net.DialUDP("udp4", nil, dst)
	if err != nil {
		return ""
	}
	defer func() { _ = conn.Close() }()

	deadline := time.Now().Add(timeout)
	if ctxDeadline, ok := ctx.Deadline(); ok && ctxDeadline.Before(deadline) {
		deadline = ctxDeadline
	}
	_ = conn.SetDeadline(deadline)
	stopCancel := context.AfterFunc(ctx, func() {
		_ = conn.SetDeadline(time.Now())
	})
	defer stopCancel()

	if _, err := conn.Write(BuildNBNSNodeStatusQuery(0x4E50)); err != nil {
		return ""
	}
	buf := make([]byte, maxNBNSPacket)
	n, err := conn.Read(buf)
	if err != nil {
		return ""
	}
	return ParseNBNSNodeStatusResponse(buf[:n])
}
