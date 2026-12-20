package discovery

import (
	"bytes"
	"context"
	"encoding/xml"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/netip"
	"net/url"
	"regexp"
	"strings"
	"time"
)

const (
	// MaxDiscoveryBodyBytes strictly caps SSDP/ONVIF XML/HTTP responses.
	MaxDiscoveryBodyBytes = 64 * 1024
	// MaxXMLNestingDepth prevents deeply nested XML DoS payloads.
	MaxXMLNestingDepth = 16
	// DefaultHTTPFetchTimeout bounds metadata HTTP requests.
	DefaultHTTPFetchTimeout = 2 * time.Second
)

var (
	// ErrSSRFBlocked indicates a LOCATION or XAddrs URL violated on-link SSRF policy.
	ErrSSRFBlocked = errors.New("URL blocked by on-link SSRF policy")
	// ErrXMLUnsafe indicates DTD/ENTITY, excessive depth, or oversized XML input.
	ErrXMLUnsafe = errors.New("unsafe XML payload rejected")
	// ErrRedirectBlocked indicates HTTP redirects are strictly disabled.
	ErrRedirectBlocked = errors.New("HTTP redirects are forbidden for discovery fetches")

	metadataPrefix = netip.MustParsePrefix("169.254.0.0/16")
	ssdpUUIDRe     = regexp.MustCompile(`(?i)^uuid:([0-9a-f]{8}-[0-9a-f]{4}-([0-9a-f])[0-9a-f]{3}-[0-9a-f]{4}-([0-9a-f]{12}))$`)
	dtdEntityRe    = regexp.MustCompile(`(?i)<!\s*(DOCTYPE|ENTITY)\b`)
)

// SSRFPolicy restricts discovery HTTP fetches strictly to allowed on-link prefixes.
// AllowLoopbackForTest MUST remain false in production code.
type SSRFPolicy struct {
	AllowedOnLinkPrefixes []netip.Prefix
	AllowLoopbackForTest  bool
	MaxBodyBytes          int64
	Timeout               time.Duration
}

// ValidateDiscoveryURL validates a SSDP LOCATION or ONVIF XAddrs URL against SSRFPolicy.
func (p SSRFPolicy) ValidateDiscoveryURL(rawURL string) (*url.URL, error) {
	trimmed := strings.TrimSpace(rawURL)
	if trimmed == "" || len(trimmed) > 2048 {
		return nil, fmt.Errorf("%w: empty or oversized URL", ErrSSRFBlocked)
	}
	u, err := url.Parse(trimmed)
	if err != nil {
		return nil, fmt.Errorf("%w: %v", ErrSSRFBlocked, err)
	}
	scheme := strings.ToLower(u.Scheme)
	if scheme != "http" && scheme != "https" {
		return nil, fmt.Errorf("%w: scheme %q forbidden", ErrSSRFBlocked, u.Scheme)
	}
	if u.User != nil {
		return nil, fmt.Errorf("%w: userinfo forbidden", ErrSSRFBlocked)
	}
	host := u.Hostname()
	if host == "" {
		return nil, fmt.Errorf("%w: missing host", ErrSSRFBlocked)
	}
	addr, err := netip.ParseAddr(host)
	if err != nil {
		return nil, fmt.Errorf("%w: non-literal IP host %q forbidden", ErrSSRFBlocked, host)
	}
	addr = addr.Unmap()

	if addr.IsLoopback() {
		if p.AllowLoopbackForTest {
			return u, nil
		}
		return nil, fmt.Errorf("%w: loopback %s forbidden", ErrSSRFBlocked, addr)
	}
	if addr.IsUnspecified() || addr.IsMulticast() {
		return nil, fmt.Errorf("%w: special address %s forbidden", ErrSSRFBlocked, addr)
	}
	if metadataPrefix.Contains(addr) {
		return nil, fmt.Errorf("%w: link-local metadata range %s forbidden", ErrSSRFBlocked, addr)
	}

	allowed := false
	for _, pref := range p.AllowedOnLinkPrefixes {
		if pref.Contains(addr) {
			allowed = true
			break
		}
	}
	if !allowed {
		return nil, fmt.Errorf("%w: %s is outside allowed on-link prefixes", ErrSSRFBlocked, addr)
	}
	return u, nil
}

// NewSafeDiscoveryHTTPClient creates an HTTP client with SSRF literal-IP DialContext
// validation, redirects disabled, Proxy: nil, DisableKeepAlives: true, and bounded header size.
func NewSafeDiscoveryHTTPClient(policy SSRFPolicy, timeout time.Duration) *http.Client {
	if timeout <= 0 {
		timeout = DefaultHTTPFetchTimeout
	}
	dialer := &net.Dialer{Timeout: timeout}
	return &http.Client{
		Timeout: timeout,
		Transport: &http.Transport{
			Proxy:                  nil,
			DisableKeepAlives:      true,
			MaxResponseHeaderBytes: 32 << 10,
			DialContext: func(ctx context.Context, network, addr string) (net.Conn, error) {
				host, port, err := net.SplitHostPort(addr)
				if err != nil {
					return nil, fmt.Errorf("%w: invalid dial target %q", ErrSSRFBlocked, addr)
				}
				if _, err := policy.ValidateDiscoveryURL("http://" + net.JoinHostPort(host, port) + "/"); err != nil {
					return nil, err
				}
				return dialer.DialContext(ctx, network, net.JoinHostPort(host, port))
			},
		},
		CheckRedirect: func(_ *http.Request, _ []*http.Request) error {
			return ErrRedirectBlocked
		},
	}
}

