package discovery

import (
	"context"
	"sync"
	"time"

	"github.com/brutella/dnssd"
)

// DefaultMDNSServiceTypes are the v1.0 LAN/camera service types browsed passively.
var DefaultMDNSServiceTypes = []string{
	"_rtsp._tcp.local.",
	"_axis-video._tcp.local.",
	"_http._tcp.local.",
	"_hap._tcp.local.",
}

// MDNSServiceEntry summarizes a discovered mDNS service without fabricating fields.
type MDNSServiceEntry struct {
	Name         string            `json:"name"`
	Type         string            `json:"type"`
	Domain       string            `json:"domain"`
	Host         string            `json:"host"`
	Port         int               `json:"port"`
	IfaceName    string            `json:"iface_name,omitempty"`
	IPv4         []string          `json:"ipv4,omitempty"`
	IPv6         []string          `json:"ipv6,omitempty"`
	TXT          map[string]string `json:"txt,omitempty"`
	ExtractedMAC *string           `json:"extracted_mac"`
}

// BrowseMDNS browses mDNS service types with strict context cancellation.
// Note: brutella/dnssd v1.2.14 LookupType does not expose per-interface socket
// binding; discovered entries are filtered to ifaceName when provided (S-05 note).
func BrowseMDNS(ctx context.Context, ifaceName string, serviceTypes []string, timeout time.Duration) ([]MDNSServiceEntry, error) {
	if len(serviceTypes) == 0 {
		serviceTypes = DefaultMDNSServiceTypes
	}
	if timeout <= 0 {
		timeout = 3 * time.Second
	}
	browseCtx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()

	var (
		mu      sync.Mutex
		entries = make(map[string]MDNSServiceEntry)
		wg      sync.WaitGroup
		lastErr error
	)

	for _, svcType := range serviceTypes {
		wg.Add(1)
		go func(st string) {
			defer wg.Done()
			addFn := func(e dnssd.BrowseEntry) {
				if ifaceName != "" && e.IfaceName != "" && e.IfaceName != ifaceName {
					return
				}
				entry := ConvertBrowseEntry(e)
				key := entry.Type + "|" + entry.Name + "|" + entry.Host
				mu.Lock()
				entries[key] = entry
				mu.Unlock()
			}
			rmvFn := func(dnssd.BrowseEntry) {}
			err := dnssd.LookupType(browseCtx, st, addFn, rmvFn)
			if err != nil && browseCtx.Err() == nil {
				mu.Lock()
				lastErr = err
				mu.Unlock()
			}
		}(svcType)
	}
	wg.Wait()

	out := make([]MDNSServiceEntry, 0, len(entries))
	for _, e := range entries {
		out = append(out, e)
	}
	if len(out) == 0 && lastErr != nil {
		return out, lastErr
	}
	return out, nil
}

// ConvertBrowseEntry maps a brutella/dnssd BrowseEntry into MDNSServiceEntry.
func ConvertBrowseEntry(e dnssd.BrowseEntry) MDNSServiceEntry {
	var v4, v6 []string
	for _, ip := range e.IPs {
		if ip4 := ip.To4(); ip4 != nil {
			v4 = append(v4, ip4.String())
		} else if ip != nil {
			v6 = append(v6, ip.String())
		}
	}
	var txt map[string]string
	if len(e.Text) > 0 {
		txt = make(map[string]string, len(e.Text))
		for k, v := range e.Text {
			txt[k] = v
		}
	}
	return MDNSServiceEntry{
		Name:      e.Name,
		Type:      e.Type,
		Domain:    e.Domain,
		Host:      e.Host,
		Port:      e.Port,
		IfaceName: e.IfaceName,
		IPv4:      v4,
		IPv6:      v6,
		TXT:       txt,
	}
}
