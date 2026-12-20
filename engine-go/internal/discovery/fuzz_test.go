package discovery_test

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"strings"
	"testing"

	"netpulse/engine/internal/discovery"
)

func TestSSRFPolicyAndXMLSecurity(t *testing.T) {
	prodPolicy := discovery.SSRFPolicy{
		AllowedOnLinkPrefixes: []netip.Prefix{netip.MustParsePrefix("192.0.2.0/24")},
		AllowLoopbackForTest:  false,
	}

	cases := []struct {
		name    string
		url     string
		wantErr bool
	}{
		{"allow on-link device", "http://192.0.2.25:49152/description.xml", false},
		{"block loopback", "http://127.0.0.1:8080/description.xml", true},
		{"block metadata 169.254.169.254", "http://169.254.169.254/latest/meta-data/", true},
		{"block external IP", "http://8.8.8.8/evil.xml", true},
		{"block hostname DNS rebind", "http://example.com/device.xml", true},
		{"block file scheme", "file:///etc/passwd", true},
		{"block userinfo", "http://user:pass@192.0.2.25/device.xml", true},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			_, err := prodPolicy.ValidateDiscoveryURL(tc.url)
			if tc.wantErr && !errors.Is(err, discovery.ErrSSRFBlocked) {
				t.Fatalf("expected ErrSSRFBlocked for %s, got %v", tc.url, err)
			}
			if !tc.wantErr && err != nil {
				t.Fatalf("unexpected error for %s: %v", tc.url, err)
			}
		})
	}

	// Verify HTTP redirect is strictly rejected even with AllowLoopbackForTest=true.
	redir := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, "http://169.254.169.254/latest/meta-data/", http.StatusFound)
	}))
	defer redir.Close()

	testPolicy := discovery.SSRFPolicy{AllowLoopbackForTest: true}
	if _, err := discovery.FetchDiscoveryXML(context.Background(), testPolicy, redir.URL); !errors.Is(err, discovery.ErrRedirectBlocked) {
		t.Fatalf("expected ErrRedirectBlocked, got %v", err)
	}

	// Verify XXE/DOCTYPE is rejected.
	xxe := []byte(`<?xml version="1.0"?><!DOCTYPE root [<!ENTITY xxe SYSTEM "file:///etc/passwd">]><root><device><friendlyName>&xxe;</friendlyName></device></root>`)
	if _, err := discovery.ParseSSDPDeviceXML(xxe); !errors.Is(err, discovery.ErrXMLUnsafe) {
		t.Fatalf("expected ErrXMLUnsafe for XXE payload, got %v", err)
	}

	// Verify excessive XML nesting depth is rejected.
	deep := []byte(strings.Repeat("<a>", 25) + strings.Repeat("</a>", 25))
	if err := discovery.CheckXMLSafety(deep, discovery.MaxDiscoveryBodyBytes, discovery.MaxXMLNestingDepth); !errors.Is(err, discovery.ErrXMLUnsafe) {
		t.Fatalf("expected ErrXMLUnsafe for deep XML, got %v", err)
	}
}

func TestSSDPUDNMACExtraction(t *testing.T) {
	mac, ok, reason := discovery.ExtractSSDPUDNMAC("uuid:550e8400-e29b-11d4-a716-001234567890::upnp:rootdevice")
	if !ok || mac != "00:12:34:56:78:90" || reason != "uuid_v1_unicast_global_node" {
		t.Fatalf("unexpected valid UDN result: mac=%q ok=%v reason=%q", mac, ok, reason)
	}
	for _, tc := range []struct {
		udn  string
		want string
	}{
		{"uuid:9b1deb4d-3b7d-4bad-9bdd-001234567890", "random_uuid_v4_node"},
		{"uuid:550e8400-e29b-11d4-a716-011234567890", "multicast_bit_set"},
		{"uuid:550e8400-e29b-11d4-a716-021234567890", "locally_administered_bit_set"},
	} {
		if m, ok, r := discovery.ExtractSSDPUDNMAC(tc.udn); ok || m != "" || r != tc.want {
			t.Fatalf("udn=%s got (%q,%v,%q) want (\"\",false,%q)", tc.udn, m, ok, r, tc.want)
		}
	}
}

func FuzzParseSSDPResponse(f *testing.F) {
	f.Add([]byte("HTTP/1.1 200 OK\r\nLOCATION: http://192.0.2.25:49152/desc.xml\r\nUSN: uuid:550e8400-e29b-11d4-a716-001234567890::upnp:rootdevice\r\nST: upnp:rootdevice\r\n\r\n"))
	f.Add([]byte("NOT-SSDP"))
	f.Fuzz(func(t *testing.T, data []byte) {
		_, _ = discovery.ParseSSDPResponse(data, "192.0.2.25")
	})
}

func FuzzParseSSDPDeviceXML(f *testing.F) {
	f.Add([]byte(`<root><device><friendlyName>Cam</friendlyName><manufacturer>Test</manufacturer></device></root>`))
	f.Add([]byte(`<!DOCTYPE foo><root/>`))
	f.Fuzz(func(t *testing.T, data []byte) {
		_, _ = discovery.ParseSSDPDeviceXML(data)
	})
}

func FuzzParseONVIFProbeMatchXML(f *testing.F) {
	f.Add([]byte(`<e:Envelope xmlns:e="http://www.w3.org/2003/05/soap-envelope"><e:Body><d:ProbeMatches><d:ProbeMatch><d:XAddrs>http://192.0.2.30/onvif/device_service</d:XAddrs></d:ProbeMatch></d:ProbeMatches></e:Body></e:Envelope>`))
	f.Add([]byte(`<!ENTITY x SYSTEM "http://evil"><x/>`))
	f.Fuzz(func(t *testing.T, data []byte) {
		_, _ = discovery.ParseONVIFProbeMatchXML(data, "192.0.2.30")
	})
}

func FuzzExtractSSDPUDNMAC(f *testing.F) {
	f.Add("uuid:550e8400-e29b-11d4-a716-001234567890::upnp:rootdevice")
	f.Add("uuid:9b1deb4d-3b7d-4bad-9bdd-001234567890")
	f.Add("garbage")
	f.Fuzz(func(t *testing.T, udn string) {
		mac, ok, _ := discovery.ExtractSSDPUDNMAC(udn)
		if ok && mac == "" {
			t.Fatal("accepted UDN returned empty MAC")
		}
	})
}
