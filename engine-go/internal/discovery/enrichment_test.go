package discovery_test

import (
	"context"
	"encoding/binary"
	"fmt"
	"net"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"netpulse/engine/internal/discovery"
)

func buildFakeNBNSReply(workgroup, uniqueName string, suffix byte) []byte {
	pkt := make([]byte, 0, 128)
	hdr := make([]byte, 12)
	binary.BigEndian.PutUint16(hdr[0:2], 0x4E50)
	binary.BigEndian.PutUint16(hdr[2:4], 0x8400) // QR=1, AA=1
	binary.BigEndian.PutUint16(hdr[4:6], 0)      // QDCOUNT=0
	binary.BigEndian.PutUint16(hdr[6:8], 1)      // ANCOUNT=1
	pkt = append(pkt, hdr...)

	// Answer name: 0x00 root label
	pkt = append(pkt, 0x00)
	// TYPE=NBSTAT (0x0021), CLASS=IN (1), TTL=0, RDLENGTH
	entries := 2
	rdLen := 1 + entries*18
	rrHdr := make([]byte, 10)
	binary.BigEndian.PutUint16(rrHdr[0:2], 0x0021)
	binary.BigEndian.PutUint16(rrHdr[2:4], 0x0001)
	binary.BigEndian.PutUint32(rrHdr[4:8], 0)
	binary.BigEndian.PutUint16(rrHdr[8:10], uint16(rdLen))
	pkt = append(pkt, rrHdr...)
	pkt = append(pkt, byte(entries))

	addEntry := func(name string, sfx byte, flags uint16) {
		var entry [18]byte
		copy(entry[:15], []byte(fmt.Sprintf("%-15s", name)))
		entry[15] = sfx
		binary.BigEndian.PutUint16(entry[16:18], flags)
		pkt = append(pkt, entry[:]...)
	}
	// Group name first (must be skipped), then unique workstation name.
	addEntry(workgroup, 0x00, 0x8000)
	addEntry(uniqueName, suffix, 0x0400)
	return pkt
}

func TestNBNSQueryAndParse(t *testing.T) {
	if got := discovery.ParseNBNSNodeStatusResponse([]byte("short")); got != "" {
		t.Fatalf("expected empty string on truncated NBNS packet, got %q", got)
	}
	reply := buildFakeNBNSReply("WORKGROUP", "OFFICE-PC", 0x00)
	if got := discovery.ParseNBNSNodeStatusResponse(reply); got != "OFFICE-PC" {
		t.Fatalf("expected OFFICE-PC, got %q", got)
	}
	replySrv := buildFakeNBNSReply("WORKGROUP", "NAS-BOX", 0x20)
	if got := discovery.ParseNBNSNodeStatusResponse(replySrv); got != "NAS-BOX" {
		t.Fatalf("expected NAS-BOX, got %q", got)
	}

	// Loopback UDP NBNS responder.
	udp, err := net.ListenPacket("udp4", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen udp: %v", err)
	}
	defer func() { _ = udp.Close() }()
	go func() {
		buf := make([]byte, 256)
		n, addr, err := udp.ReadFrom(buf)
		if err != nil || n < 50 {
			return
		}
		_, _ = udp.WriteTo(reply, addr)
	}()

	ctx, cancel := context.WithTimeout(context.Background(), time.Second)
	defer cancel()
	got := discovery.QueryNBNS(ctx, udp.LocalAddr().String(), 500*time.Millisecond)
	if got != "OFFICE-PC" {
		t.Fatalf("QueryNBNS loopback expected OFFICE-PC, got %q", got)
	}
}

func TestEnrichmentBudgetAndCategoryInference(t *testing.T) {
	gentle := discovery.EnrichmentBudgetForProfile(discovery.RateProfileGentle)
	if gentle.TotalTimeout > 3*time.Second {
		t.Fatalf("expected gentle enrichment budget <= 3s, got %v", gentle.TotalTimeout)
	}
	cases := []struct {
		name string
		in   discovery.CategoryInput
		want string
	}{
		{"gateway", discovery.CategoryInput{IsGateway: true}, "router_gateway"},
		{"onvif_camera", discovery.CategoryInput{ONVIFProbeMatch: true}, "network_camera"},
		{"cam_vendor_with_port", discovery.CategoryInput{Vendor: "Reolink", OpenPorts: []int{554}}, "network_camera"},
		{"cam_vendor_without_port", discovery.CategoryInput{Vendor: "Reolink", OpenPorts: []int{80}}, "unknown"},
		{"generic_iot_only", discovery.CategoryInput{Vendor: "Espressif Inc.", OpenPorts: []int{554}}, "generic_iot_soc"},
		{"media_device", discovery.CategoryInput{MDNSServices: []string{"_airplay._tcp.local."}}, "media_device"},
		{"phone", discovery.CategoryInput{Hostname: "iPhone-15"}, "phone"},
		{"computer", discovery.CategoryInput{Hostname: "DESKTOP-DEV01"}, "computer"},
		{"unknown", discovery.CategoryInput{Hostname: "device-42"}, "unknown"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			if got := discovery.InferDeviceCategory(tc.in); got != tc.want {
				t.Fatalf("InferDeviceCategory(%+v) = %q, want %q", tc.in, got, tc.want)
			}
		})
	}
}

