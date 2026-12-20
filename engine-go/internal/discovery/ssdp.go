package discovery

import (
	"bytes"
	"context"
	"encoding/xml"
	"fmt"
	"net"
	"net/netip"
	"strings"
	"time"

	"golang.org/x/net/ipv4"
)

const (
	ssdpMulticastAddr = "239.255.255.250:1900"
	ssdpDefaultST     = "ssdp:all"
	maxSSDPPacketSize = 8192
	maxSSDPSeen       = 512
	maxSSDPPackets    = 2048
)

// SSDPAnnouncement holds parsed fields from an SSDP M-SEARCH response.
type SSDPAnnouncement struct {
	FromIP       string
	Location     string
	USN          string
	ST           string
	Server       string
	ExtractedMAC string
	MACReason    string
}

// SSDPDeviceDescription holds safe fields parsed from an UPnP root device XML.
type SSDPDeviceDescription struct {
	FriendlyName     string
	Manufacturer     string
	ModelName        string
	ModelDescription string
	DeviceType       string
	UDN              string
}

// BuildSSDPSearchRequest constructs a compliant SSDP M-SEARCH datagram.
func BuildSSDPSearchRequest(st string, mxSeconds int) []byte {
	if strings.TrimSpace(st) == "" {
		st = ssdpDefaultST
	}
	if mxSeconds < 1 || mxSeconds > 5 {
		mxSeconds = 2
	}
	return []byte(fmt.Sprintf(
		"M-SEARCH * HTTP/1.1\r\nHOST: %s\r\nMAN: \"ssdp:discover\"\r\nMX: %d\r\nST: %s\r\n\r\n",
		ssdpMulticastAddr, mxSeconds, st,
	))
}

// ParseSSDPResponse parses raw SSDP UDP response headers without following URLs.
func ParseSSDPResponse(raw []byte, fromIP string) (SSDPAnnouncement, bool) {
	if len(raw) == 0 || len(raw) > maxSSDPPacketSize {
		return SSDPAnnouncement{}, false
	}
	text := strings.ReplaceAll(string(raw), "\r\n", "\n")
	lines := strings.Split(text, "\n")
	if len(lines) == 0 {
		return SSDPAnnouncement{}, false
	}
	first := strings.ToUpper(strings.TrimSpace(lines[0]))
	if !strings.HasPrefix(first, "HTTP/1.") && !strings.HasPrefix(first, "NOTIFY ") {
		return SSDPAnnouncement{}, false
	}

	ann := SSDPAnnouncement{FromIP: fromIP}
	for _, line := range lines[1:] {
		line = strings.TrimSpace(line)
		if line == "" {
			break
		}
		colon := strings.IndexByte(line, ':')
		if colon <= 0 {
			continue
		}
		k := strings.ToLower(strings.TrimSpace(line[:colon]))
		v := strings.TrimSpace(line[colon+1:])
		switch k {
		case "location":
			ann.Location = v
		case "usn":
			ann.USN = v
		case "st", "nt":
			ann.ST = v
		case "server":
			ann.Server = v
		}
	}
	if ann.Location == "" && ann.USN == "" && ann.ST == "" {
		return SSDPAnnouncement{}, false
	}
	if ann.USN != "" {
		if mac, ok, reason := ExtractSSDPUDNMAC(ann.USN); ok {
			ann.ExtractedMAC = mac
			ann.MACReason = reason
		} else {
			ann.MACReason = reason
		}
	}
	return ann, true
}

