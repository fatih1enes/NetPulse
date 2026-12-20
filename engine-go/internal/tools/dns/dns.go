package dns

import (
	"context"
	"fmt"
	"sort"
	"strings"
	"time"

	mdns "github.com/miekg/dns"
)

// ResolverResult captures lookup latency and resolved A/AAAA answers for one resolver.
type ResolverResult struct {
	Resolver  string   `json:"resolver"`
	RTTMs     float64  `json:"rtt_ms"`
	Answers   []string `json:"answers"`
	Rcode     string   `json:"rcode"`
	Error     *string  `json:"error"`
}

// BenchmarkReport summarizes speed and cross-resolver answer consistency.
type BenchmarkReport struct {
	Domain     string           `json:"domain"`
	Consistent bool             `json:"consistent"`
	Results    []ResolverResult `json:"results"`
}

// DNSSECReport reports standalone DNSSEC validation via DO=1 + bogus SERVFAIL negative test.
type DNSSECReport struct {
	Resolver           string `json:"resolver"`
	ValidDomain        string `json:"valid_domain"`
	BogusDomain        string `json:"bogus_domain"`
	ValidADBit         bool   `json:"valid_ad_bit"`
	ValidRcode         string `json:"valid_rcode"`
	BogusRcode         string `json:"bogus_rcode"`
	Status             string `json:"status"` // validating, non_validating, inconclusive, error
	Error              string `json:"error,omitempty"`
}

func fqdn(name string) string {
	return mdns.Fqdn(strings.TrimSpace(name))
}

func normalizeResolverAddr(r string) string {
	t := strings.TrimSpace(r)
	if strings.Contains(t, ":") {
		// Handle bare IPv6 literals vs host:port.
		if strings.HasPrefix(t, "[") || strings.Count(t, ":") == 1 {
			return t
		}
		return "[" + t + "]:53"
	}
	return t + ":53"
}

// BenchmarkResolvers queries A records across multiple resolvers and compares sorted answer sets.
func BenchmarkResolvers(ctx context.Context, domain string, resolvers []string, timeout time.Duration) BenchmarkReport {
	return BenchmarkResolversWithType(ctx, domain, "A", resolvers, timeout)
}

func parseRecordType(rt string) (uint16, string) {
	switch strings.ToUpper(strings.TrimSpace(rt)) {
	case "AAAA":
		return mdns.TypeAAAA, "AAAA"
	case "CNAME":
		return mdns.TypeCNAME, "CNAME"
	case "MX":
		return mdns.TypeMX, "MX"
	case "TXT":
		return mdns.TypeTXT, "TXT"
	case "NS":
		return mdns.TypeNS, "NS"
	default:
		return mdns.TypeA, "A"
	}
}

// ProgressFunc receives live step updates during DNS benchmarking or DNSSEC checks.
type ProgressFunc func(stage string, completed, total, found int, liveItem string)

// BenchmarkResolversWithType queries the requested DNS record type (A, AAAA, CNAME, MX, TXT, NS)
// across multiple resolvers and checks answer consistency.
func BenchmarkResolversWithType(ctx context.Context, domain, recordType string, resolvers []string, timeout time.Duration) BenchmarkReport {
	return BenchmarkResolversWithProgress(ctx, domain, recordType, resolvers, timeout, nil)
}

