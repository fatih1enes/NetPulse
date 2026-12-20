package discovery_test

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/brutella/dnssd"

	"netpulse/engine/internal/discovery"
)

func simFixture(t *testing.T, name string) []byte {
	t.Helper()
	b, err := os.ReadFile(filepath.Join("..", "..", "..", "fixtures", "simulators", name))
	if err != nil {
		t.Fatalf("read simulator fixture %s: %v", name, err)
	}
	return b
}

func TestSimulatorsSSDPLoopbackAndNegatives(t *testing.T) {
	validXML := simFixture(t, "ssdp_device_valid.xml")
	xxeXML := simFixture(t, "ssdp_device_xxe.xml")

	mux := http.NewServeMux()
	mux.HandleFunc("/desc.xml", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/xml")
		_, _ = w.Write(validXML)
	})
	mux.HandleFunc("/xxe.xml", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/xml")
		_, _ = w.Write(xxeXML)
	})
	mux.HandleFunc("/redir.xml", func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, "http://169.254.169.254/latest/meta-data/", http.StatusFound)
	})
	httpSrv := httptest.NewServer(mux)
	defer httpSrv.Close()

	// Loopback UDP responder simulating SSDP M-SEARCH reply.
	udpConn, err := net.ListenPacket("udp4", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen udp: %v", err)
	}
	defer func() { _ = udpConn.Close() }()
	go func() {
		buf := make([]byte, 2048)
		n, addr, err := udpConn.ReadFrom(buf)
		if err != nil || !strings.Contains(string(buf[:n]), "M-SEARCH") {
			return
		}
		reply := fmt.Sprintf(
			"HTTP/1.1 200 OK\r\nLOCATION: %s/desc.xml\r\nST: upnp:rootdevice\r\nUSN: uuid:550e8400-e29b-11d4-a716-001234567890::upnp:rootdevice\r\nSERVER: SimUPnP/1.0\r\n\r\n",
			httpSrv.URL,
		)
		_, _ = udpConn.WriteTo([]byte(reply), addr)
	}()

	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	anns, err := discovery.DiscoverSSDP(ctx, "", 500*time.Millisecond, udpConn.LocalAddr().String())
	if err != nil {
		t.Fatalf("DiscoverSSDP loopback: %v", err)
	}
	if len(anns) != 1 || anns[0].ExtractedMAC != "00:12:34:56:78:90" {
		t.Fatalf("unexpected SSDP announcements: %+v", anns)
	}

	// Production SSRF policy MUST reject loopback LOCATION.
	if _, err := discovery.FetchDiscoveryXML(ctx, discovery.SSRFPolicy{}, anns[0].Location); !errors.Is(err, discovery.ErrSSRFBlocked) {
		t.Fatalf("expected production SSRF policy to block loopback, got %v", err)
	}

	// Explicit test policy fetches valid XML safely.
	testPolicy := discovery.SSRFPolicy{AllowLoopbackForTest: true}
	body, err := discovery.FetchDiscoveryXML(ctx, testPolicy, anns[0].Location)
	if err != nil {
		t.Fatalf("fetch valid simulator XML: %v", err)
	}
	desc, err := discovery.ParseSSDPDeviceXML(body)
	if err != nil || desc.Manufacturer != "Reolink" || desc.ModelName != "RLC-510A-SIM" {
		t.Fatalf("unexpected SSDP description: desc=%+v err=%v", desc, err)
	}

	// XXE negative fixture MUST be rejected.
	xxeBody, err := discovery.FetchDiscoveryXML(ctx, testPolicy, httpSrv.URL+"/xxe.xml")
	if err != nil {
		t.Fatalf("fetch xxe fixture: %v", err)
	}
	if _, err := discovery.ParseSSDPDeviceXML(xxeBody); !errors.Is(err, discovery.ErrXMLUnsafe) {
		t.Fatalf("expected ErrXMLUnsafe on XXE fixture, got %v", err)
	}

	// Redirect negative fixture MUST be rejected.
	if _, err := discovery.FetchDiscoveryXML(ctx, testPolicy, httpSrv.URL+"/redir.xml"); !errors.Is(err, discovery.ErrRedirectBlocked) {
		t.Fatalf("expected ErrRedirectBlocked on redirect fixture, got %v", err)
	}
}

func TestSimulatorsONVIFLoopback(t *testing.T) {
	probeMatch := simFixture(t, "onvif_probematch.xml")
	udpConn, err := net.ListenPacket("udp4", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen udp: %v", err)
	}
	defer func() { _ = udpConn.Close() }()
	go func() {
		buf := make([]byte, 4096)
		n, addr, err := udpConn.ReadFrom(buf)
		if err != nil || !strings.Contains(string(buf[:n]), "NetworkVideoTransmitter") {
			return
		}
		_, _ = udpConn.WriteTo(probeMatch, addr)
	}()

	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	matches, err := discovery.DiscoverONVIF(ctx, "", 500*time.Millisecond, udpConn.LocalAddr().String())
	if err != nil {
		t.Fatalf("DiscoverONVIF loopback: %v", err)
	}
	if len(matches) != 1 || !strings.Contains(matches[0].Types, "NetworkVideoTransmitter") {
		t.Fatalf("unexpected ONVIF matches: %+v", matches)
	}
}

func TestSimulatorsMDNSAndRTSPOptions(t *testing.T) {
	var fx discovery.MDNSServiceEntry
	if err := json.Unmarshal(simFixture(t, "mdns_entry.json"), &fx); err != nil {
		t.Fatalf("unmarshal mdns_entry.json: %v", err)
	}
	converted := discovery.ConvertBrowseEntry(dnssd.BrowseEntry{
		Name:   fx.Name,
		Type:   fx.Type,
		Domain: fx.Domain,
		Host:   fx.Host,
		Port:   fx.Port,
		IPs:    []net.IP{net.ParseIP("192.0.2.25")},
		Text:   fx.TXT,
	})
	if converted.Name != "sim-cam-01" || converted.Port != 554 || converted.TXT["model"] != "SIM-CAM-01" {
		t.Fatalf("unexpected converted mDNS entry: %+v", converted)
	}

	// Minimal TCP RTSP OPTIONS simulator (base for Faz 3).
	rtspReply := simFixture(t, "rtsp_options_401.txt")
	ln, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen tcp: %v", err)
	}
	defer func() { _ = ln.Close() }()
	go func() {
		conn, err := ln.Accept()
		if err != nil {
			return
		}
		defer func() { _ = conn.Close() }()
		_, _ = bufio.NewReader(conn).ReadString('\n')
		_, _ = conn.Write(rtspReply)
	}()

	c, err := net.DialTimeout("tcp4", ln.Addr().String(), time.Second)
	if err != nil {
		t.Fatalf("dial rtsp sim: %v", err)
	}
	defer func() { _ = c.Close() }()
	_, _ = fmt.Fprintf(c, "OPTIONS rtsp://%s/stream1 RTSP/1.0\r\nCSeq: 1\r\n\r\n", ln.Addr().String())
	statusLine, err := bufio.NewReader(c).ReadString('\n')
	if err != nil || !strings.HasPrefix(statusLine, "RTSP/1.0 401") {
		t.Fatalf("unexpected RTSP response: %q err=%v", statusLine, err)
	}
}