// FetchDiscoveryXML fetches a validated URL with redirects disabled, strict timeout, and size cap.
func FetchDiscoveryXML(ctx context.Context, policy SSRFPolicy, rawURL string) ([]byte, error) {
	u, err := policy.ValidateDiscoveryURL(rawURL)
	if err != nil {
		return nil, err
	}
	timeout := policy.Timeout
	if timeout <= 0 {
		timeout = DefaultHTTPFetchTimeout
	}
	maxBytes := policy.MaxBodyBytes
	if maxBytes <= 0 || maxBytes > MaxDiscoveryBodyBytes {
		maxBytes = MaxDiscoveryBodyBytes
	}

	reqCtx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()

	client := NewSafeDiscoveryHTTPClient(policy, timeout)
	req, err := http.NewRequestWithContext(reqCtx, http.MethodGet, u.String(), nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("Accept", "application/xml,text/xml")

	resp, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	defer func() { _ = resp.Body.Close() }()

	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return nil, fmt.Errorf("unexpected HTTP status %d", resp.StatusCode)
	}
	limited := io.LimitReader(resp.Body, maxBytes+1)
	body, err := io.ReadAll(limited)
	if err != nil {
		return nil, err
	}
	if int64(len(body)) > maxBytes {
		return nil, fmt.Errorf("%w: body exceeded %d bytes", ErrXMLUnsafe, maxBytes)
	}
	return body, nil
}

// CheckXMLSafety rejects DTD/ENTITY declarations, oversized payloads, and excessive nesting depth.
func CheckXMLSafety(data []byte, maxBytes, maxDepth int) error {
	if maxBytes <= 0 || maxBytes > MaxDiscoveryBodyBytes {
		maxBytes = MaxDiscoveryBodyBytes
	}
	if maxDepth <= 0 || maxDepth > MaxXMLNestingDepth {
		maxDepth = MaxXMLNestingDepth
	}
	if len(data) == 0 {
		return fmt.Errorf("%w: empty XML", ErrXMLUnsafe)
	}
	if len(data) > maxBytes {
		return fmt.Errorf("%w: XML size %d exceeds %d", ErrXMLUnsafe, len(data), maxBytes)
	}
	if dtdEntityRe.Match(data) {
		return fmt.Errorf("%w: DTD/ENTITY declarations are forbidden", ErrXMLUnsafe)
	}

	dec := xml.NewDecoder(bytes.NewReader(data))
	dec.Strict = true
	dec.Entity = map[string]string{} // Disable custom entity expansion.
	depth := 0
	for {
		tok, err := dec.Token()
		if errors.Is(err, io.EOF) {
			break
		}
		if err != nil {
			return fmt.Errorf("%w: %v", ErrXMLUnsafe, err)
		}
		switch tok.(type) {
		case xml.Directive:
			return fmt.Errorf("%w: XML directive forbidden", ErrXMLUnsafe)
		case xml.StartElement:
			depth++
			if depth > maxDepth {
				return fmt.Errorf("%w: XML depth exceeds %d", ErrXMLUnsafe, maxDepth)
			}
		case xml.EndElement:
			if depth > 0 {
				depth--
			}
		}
	}
	return nil
}

// ExtractSSDPUDNMAC extracts a global unicast IEEE MAC from a UUID v1 UDN/USN node.
// Rejects random UUID v4 nodes, multicast-bit nodes (0x01), and locally-administered nodes (0x02).
func ExtractSSDPUDNMAC(udnOrUSN string) (mac string, accepted bool, reason string) {
	candidate := strings.TrimSpace(udnOrUSN)
	if idx := strings.Index(candidate, "::"); idx > 0 {
		candidate = strings.TrimSpace(candidate[:idx])
	}
	m := ssdpUUIDRe.FindStringSubmatch(candidate)
	if m == nil {
		return "", false, "invalid_uuid_udn"
	}
	versionNibble := strings.ToLower(m[2])
	nodeHex := strings.ToUpper(m[3])
	if versionNibble == "4" {
		return "", false, "random_uuid_v4_node"
	}
	if len(nodeHex) != 12 {
		return "", false, "invalid_node_length"
	}
	var firstOctet uint8
	_, err := fmt.Sscanf(nodeHex[:2], "%02X", &firstOctet)
	if err != nil {
		return "", false, "invalid_node_hex"
	}
	if (firstOctet & 0x01) != 0 {
		return "", false, "multicast_bit_set"
	}
	if (firstOctet & 0x02) != 0 {
		return "", false, "locally_administered_bit_set"
	}
	mac = fmt.Sprintf("%s:%s:%s:%s:%s:%s", nodeHex[0:2], nodeHex[2:4], nodeHex[4:6], nodeHex[6:8], nodeHex[8:10], nodeHex[10:12])
	return mac, true, "uuid_v1_unicast_global_node"
}
