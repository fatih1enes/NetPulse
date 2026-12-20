package dns_test

import (
	"context"
	"net"
	"testing"
	"time"

	mdns "github.com/miekg/dns"

	"netpulse/engine/internal/tools/dns"
)

func startMockDNSServer(t *testing.T, handler mdns.HandlerFunc) string {
	t.Helper()
	pc, err := net.ListenPacket("udp4", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("ListenPacket: %v", err)
	}
	srv := &mdns.Server{PacketConn: pc, Handler: handler}
	go func() { _ = srv.ActivateAndServe() }()
	t.Cleanup(func() { _ = srv.Shutdown() })
	return pc.LocalAddr().String()
}

func TestDNSBenchmarkConsistencyAndMismatch(t *testing.T) {
	srv1 := startMockDNSServer(t, func(w mdns.ResponseWriter, r *mdns.Msg) {
		m := new(mdns.Msg)
		m.SetReply(r)
		rr, _ := mdns.NewRR(r.Question[0].Name + " 60 IN A 192.0.2.10")
		m.Answer = append(m.Answer, rr)
		_ = w.WriteMsg(m)
	})
	srv2 := startMockDNSServer(t, func(w mdns.ResponseWriter, r *mdns.Msg) {
		m := new(mdns.Msg)
		m.SetReply(r)
		rr, _ := mdns.NewRR(r.Question[0].Name + " 60 IN A 192.0.2.10")
		m.Answer = append(m.Answer, rr)
		_ = w.WriteMsg(m)
	})
	srvDiff := startMockDNSServer(t, func(w mdns.ResponseWriter, r *mdns.Msg) {
		m := new(mdns.Msg)
		m.SetReply(r)
		rr, _ := mdns.NewRR(r.Question[0].Name + " 60 IN A 198.51.100.99")
		m.Answer = append(m.Answer, rr)
		_ = w.WriteMsg(m)
	})

	okRep := dns.BenchmarkResolvers(context.Background(), "example.test", []string{srv1, srv2}, time.Second)
	if !okRep.Consistent || len(okRep.Results) != 2 {
		t.Fatalf("expected consistent benchmark, got %+v", okRep)
	}
	diffRep := dns.BenchmarkResolvers(context.Background(), "example.test", []string{srv1, srvDiff}, time.Second)
	if diffRep.Consistent {
		t.Fatalf("expected inconsistent benchmark when answers diverge, got %+v", diffRep)
	}
}

func TestDNSSECValidatingNonValidatingAndTimeout(t *testing.T) {
	validatingAddr := startMockDNSServer(t, func(w mdns.ResponseWriter, r *mdns.Msg) {
		m := new(mdns.Msg)
		m.SetReply(r)
		opt := r.IsEdns0()
		hasDO := opt != nil && opt.Do()
		if r.Question[0].Name == "bogus.example.test." && hasDO {
			m.Rcode = mdns.RcodeServerFailure
		} else {
			m.AuthenticatedData = hasDO
			rr, _ := mdns.NewRR(r.Question[0].Name + " 60 IN A 192.0.2.20")
			m.Answer = append(m.Answer, rr)
		}
		_ = w.WriteMsg(m)
	})
	nonValidatingAddr := startMockDNSServer(t, func(w mdns.ResponseWriter, r *mdns.Msg) {
		m := new(mdns.Msg)
		m.SetReply(r)
		rr, _ := mdns.NewRR(r.Question[0].Name + " 60 IN A 192.0.2.21")
		m.Answer = append(m.Answer, rr)
		_ = w.WriteMsg(m)
	})
	silentAddr := startMockDNSServer(t, func(_ mdns.ResponseWriter, _ *mdns.Msg) {
		// Intentionally drop to test timeout handling.
	})

	r1 := dns.CheckDNSSEC(context.Background(), validatingAddr, "good.example.test", "bogus.example.test", time.Second)
	if r1.Status != "validating" || !r1.ValidADBit || r1.BogusRcode != "SERVFAIL" {
		t.Fatalf("expected validating DNSSEC result, got %+v", r1)
	}
	r2 := dns.CheckDNSSEC(context.Background(), nonValidatingAddr, "good.example.test", "bogus.example.test", time.Second)
	if r2.Status != "non_validating" {
		t.Fatalf("expected non_validating DNSSEC result, got %+v", r2)
	}
	r3 := dns.CheckDNSSEC(context.Background(), silentAddr, "good.example.test", "bogus.example.test", 150*time.Millisecond)
	if r3.Status != "error" || r3.Error == "" {
		t.Fatalf("expected timeout error result, got %+v", r3)
	}
}

func TestDNSSECRegressionADTrueBogusNoErrorAndWireFlags(t *testing.T) {
	var (
		gotValidFQDN string
		gotBogusFQDN string
		gotBogusDO   bool
		gotBogusCD   bool
		gotValidDO   bool
		gotValidCD   bool
	)
	addr := startMockDNSServer(t, func(w mdns.ResponseWriter, r *mdns.Msg) {
		m := new(mdns.Msg)
		m.SetReply(r)
		opt := r.IsEdns0()
		hasDO := opt != nil && opt.Do()
		if r.Question[0].Name == "dnssec-failed.org." {
			gotBogusFQDN = r.Question[0].Name
			gotBogusDO = hasDO
			gotBogusCD = r.CheckingDisabled
			// Simulate transparent UDP/53 redirector returning NOERROR for bogus domain.
			m.Rcode = mdns.RcodeSuccess
			rr, _ := mdns.NewRR(r.Question[0].Name + " 60 IN A 96.99.227.255")
			m.Answer = append(m.Answer, rr)
		} else {
			gotValidFQDN = r.Question[0].Name
			gotValidDO = hasDO
			gotValidCD = r.CheckingDisabled
			m.AuthenticatedData = true
			rr, _ := mdns.NewRR(r.Question[0].Name + " 60 IN A 93.184.216.34")
			m.Answer = append(m.Answer, rr)
		}
		_ = w.WriteMsg(m)
	})

	rep := dns.CheckDNSSEC(context.Background(), addr, "example.com", "dnssec-failed.org", time.Second)
	if gotValidFQDN != "example.com." || gotBogusFQDN != "dnssec-failed.org." {
		t.Fatalf("expected normalized FQDNs, got valid=%q bogus=%q", gotValidFQDN, gotBogusFQDN)
	}
	if !gotValidDO || !gotBogusDO {
		t.Fatalf("expected DO=1 on both queries, got validDO=%v bogusDO=%v", gotValidDO, gotBogusDO)
	}
	if gotValidCD || gotBogusCD {
		t.Fatalf("expected CD=0 on both queries, got validCD=%v bogusCD=%v", gotValidCD, gotBogusCD)
	}
	if !rep.ValidADBit || rep.BogusRcode != "NOERROR" || rep.Status != "non_validating" {
		t.Fatalf("expected AD=true + bogus NOERROR -> non_validating, got %+v", rep)
	}
}
