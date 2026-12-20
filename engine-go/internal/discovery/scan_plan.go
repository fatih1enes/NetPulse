package discovery

import (
	"errors"
	"fmt"
	"net/netip"
	"strings"
	"time"
)

const (
	ScanModePassiveOnly = "passive_only"
	ScanModeOwn24       = "own_24"
	ScanModeSample      = "sample"
	ScanModeFull        = "full"
	ScanModeCustomCIDR  = "custom_cidr"

	RateProfileGentle   = "gentle"
	RateProfileBalanced = "balanced"
	RateProfileFastLAN  = "fast_lan"

	StageIdle             = "idle"
	StagePassive          = "stage_1_passive"
	StageOwn24            = "stage_2_own_24"
	StageRemainingBlocks  = "stage_3_remaining_blocks"
	StageCompleted        = "completed"
	StageCancelled        = "cancelled"
	StageFailed           = "failed"

	// MinCustomCIDRPrefixBits forbids sweeping IPv4 blocks larger than /16 (65,534 hosts).
	MinCustomCIDRPrefixBits = 16
	// HighRiskPrefixBits triggers the extra high_risk_confirmed gate for /20+ (4,094+ hosts).
	HighRiskPrefixBits = 20
)

var (
	// ErrHighRiskConfirmationRequired enforces the secondary confirmation on /20+,
	// full+fast_lan, or external custom_cidr scans.
	ErrHighRiskConfirmationRequired = errors.New("high_risk_confirmation_required")
	// ErrExternalTargetApprovalRequired rejects off-link / non-RFC1918 custom_cidr without consent.
	ErrExternalTargetApprovalRequired = errors.New("external_target_approval_required")
	// ErrInvalidTargetCIDR rejects malformed, IPv6, loopback, multicast, unspecified, or < /16 CIDRs.
	ErrInvalidTargetCIDR = errors.New("invalid_target_cidr")
)

// RateConfig holds bounded concurrency, delay, and timeout settings for a rate profile.
// Even fast_lan stays strictly bounded (never unthrottled flooding).
type RateConfig struct {
	Profile         string
	Concurrency     int
	InterProbeDelay time.Duration
	ICMPTimeout     time.Duration
	TCPTimeout      time.Duration
	SendARPWorkers  int
}

// ResolveRateConfig maps a rate_profile name to bounded probe settings.
func ResolveRateConfig(profile string, largeOrCustom bool) RateConfig {
	p := strings.ToLower(strings.TrimSpace(profile))
	if p == "" {
		if largeOrCustom {
			p = RateProfileGentle
		} else {
			p = RateProfileBalanced
		}
	}
	switch p {
	case RateProfileGentle:
		return RateConfig{
			Profile:         RateProfileGentle,
			Concurrency:     8,
			InterProbeDelay: 12 * time.Millisecond,
			ICMPTimeout:     250 * time.Millisecond,
			TCPTimeout:      180 * time.Millisecond,
			SendARPWorkers:  16,
		}
	case RateProfileFastLAN:
		return RateConfig{
			Profile:         RateProfileFastLAN,
			Concurrency:     32,
			InterProbeDelay: 0,
			ICMPTimeout:     200 * time.Millisecond,
			TCPTimeout:      160 * time.Millisecond,
			SendARPWorkers:  32,
		}
	default:
		return RateConfig{
			Profile:         RateProfileBalanced,
			Concurrency:     16,
			InterProbeDelay: 4 * time.Millisecond,
			ICMPTimeout:     250 * time.Millisecond,
			TCPTimeout:      200 * time.Millisecond,
			SendARPWorkers:  24,
		}
	}
}

// ScanBlock represents a sequential /24 (or smaller) slice of targets.
type ScanBlock struct {
	Index   int
	Prefix  netip.Prefix
	Stage   string
	Targets []netip.Addr
}

// ScanProgressSnapshot reports live staged scan progress without breaking SSE contracts.
type ScanProgressSnapshot struct {
	Active             bool   `json:"active"`
	ScanID             string `json:"scan_id"`
	ScanMode           string `json:"scan_mode"`
	RateProfile        string `json:"rate_profile"`
	Stage              string `json:"stage"`
	BlocksCompleted    int    `json:"blocks_completed"`
	BlocksTotal        int    `json:"blocks_total"`
	HostsProcessed     int    `json:"hosts_processed"`
	HostsTotalEstimate int    `json:"hosts_total_estimate"`
	HostsFound         int    `json:"hosts_found"`
	ElapsedMs          int64  `json:"elapsed_ms"`
	Cancelled          bool   `json:"cancelled"`
}

