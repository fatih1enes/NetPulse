package portscan

import (
	"context"
	"errors"
	"fmt"
	"net"
	"net/netip"
	"sort"
	"strings"
	"sync"
	"syscall"
	"time"
)

const (
	// OpenPortNotice enforces spec §2.E UI safety language.
	OpenPortNotice = "Açık port ≠ güvenlik açığı"
	// MaxConcurrency caps simultaneous TCP dials.
	MaxConcurrency = 32
)

// ErrExternalTargetDenied is returned when target falls outside allowed on-link prefixes
// and ExplicitExternalTarget is false.
var ErrExternalTargetDenied = errors.New("external target denied without explicit_external_target approval")

// PortResult classifies one TCP probe honestly.
type PortResult struct {
	Port   int    `json:"port"`
	State  string `json:"state"` // open, closed, closed_or_filtered
	Detail string `json:"detail,omitempty"`
}

// Options configures a bounded, cancellable local TCP port scan.
type Options struct {
	Ports                  []int
	AllowedOnLinkPrefixes  []netip.Prefix
	ExplicitExternalTarget bool
	AllowLoopbackForTest   bool
	Concurrency            int
	InterProbeDelay        time.Duration
	Timeout                time.Duration
	OnProgress             func(stage string, completed, total, found int, liveItem string)
}

// Report holds classified TCP port results and the mandatory safety notice.
type Report struct {
	Target  string       `json:"target"`
	Results []PortResult `json:"results"`
	Notice  string       `json:"notice"`
}

// ClassifyDialError maps OS/Windows WSA errors honestly to closed vs closed_or_filtered.
func ClassifyDialError(err error) string {
	if err == nil {
		return "open"
	}
	var errno syscall.Errno
	if errors.As(err, &errno) {
		switch uint32(errno) {
		case 10061: // WSAECONNREFUSED
			return "closed"
		case 10060, 10065, 10051: // WSAETIMEDOUT, WSAEHOSTUNREACH, WSAENETUNREACH
			return "closed_or_filtered"
		}
	}
	if errors.Is(err, syscall.ECONNREFUSED) {
		return "closed"
	}
	msg := strings.ToLower(err.Error())
	if strings.Contains(msg, "actively refused") || strings.Contains(msg, "connection refused") {
		return "closed"
	}
	return "closed_or_filtered"
}

// Scan probes the requested TCP ports with strict on-link enforcement and rate limits.
func Scan(ctx context.Context, target netip.Addr, opts Options) (Report, error) {
	if !target.IsValid() {
		return Report{}, errors.New("invalid target IP")
	}
	addr := target.Unmap()
	allowed := false
	if addr.IsLoopback() && opts.AllowLoopbackForTest {
		allowed = true
	} else {
		for _, pref := range opts.AllowedOnLinkPrefixes {
			if pref.Contains(addr) {
				allowed = true
				break
			}
		}
	}
	if !allowed && !opts.ExplicitExternalTarget {
		return Report{}, fmt.Errorf("%w: %s", ErrExternalTargetDenied, addr)
	}

	conc := opts.Concurrency
	if conc <= 0 {
		conc = 16
	}
	if conc > MaxConcurrency {
		conc = MaxConcurrency
	}
	timeout := opts.Timeout
	if timeout <= 0 {
		timeout = 350 * time.Millisecond
	}

	results := make([]PortResult, len(opts.Ports))
	totalPorts := len(opts.Ports)
	var progMu sync.Mutex
	completed := 0
	openFound := 0
	recordProgress := func(p int, isOpen bool) {
		progMu.Lock()
		completed++
		if isOpen {
			openFound++
		}
		c, f := completed, openFound
		progMu.Unlock()
		if opts.OnProgress != nil {
			item := ""
			if isOpen {
				item = fmt.Sprintf("Port %d açık", p)
			}
			opts.OnProgress("scanning", c, totalPorts, f, item)
		}
	}
	sem := make(chan struct{}, conc)
	var wg sync.WaitGroup
	for i, port := range opts.Ports {
		if ctx.Err() != nil {
			break
		}
		if i > 0 && opts.InterProbeDelay > 0 {
			timer := time.NewTimer(opts.InterProbeDelay)
			select {
			case <-ctx.Done():
				timer.Stop()
				break
			case <-timer.C:
			}
			if ctx.Err() != nil {
				break
			}
		}
		wg.Add(1)
		sem <- struct{}{}
		go func(idx, p int) {
			defer wg.Done()
			defer func() { <-sem }()
			if p < 1 || p > 65535 {
				results[idx] = PortResult{Port: p, State: "closed_or_filtered", Detail: "invalid_port"}
				recordProgress(p, false)
				return
			}
			dialer := net.Dialer{Timeout: timeout}
			conn, err := dialer.DialContext(ctx, "tcp", net.JoinHostPort(addr.String(), fmt.Sprintf("%d", p)))
			if err == nil {
				_ = conn.Close()
				results[idx] = PortResult{Port: p, State: "open"}
				recordProgress(p, true)
				return
			}
			results[idx] = PortResult{Port: p, State: ClassifyDialError(err)}
			recordProgress(p, false)
		}(i, port)
	}
	wg.Wait()
	if err := ctx.Err(); err != nil {
		return Report{Target: addr.String(), Notice: OpenPortNotice}, err
	}
	sort.Slice(results, func(i, j int) bool { return results[i].Port < results[j].Port })
	return Report{
		Target:  addr.String(),
		Results: results,
		Notice:  OpenPortNotice,
	}, nil
}