func TestEnrichHostsLoopbackSimulators(t *testing.T) {
	validXML := simFixture(t, "ssdp_device_valid.xml")
	probeMatch := simFixture(t, "onvif_probematch.xml")

	mux := http.NewServeMux()
	mux.HandleFunc("/desc.xml", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/xml")
		_, _ = w.Write(validXML)
	})
	httpSrv := httptest.NewServer(mux)
	defer httpSrv.Close()

	// SSDP simulator returning a valid UUID v1 global unicast MAC.
	ssdpUDP, err := net.ListenPacket("udp4", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen ssdp: %v", err)
	}
	defer func() { _ = ssdpUDP.Close() }()
	go func() {
		buf := make([]byte, 2048)
		n, addr, err := ssdpUDP.ReadFrom(buf)
		if err != nil || !strings.Contains(string(buf[:n]), "M-SEARCH") {
			return
		}
		reply := fmt.Sprintf(
			"HTTP/1.1 200 OK\r\nLOCATION: %s/desc.xml\r\nST: upnp:rootdevice\r\nUSN: uuid:550e8400-e29b-11d4-a716-001234567890::upnp:rootdevice\r\nSERVER: SimUPnP/1.0\r\n\r\n",
			httpSrv.URL,
		)
		_, _ = ssdpUDP.WriteTo([]byte(reply), addr)
	}()

	// ONVIF WS-Discovery simulator.
	onvifUDP, err := net.ListenPacket("udp4", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen onvif: %v", err)
	}
	defer func() { _ = onvifUDP.Close() }()
	go func() {
		buf := make([]byte, 4096)
		n, addr, err := onvifUDP.ReadFrom(buf)
		if err != nil || !strings.Contains(string(buf[:n]), "NetworkVideoTransmitter") {
			return
		}
		_, _ = onvifUDP.WriteTo(probeMatch, addr)
	}()

	hosts := []discovery.DiscoveredHost{
		{
			IP:     "127.0.0.1",
			Family: "ipv4",
			Scope:  "on_link",
			Source: "arp_neighbor",
		},
	}

	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	res := discovery.EnrichHosts(ctx, hosts, discovery.EnrichOptions{
		RateProfile:          discovery.RateProfileGentle,
		SSDPTargetAddr:       ssdpUDP.LocalAddr().String(),
		ONVIFTargetAddr:      onvifUDP.LocalAddr().String(),
		AllowLoopbackForTest: true,
		SkipRDNS:             true,
		SkipNBNS:             true,
		MDNSEntries: []discovery.MDNSServiceEntry{
			{
				Name: "sim-cam-01",
				Type: "_rtsp._tcp.local.",
				Host: "sim-cam-01.local.",
				Port: 554,
				IPv4: []string{"127.0.0.1"},
			},
		},
	})
	if res.MDNSCount != 1 || res.SSDPCount != 1 || res.ONVIFCount != 1 {
		t.Fatalf("unexpected enrichment counts: %+v", res)
	}
	h := hosts[0]
	if h.MAC == nil || *h.MAC != "00:12:34:56:78:90" || h.MACSource == nil || *h.MACSource != "ssdp" {
		t.Fatalf("expected SSDP UUID v1 MAC extraction with mac_source=ssdp, got mac=%v src=%v", h.MAC, h.MACSource)
	}
	if h.MDNSName == nil || *h.MDNSName != "sim-cam-01" {
		t.Fatalf("expected MDNSName sim-cam-01, got %v", h.MDNSName)
	}
	if h.SSDPDeclaredText == nil || !strings.Contains(*h.SSDPDeclaredText, "Reolink") {
		t.Fatalf("expected SSDPDeclaredText containing Reolink, got %v", h.SSDPDeclaredText)
	}
	if !h.ONVIFProbeMatch || len(h.ONVIFScopes) == 0 {
		t.Fatalf("expected ONVIF probe match and scopes, got match=%v scopes=%v", h.ONVIFProbeMatch, h.ONVIFScopes)
	}
	if len(h.Services) < 3 {
		t.Fatalf("expected mdns+ssdp+onvif services merged, got %+v", h.Services)
	}
}