// ProgressCallback receives snapshots during staged discovery execution.
type ProgressCallback func(ScanProgressSnapshot)

// ScanPlan describes the validated, staged execution plan for a discovery run.
type ScanPlan struct {
	Mode           string
	RateConfig     RateConfig
	TargetPrefix   netip.Prefix
	IsExternal     bool
	IsHighRisk     bool
	Blocks         []ScanBlock
	EstimatedHosts int
}

var (
	prefixRFC1918A   = netip.MustParsePrefix("10.0.0.0/8")
	prefixRFC1918B   = netip.MustParsePrefix("172.16.0.0/12")
	prefixRFC1918C   = netip.MustParsePrefix("192.168.0.0/16")
	prefixLinkLocal  = netip.MustParsePrefix("169.254.0.0/16")
	prefixLoopback   = netip.MustParsePrefix("127.0.0.0/8")
	prefixMulticast  = netip.MustParsePrefix("224.0.0.0/4")
	prefixUnspec     = netip.MustParsePrefix("0.0.0.0/8")
	prefixReserved   = netip.MustParsePrefix("240.0.0.0/4")
)

func lastAddrInPrefix(p netip.Prefix) netip.Addr {
	m := p.Masked()
	b := m.Addr().As4()
	hostBits := uint(32 - m.Bits())
	ipNum := uint32(b[0])<<24 | uint32(b[1])<<16 | uint32(b[2])<<8 | uint32(b[3])
	last := ipNum | ((uint32(1) << hostBits) - 1)
	return netip.AddrFrom4([4]byte{
		byte(last >> 24),
		byte(last >> 16),
		byte(last >> 8),
		byte(last),
	})
}

// IsPrivateOrLinkLocalPrefix reports whether the entire IPv4 prefix sits inside RFC1918 or 169.254.0.0/16.
func IsPrivateOrLinkLocalPrefix(p netip.Prefix) bool {
	if !p.IsValid() || !p.Addr().Is4() {
		return false
	}
	m := p.Masked()
	start := m.Addr()
	end := lastAddrInPrefix(m)
	for _, allowed := range []netip.Prefix{prefixRFC1918A, prefixRFC1918B, prefixRFC1918C, prefixLinkLocal} {
		if allowed.Contains(start) && allowed.Contains(end) {
			return true
		}
	}
	return false
}

// ValidateCustomIPv4CIDR strictly validates a user-provided IPv4 CIDR range.
// Rejects IPv6 (including /64 blind sweeps), loopback, multicast, unspecified, reserved, and < /16 blocks.
func ValidateCustomIPv4CIDR(raw string) (netip.Prefix, error) {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return netip.Prefix{}, fmt.Errorf("%w: empty target_cidr", ErrInvalidTargetCIDR)
	}
	p, err := netip.ParsePrefix(trimmed)
	if err != nil {
		return netip.Prefix{}, fmt.Errorf("%w: %v", ErrInvalidTargetCIDR, err)
	}
	if !p.Addr().Is4() {
		return netip.Prefix{}, fmt.Errorf("%w: only IPv4 CIDR is supported (IPv6 /64 sweeping is forbidden)", ErrInvalidTargetCIDR)
	}
	m := p.Masked()
	if m.Bits() < MinCustomCIDRPrefixBits {
		return netip.Prefix{}, fmt.Errorf("%w: prefix /%d exceeds maximum /%d range (65,534 hosts)", ErrInvalidTargetCIDR, m.Bits(), MinCustomCIDRPrefixBits)
	}
	if m.Bits() > 32 {
		return netip.Prefix{}, fmt.Errorf("%w: invalid prefix length /%d", ErrInvalidTargetCIDR, m.Bits())
	}
	start := m.Addr()
	end := lastAddrInPrefix(m)
	for _, forbidden := range []netip.Prefix{prefixLoopback, prefixMulticast, prefixUnspec, prefixReserved} {
		if forbidden.Overlaps(m) {
			return netip.Prefix{}, fmt.Errorf("%w: CIDR %s overlaps forbidden range %s", ErrInvalidTargetCIDR, m, forbidden)
		}
	}
	if start == netip.AddrFrom4([4]byte{255, 255, 255, 255}) || end == netip.AddrFrom4([4]byte{255, 255, 255, 255}) {
		return netip.Prefix{}, fmt.Errorf("%w: limited broadcast 255.255.255.255 is forbidden", ErrInvalidTargetCIDR)
	}
	return m, nil
}