// ParseSSDPDeviceXML safely validates and parses an UPnP root device XML document.
func ParseSSDPDeviceXML(data []byte) (SSDPDeviceDescription, error) {
	if err := CheckXMLSafety(data, MaxDiscoveryBodyBytes, MaxXMLNestingDepth); err != nil {
		return SSDPDeviceDescription{}, err
	}
	var root struct {
		Device struct {
			FriendlyName     string `xml:"friendlyName"`
			Manufacturer     string `xml:"manufacturer"`
			ModelName        string `xml:"modelName"`
			ModelDescription string `xml:"modelDescription"`
			DeviceType       string `xml:"deviceType"`
			UDN              string `xml:"UDN"`
		} `xml:"device"`
	}
	dec := xml.NewDecoder(bytes.NewReader(data))
	dec.Entity = map[string]string{}
	if err := dec.Decode(&root); err != nil {
		return SSDPDeviceDescription{}, fmt.Errorf("%w: %v", ErrXMLUnsafe, err)
	}
	return SSDPDeviceDescription{
		FriendlyName:     strings.TrimSpace(root.Device.FriendlyName),
		Manufacturer:     strings.TrimSpace(root.Device.Manufacturer),
		ModelName:        strings.TrimSpace(root.Device.ModelName),
		ModelDescription: strings.TrimSpace(root.Device.ModelDescription),
		DeviceType:       strings.TrimSpace(root.Device.DeviceType),
		UDN:              strings.TrimSpace(root.Device.UDN),
	}, nil
}

// DiscoverSSDP sends pure-Go multicast M-SEARCH bound to the selected interface
// (using golang.org/x/net/ipv4 SetMulticastInterface — no koron/go-ssdp).
func DiscoverSSDP(ctx context.Context, ifaceName string, timeout time.Duration, targetAddr string) ([]SSDPAnnouncement, error) {
	if timeout <= 0 {
		timeout = 3 * time.Second
	}
	if targetAddr == "" {
		targetAddr = ssdpMulticastAddr
	}
	dst, err := net.ResolveUDPAddr("udp4", targetAddr)
	if err != nil {
		return nil, err
	}

	pc, err := net.ListenPacket("udp4", "0.0.0.0:0")
	if err != nil {
		return nil, err
	}
	defer func() { _ = pc.Close() }()

	p4 := ipv4.NewPacketConn(pc)
	if ifaceName != "" {
		if ifi, err := net.InterfaceByName(ifaceName); err == nil {
			_ = p4.SetMulticastInterface(ifi)
		}
	}
	_ = p4.SetMulticastTTL(2)

	deadline := time.Now().Add(timeout)
	if ctxDeadline, ok := ctx.Deadline(); ok && ctxDeadline.Before(deadline) {
		deadline = ctxDeadline
	}
	_ = pc.SetDeadline(deadline)
	stopCancel := context.AfterFunc(ctx, func() {
		_ = pc.SetDeadline(time.Now())
	})
	defer stopCancel()

	req := BuildSSDPSearchRequest(ssdpDefaultST, 2)
	if _, err := pc.WriteTo(req, dst); err != nil {
		return nil, err
	}

	seen := make(map[string]SSDPAnnouncement)
	buf := make([]byte, maxSSDPPacketSize)
	packets := 0
	for {
		select {
		case <-ctx.Done():
			return mapValuesSSDP(seen), nil
		default:
		}
		if packets >= maxSSDPPackets {
			break
		}
		n, addr, err := pc.ReadFrom(buf)
		if err != nil {
			break
		}
		packets++
		fromIP := ""
		if ua, ok := addr.(*net.UDPAddr); ok {
			if ip, ok := netip.AddrFromSlice(ua.IP.To4()); ok {
				fromIP = ip.String()
			}
		}
		ann, ok := ParseSSDPResponse(buf[:n], fromIP)
		if !ok {
			continue
		}
		key := fromIP + "|" + ann.USN + "|" + ann.Location
		if _, exists := seen[key]; !exists && len(seen) >= maxSSDPSeen {
			continue
		}
		seen[key] = ann
	}
	return mapValuesSSDP(seen), nil
}

func mapValuesSSDP(m map[string]SSDPAnnouncement) []SSDPAnnouncement {
	out := make([]SSDPAnnouncement, 0, len(m))
	for _, v := range m {
		out = append(out, v)
	}
	return out
}