// BenchmarkResolversWithProgress is BenchmarkResolversWithType with an optional live progress callback.
func BenchmarkResolversWithProgress(ctx context.Context, domain, recordType string, resolvers []string, timeout time.Duration, onProgress ProgressFunc) BenchmarkReport {
	if timeout <= 0 {
		timeout = 2 * time.Second
	}
	qtype, _ := parseRecordType(recordType)
	client := &mdns.Client{Net: "udp", Timeout: timeout}
	rep := BenchmarkReport{
		Domain:     domain,
		Consistent: true,
		Results:    make([]ResolverResult, 0, len(resolvers)),
	}

	var baseline string
	baselineSet := false
	found := 0
	for idx, resolver := range resolvers {
		if ctx.Err() != nil {
			errStr := ctx.Err().Error()
			rep.Results = append(rep.Results, ResolverResult{Resolver: resolver, Answers: []string{}, Error: &errStr})
			rep.Consistent = false
			continue
		}
		msg := new(mdns.Msg)
		msg.SetQuestion(fqdn(domain), qtype)
		msg.RecursionDesired = true

		addr := normalizeResolverAddr(resolver)
		in, rtt, err := client.ExchangeContext(ctx, msg, addr)
		if err != nil {
			e := err.Error()
			rep.Results = append(rep.Results, ResolverResult{Resolver: resolver, Answers: []string{}, Error: &e})
			rep.Consistent = false
			if onProgress != nil {
				onProgress("resolving", idx+1, len(resolvers), found, fmt.Sprintf("%s: hata", resolver))
			}
			continue
		}
		answers := make([]string, 0)
		for _, rr := range in.Answer {
			switch rec := rr.(type) {
			case *mdns.A:
				answers = append(answers, rec.A.String())
			case *mdns.AAAA:
				answers = append(answers, rec.AAAA.String())
			case *mdns.CNAME:
				answers = append(answers, rec.Target)
			case *mdns.MX:
				answers = append(answers, rec.Mx)
			case *mdns.NS:
				answers = append(answers, rec.Ns)
			case *mdns.TXT:
				answers = append(answers, strings.Join(rec.Txt, ""))
			}
		}
		sort.Strings(answers)
		sig := strings.Join(answers, ",")
		if !baselineSet {
			baseline = sig
			baselineSet = true
		} else if sig != baseline {
			rep.Consistent = false
		}
		rttMs := float64(rtt.Microseconds()) / 1000.0
		found++
		rep.Results = append(rep.Results, ResolverResult{
			Resolver: resolver,
			RTTMs:    rttMs,
			Answers:  answers,
			Rcode:    mdns.RcodeToString[in.Rcode],
		})
		if onProgress != nil {
			onProgress("resolving", idx+1, len(resolvers), found, fmt.Sprintf("%s yanıtladı (%.1f ms)", resolver, rttMs))
		}
	}
	if !baselineSet {
		rep.Consistent = false
	}
	return rep
}

// CheckDNSSEC performs a dedicated DO=1 DNSSEC test against a resolver:
// expects AD=1 on a signed validDomain AND SERVFAIL on a deliberately bogusDomain.
func CheckDNSSEC(ctx context.Context, resolver, validDomain, bogusDomain string, timeout time.Duration) DNSSECReport {
	return CheckDNSSECWithProgress(ctx, resolver, validDomain, bogusDomain, timeout, 0, 2, 0, nil)
}

// CheckDNSSECWithProgress runs CheckDNSSEC with optional live progress reporting.
func CheckDNSSECWithProgress(ctx context.Context, resolver, validDomain, bogusDomain string, timeout time.Duration, baseCompleted, total, baseFound int, onProgress ProgressFunc) DNSSECReport {
	if timeout <= 0 {
		timeout = 2 * time.Second
	}
	client := &mdns.Client{Net: "udp", Timeout: timeout}
	addr := normalizeResolverAddr(resolver)
	rep := DNSSECReport{
		Resolver:    resolver,
		ValidDomain: validDomain,
		BogusDomain: bogusDomain,
		Status:      "inconclusive",
	}

	if onProgress != nil {
		onProgress("dnssec", baseCompleted, total, baseFound, fmt.Sprintf("%s doğrulanıyor (DO=1)", validDomain))
	}
	validMsg := new(mdns.Msg)
	validMsg.SetQuestion(fqdn(validDomain), mdns.TypeA)
	validMsg.RecursionDesired = true
	validMsg.CheckingDisabled = false // CD=0: ask resolver to validate
	validMsg.SetEdns0(4096, true) // DO=1
	validResp, _, err := client.ExchangeContext(ctx, validMsg, addr)
	if err != nil {
		rep.Status = "error"
		rep.Error = err.Error()
		return rep
	}
	rep.ValidADBit = validResp.AuthenticatedData
	rep.ValidRcode = mdns.RcodeToString[validResp.Rcode]

	if onProgress != nil {
		onProgress("dnssec", baseCompleted+1, total, baseFound+1, fmt.Sprintf("%s kontrol ediliyor", bogusDomain))
	}
	bogusMsg := new(mdns.Msg)
	bogusMsg.SetQuestion(fqdn(bogusDomain), mdns.TypeA)
	bogusMsg.RecursionDesired = true
	bogusMsg.CheckingDisabled = false // CD=0: negative check must not disable validation
	bogusMsg.SetEdns0(4096, true) // DO=1
	bogusResp, _, err := client.ExchangeContext(ctx, bogusMsg, addr)
	if err != nil {
		rep.Status = "error"
		rep.Error = err.Error()
		return rep
	}
	rep.BogusRcode = mdns.RcodeToString[bogusResp.Rcode]
	if onProgress != nil {
		onProgress("dnssec", baseCompleted+2, total, baseFound+2, fmt.Sprintf("%s → %s", bogusDomain, rep.BogusRcode))
	}

	switch {
	case validResp.AuthenticatedData && bogusResp.Rcode == mdns.RcodeServerFailure:
		rep.Status = "validating"
	case bogusResp.Rcode == mdns.RcodeSuccess:
		rep.Status = "non_validating"
	default:
		rep.Status = "inconclusive"
	}
	return rep
}