func isContainedInAny(target netip.Prefix, onLink []netip.Prefix) bool {
	m := target.Masked()
	start := m.Addr()
	end := lastAddrInPrefix(m)
	for _, ol := range onLink {
		if !ol.IsValid() || !ol.Addr().Is4() {
			continue
		}
		om := ol.Masked()
		if om.Contains(start) && om.Contains(end) {
			return true
		}
	}
	return false
}

// SplitInto24Blocks divides target into sequential /24 blocks (or a single smaller block),
// always ordering the host's own /24 block FIRST as stage_2_own_24.
func SplitInto24Blocks(target netip.Prefix, hostIP netip.Addr) []ScanBlock {
	m := target.Masked()
	if !m.IsValid() || !m.Addr().Is4() {
		return nil
	}
	if m.Bits() >= 24 {
		targets := usableHostsInSmallPrefix(m, hostIP)
		stage := StageRemainingBlocks
		if hostIP.Is4() && m.Contains(hostIP) {
			stage = StageOwn24
		}
		return []ScanBlock{{
			Index:   0,
			Prefix:  m,
			Stage:   stage,
			Targets: targets,
		}}
	}

	var ownBlock *ScanBlock
	var others []ScanBlock
	base := m.Addr().As4()
	baseNum := uint32(base[0])<<24 | uint32(base[1])<<16 | uint32(base[2])<<8 | uint32(base[3])
	totalBlocks := 1 << (24 - m.Bits())

	for i := 0; i < totalBlocks; i++ {
		blkNum := baseNum + uint32(i<<8)
		blkAddr := netip.AddrFrom4([4]byte{
			byte(blkNum >> 24),
			byte(blkNum >> 16),
			byte(blkNum >> 8),
			0,
		})
		blkPrefix := netip.PrefixFrom(blkAddr, 24)
		targets := usableHostsInSmallPrefix(blkPrefix, hostIP)
		if hostIP.Is4() && blkPrefix.Contains(hostIP) && ownBlock == nil {
			b := ScanBlock{Prefix: blkPrefix, Stage: StageOwn24, Targets: targets}
			ownBlock = &b
		} else {
			others = append(others, ScanBlock{Prefix: blkPrefix, Stage: StageRemainingBlocks, Targets: targets})
		}
	}

	out := make([]ScanBlock, 0, totalBlocks)
	if ownBlock != nil {
		out = append(out, *ownBlock)
	}
	out = append(out, others...)
	for i := range out {
		out[i].Index = i
	}
	return out
}

func usableHostsInSmallPrefix(p netip.Prefix, hostIP netip.Addr) []netip.Addr {
	m := p.Masked()
	if m.Bits() == 32 {
		return []netip.Addr{m.Addr()}
	}
	if m.Bits() == 31 {
		a := m.Addr()
		b := a.Next()
		var out []netip.Addr
		if a != hostIP {
			out = append(out, a)
		}
		if b != hostIP {
			out = append(out, b)
		}
		return out
	}
	out := make([]netip.Addr, 0, 254)
	end := lastAddrInPrefix(m)
	for cur := m.Addr().Next(); cur.IsValid() && m.Contains(cur) && cur != end; cur = cur.Next() {
		if cur == hostIP {
			continue
		}
		out = append(out, cur)
	}
	return out
}

