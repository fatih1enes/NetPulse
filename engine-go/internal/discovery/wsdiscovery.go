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

	"github.com/google/uuid"
	"golang.org/x/net/ipv4"
)

const (
	wsDiscoveryMulticastAddr = "239.255.255.250:3702"
	maxWSDiscoveryPacketSize = 16384
	maxONVIFSeen             = 512
	maxONVIFPackets          = 2048
)

// ONVIFProbeMatch captures safe metadata parsed from a WS-Discovery ProbeMatch reply.
type ONVIFProbeMatch struct {
	FromIP     string
	EndpointID string
	Types      string
	Scopes     []string
	XAddrs     []string
}

// BuildONVIFProbe builds a minimal SOAP WS-Discovery Probe for NetworkVideoTransmitter.
func BuildONVIFProbe(messageID string) []byte {
	if strings.TrimSpace(messageID) == "" {
		messageID = "urn:uuid:" + uuid.NewString()
	}
	return []byte(fmt.Sprintf(`<?xml version="1.0" encoding="UTF-8"?>
<e:Envelope xmlns:e="http://www.w3.org/2003/05/soap-envelope"
            xmlns:w="http://schemas.xmlsoap.org/ws/2004/08/addressing"
            xmlns:d="http://schemas.xmlsoap.org/ws/2005/04/discovery"
            xmlns:dn="http://www.onvif.org/ver10/network/wsdl">
  <e:Header>
    <w:MessageID>%s</w:MessageID>
    <w:To e:mustUnderstand="true">urn:schemas-xmlsoap-org:ws:2005:04:discovery</w:To>
    <w:Action a:mustUnderstand="true" xmlns:a="http://www.w3.org/2003/05/soap-envelope">http://schemas.xmlsoap.org/ws/2005/04/discovery/Probe</w:Action>
  </e:Header>
  <e:Body>
    <d:Probe>
      <d:Types>dn:NetworkVideoTransmitter</d:Types>
    </d:Probe>
  </e:Body>
</e:Envelope>`, messageID))
}

// ParseONVIFProbeMatchXML safely validates and parses a WS-Discovery ProbeMatch SOAP envelope.
func ParseONVIFProbeMatchXML(data []byte, fromIP string) (ONVIFProbeMatch, error) {
	if err := CheckXMLSafety(data, MaxDiscoveryBodyBytes, MaxXMLNestingDepth); err != nil {
		return ONVIFProbeMatch{}, err
	}
	type probeMatchItem struct {
		EndpointAddress string `xml:"EndpointReference>Address"`
		Types           string `xml:"Types"`
		Scopes          string `xml:"Scopes"`
		XAddrs          string `xml:"XAddrs"`
	}
	var env struct {
		Matches []probeMatchItem `xml:"Body>ProbeMatches>ProbeMatch"`
	}
	dec := xml.NewDecoder(bytes.NewReader(data))
	dec.Entity = map[string]string{}
	if err := dec.Decode(&env); err != nil {
		return ONVIFProbeMatch{}, fmt.Errorf("%w: %v", ErrXMLUnsafe, err)
	}
	if len(env.Matches) == 0 {
		return ONVIFProbeMatch{}, fmt.Errorf("%w: no ProbeMatch element found", ErrXMLUnsafe)
	}
	m := env.Matches[0]
	return ONVIFProbeMatch{
		FromIP:     fromIP,
		EndpointID: strings.TrimSpace(m.EndpointAddress),
		Types:      strings.TrimSpace(m.Types),
		Scopes:     strings.Fields(m.Scopes),
		XAddrs:     strings.Fields(m.XAddrs),
	}, nil
}

// DiscoverONVIF sends a bounded WS-Discovery UDP 3702 Probe on the selected interface.
func DiscoverONVIF(ctx context.Context, ifaceName string, timeout time.Duration, targetAddr string) ([]ONVIFProbeMatch, error) {
	if timeout <= 0 {
		timeout = 3 * time.Second
	}
	if targetAddr == "" {
		targetAddr = wsDiscoveryMulticastAddr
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

	probe := BuildONVIFProbe("")
	if _, err := pc.WriteTo(probe, dst); err != nil {
		return nil, err
	}

	seen := make(map[string]ONVIFProbeMatch)
	buf := make([]byte, maxWSDiscoveryPacketSize)
	packets := 0
	for {
		select {
		case <-ctx.Done():
			return mapValuesONVIF(seen), nil
		default:
		}
		if packets >= maxONVIFPackets {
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
		pm, err := ParseONVIFProbeMatchXML(buf[:n], fromIP)
		if err != nil {
			continue
		}
		key := fromIP + "|" + pm.EndpointID
		if _, exists := seen[key]; !exists && len(seen) >= maxONVIFSeen {
			continue
		}
		seen[key] = pm
	}
	return mapValuesONVIF(seen), nil
}

func mapValuesONVIF(m map[string]ONVIFProbeMatch) []ONVIFProbeMatch {
	out := make([]ONVIFProbeMatch, 0, len(m))
	for _, v := range m {
		out = append(out, v)
	}
	return out
}