// BuildScanPlan resolves mode/rate defaults and strictly enforces > /24 explicit_approval,
// /20+ / full+fast_lan / external custom_cidr high_risk_confirmed, and external target checks.
func BuildScanPlan(hostIP netip.Addr, hostPrefixBits uint8, onLinkPrefixes []netip.Prefix, opts ScanOptions) (ScanPlan, error) {
	mode := strings.ToLower(strings.TrimSpace(opts.ScanMode))
	legacyImplicit := mode == ""
	if legacyImplicit {
		if hostPrefixBits < MaxAutoSweepPrefixBits {
			if !opts.AllowSampleCap && !opts.ExplicitApproval {
				return ScanPlan{}, ErrExplicitApprovalRequired
			}
			mode = ScanModeSample
		} else {
			mode = ScanModeFull
		}
	}

	switch mode {
	case ScanModePassiveOnly, ScanModeOwn24, ScanModeSample, ScanModeFull, ScanModeCustomCIDR:
	default:
		return ScanPlan{}, fmt.Errorf("%w: unknown scan_mode %q", ErrInvalidTargetCIDR, mode)
	}

	largeSubnet := hostPrefixBits > 0 && hostPrefixBits < MaxAutoSweepPrefixBits
	approved := opts.ExplicitApproval || opts.AllowSampleCap
	rateCfg := ResolveRateConfig(opts.RateProfile, largeSubnet || mode == ScanModeCustomCIDR)
	if opts.SendARPWorkers >= 16 && opts.SendARPWorkers <= 32 {
		rateCfg.SendARPWorkers = opts.SendARPWorkers
	}

	plan := ScanPlan{
		Mode:       mode,
		RateConfig: rateCfg,
	}

	// passive_only performs zero active sweeping; always permitted cleanly.
	if mode == ScanModePassiveOnly {
		if hostIP.Is4() && hostPrefixBits > 0 {
			plan.TargetPrefix = netip.PrefixFrom(hostIP, int(hostPrefixBits)).Masked()
		}
		return plan, nil
	}

	if mode == ScanModeCustomCIDR {
		target, err := ValidateCustomIPv4CIDR(opts.TargetCIDR)
		if err != nil {
			return ScanPlan{}, err
		}
		plan.TargetPrefix = target
		isExternal := !IsPrivateOrLinkLocalPrefix(target) || len(onLinkPrefixes) == 0 || !isContainedInAny(target, onLinkPrefixes)
		plan.IsExternal = isExternal
		if isExternal && !opts.ExplicitExternalTarget {
			return ScanPlan{}, fmt.Errorf("%w: %s is off-link or non-RFC1918", ErrExternalTargetApprovalRequired, target)
		}
		isHighRisk := isExternal || target.Bits() <= HighRiskPrefixBits || rateCfg.Profile == RateProfileFastLAN
		plan.IsHighRisk = isHighRisk
		if isHighRisk && !opts.HighRiskConfirmed {
			return ScanPlan{}, fmt.Errorf("%w: custom_cidr %s (%s) requires high_risk_confirmed=true", ErrHighRiskConfirmationRequired, target, rateCfg.Profile)
		}
		plan.Blocks = SplitInto24Blocks(target, hostIP)
		for _, b := range plan.Blocks {
			plan.EstimatedHosts += len(b.Targets)
		}
		return plan, nil
	}

	// Modes operating on the active on-link subnet (own_24, sample, full):
	if largeSubnet && !approved {
		return ScanPlan{}, ErrExplicitApprovalRequired
	}
	if !hostIP.Is4() || hostPrefixBits == 0 {
		return plan, nil
	}

	subnetPrefix := netip.PrefixFrom(hostIP, int(hostPrefixBits)).Masked()
	plan.TargetPrefix = subnetPrefix

	switch mode {
	case ScanModeOwn24:
		ownPrefix := netip.PrefixFrom(hostIP, 24).Masked()
		if hostPrefixBits >= 24 {
			ownPrefix = subnetPrefix
		}
		targets := usableHostsInSmallPrefix(ownPrefix, hostIP)
		plan.Blocks = []ScanBlock{{
			Index:   0,
			Prefix:  ownPrefix,
			Stage:   StageOwn24,
			Targets: targets,
		}}
		plan.EstimatedHosts = len(targets)
		return plan, nil

	case ScanModeSample:
		capN := opts.MaxSampleTarget
		if capN <= 0 || capN > MaxSafeSampleTargets {
			capN = MaxSafeSampleTargets
		}
		sample, _ := ComputeIPv4Targets(hostIP, hostPrefixBits, capN)
		if hostPrefixBits >= 24 && len(sample) > capN {
			sample = sample[:capN]
		}
		plan.Blocks = []ScanBlock{{
			Index:   0,
			Prefix:  subnetPrefix,
			Stage:   StageOwn24,
			Targets: sample,
		}}
		plan.EstimatedHosts = len(sample)
		return plan, nil

	case ScanModeFull:
		if hostPrefixBits < MinCustomCIDRPrefixBits {
			return ScanPlan{}, fmt.Errorf("%w: full scan of /%d exceeds maximum /%d range (65,534 hosts)", ErrInvalidTargetCIDR, hostPrefixBits, MinCustomCIDRPrefixBits)
		}
		isHighRisk := (hostPrefixBits <= HighRiskPrefixBits) || (rateCfg.Profile == RateProfileFastLAN)
		plan.IsHighRisk = isHighRisk
		if isHighRisk && !opts.HighRiskConfirmed {
			return ScanPlan{}, fmt.Errorf("%w: full scan of /%d (%s) requires high_risk_confirmed=true", ErrHighRiskConfirmationRequired, hostPrefixBits, rateCfg.Profile)
		}
		plan.Blocks = SplitInto24Blocks(subnetPrefix, hostIP)
		for _, b := range plan.Blocks {
			plan.EstimatedHosts += len(b.Targets)
		}
		return plan, nil
	}
	return plan, nil
}
