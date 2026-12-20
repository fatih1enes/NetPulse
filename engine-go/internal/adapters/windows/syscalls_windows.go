//go:build windows

// Package windows contains the Windows platform discovery adapters.
// ALL unsafe.Pointer and SyscallN transitions in this package are strictly
// isolated to this single file, paired with runtime.KeepAlive.
package windows

import (
	"encoding/binary"
	"errors"
	"fmt"
	"net/netip"
	"runtime"
	"strings"
	"syscall"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"
)

var (
	modIphlpapi = windows.NewLazySystemDLL("iphlpapi.dll")
	modWlanapi  = windows.NewLazySystemDLL("wlanapi.dll")

	procGetIpNetTable2          = modIphlpapi.NewProc("GetIpNetTable2")
	procFreeMibTable            = modIphlpapi.NewProc("FreeMibTable")
	procSendARP                 = modIphlpapi.NewProc("SendARP")
	procIcmpCreateFile          = modIphlpapi.NewProc("IcmpCreateFile")
	procIcmpCloseHandle         = modIphlpapi.NewProc("IcmpCloseHandle")
	procIcmpSendEcho            = modIphlpapi.NewProc("IcmpSendEcho")
	procIcmp6CreateFile         = modIphlpapi.NewProc("Icmp6CreateFile")
	procIcmp6SendEcho2          = modIphlpapi.NewProc("Icmp6SendEcho2")
	procIcmp6ParseReplies       = modIphlpapi.NewProc("Icmp6ParseReplies")
	procWlanOpenHandle          = modWlanapi.NewProc("WlanOpenHandle")
	procWlanCloseHandle         = modWlanapi.NewProc("WlanCloseHandle")
	procWlanEnumInterfaces      = modWlanapi.NewProc("WlanEnumInterfaces")
	procWlanQueryInterface      = modWlanapi.NewProc("WlanQueryInterface")
	procWlanGetAvailableNetList = modWlanapi.NewProc("WlanGetAvailableNetworkList")
	procWlanGetNetworkBssList   = modWlanapi.NewProc("WlanGetNetworkBssList")
	procWlanFreeMemory          = modWlanapi.NewProc("WlanFreeMemory")
)

const (
	wlanIntfOpcodeCurrentConnection = 7
	wlanInterfaceStateConnected     = 1

	// Verified via x86_64-w64-mingw32 headers (windows/amd64):
	mibIPNetRow2Size            = 88
	mibIPNetTable2HeaderSize    = 8
	wlanInterfaceInfoListOffset = 8
	wlanInterfaceInfoSize       = 532
	wlanAssocAttrOffset         = 520
	wlanAssocSsidOffset         = 0
	wlanAssocBssidOffset        = 40
	wlanAssocSignalOffset       = 56
	wlanAvailNetListOffset      = 8
	wlanBssListOffset           = 8
)

// OSVersion captures Windows major/minor/build via RtlGetVersion.
type OSVersion struct {
	Major uint32 `json:"major"`
	Minor uint32 `json:"minor"`
	Build uint32 `json:"build"`
}

// String returns e.g. "10.0.26300".
func (v OSVersion) String() string {
	return fmt.Sprintf("%d.%d.%d", v.Major, v.Minor, v.Build)
}

// GetWindowsVersion reads exact OS build via RtlGetVersion (no manifest lie).
func GetWindowsVersion() OSVersion {
	v := windows.RtlGetVersion()
	if v == nil {
		return OSVersion{}
	}
	return OSVersion{
		Major: v.MajorVersion,
		Minor: v.MinorVersion,
		Build: v.BuildNumber,
	}
}

// NeighborRow is a safe Go representation of MIB_IPNET_ROW2.
type NeighborRow struct {
	IP             netip.Addr
	InterfaceIndex uint32
	InterfaceLuid  uint64
	MAC            string
	State          uint32
	IsRouter       bool
	IsUnreachable  bool
}

// GetIpNetTable2Rows calls GetIpNetTable2(family) and copies results into Go memory.
func GetIpNetTable2Rows(family uint16) ([]NeighborRow, error) {
	var tablePtr unsafe.Pointer
	r1, _, _ := procGetIpNetTable2.Call(uintptr(family), uintptr(unsafe.Pointer(&tablePtr)))
	if r1 != 0 {
		return nil, windows.Errno(r1)
	}
	if tablePtr == nil {
		return nil, nil
	}
	defer procFreeMibTable.Call(uintptr(tablePtr))

	numEntries := *(*uint32)(tablePtr)
	rows := make([]NeighborRow, 0, numEntries)
	base := unsafe.Add(tablePtr, mibIPNetTable2HeaderSize)
	for i := uint32(0); i < numEntries; i++ {
		raw := unsafe.Slice((*byte)(unsafe.Add(base, int(i)*mibIPNetRow2Size)), mibIPNetRow2Size)
		ip := parseSockaddrInet(raw[:28])
		if !ip.IsValid() {
			continue
		}
		ifIdx := binary.LittleEndian.Uint32(raw[28:32])
		luid := binary.LittleEndian.Uint64(raw[32:40])
		physLen := binary.LittleEndian.Uint32(raw[72:76])
		state := binary.LittleEndian.Uint32(raw[76:80])
		flags := raw[80]
		mac := ""
		if physLen == 6 {
			mac = formatMAC(raw[40:46])
		}
		rows = append(rows, NeighborRow{
			IP:             ip,
			InterfaceIndex: ifIdx,
			InterfaceLuid:  luid,
			MAC:            mac,
			State:          state,
			IsRouter:       (flags & 0x01) != 0,
			IsUnreachable:  (flags & 0x02) != 0,
		})
	}
	return rows, nil
}

func parseSockaddrInet(b []byte) netip.Addr {
	fam := binary.LittleEndian.Uint16(b[0:2])
	switch fam {
	case windows.AF_INET:
		var a4 [4]byte
		copy(a4[:], b[4:8])
		return netip.AddrFrom4(a4)
	case windows.AF_INET6:
		var a16 [16]byte
		copy(a16[:], b[8:24])
		return netip.AddrFrom16(a16)
	default:
		return netip.Addr{}
	}
}

func formatMAC(b []byte) string {
	return fmt.Sprintf("%02X:%02X:%02X:%02X:%02X:%02X", b[0], b[1], b[2], b[3], b[4], b[5])
}

// SendARPQuery resolves an IPv4 neighbor MAC using iphlpapi SendARP.
func SendARPQuery(dst netip.Addr, src netip.Addr) (string, error) {
	if !dst.Is4() {
		return "", errors.New("SendARP requires IPv4 destination")
	}
	dstBytes := dst.As4()
	dstIP := binary.LittleEndian.Uint32(dstBytes[:])
	var srcIP uint32
	if src.Is4() {
		srcBytes := src.As4()
		srcIP = binary.LittleEndian.Uint32(srcBytes[:])
	}
	var macBuf [8]byte
	macLen := uint32(6)
	r1, _, _ := procSendARP.Call(
		uintptr(dstIP),
		uintptr(srcIP),
		uintptr(unsafe.Pointer(&macBuf[0])),
		uintptr(unsafe.Pointer(&macLen)),
	)
	runtime.KeepAlive(&macBuf)
	runtime.KeepAlive(&macLen)
	if r1 != 0 {
		return "", windows.Errno(r1)
	}
	if macLen != 6 {
		return "", fmt.Errorf("unexpected ARP MAC length: %d", macLen)
	}
	return formatMAC(macBuf[:6]), nil
}

// ICMPEchoV4 sends a single synchronous IPv4 ICMP echo via IcmpSendEcho.
func ICMPEchoV4(dst netip.Addr, timeout time.Duration) (rttMs float64, ok bool, err error) {
	if !dst.Is4() {
		return 0, false, errors.New("ICMPEchoV4 requires IPv4 address")
	}
	h, _, callErr := procIcmpCreateFile.Call()
	if h == uintptr(windows.InvalidHandle) || h == 0 {
		return 0, false, callErr
	}
	defer procIcmpCloseHandle.Call(h)

	dstBytes := dst.As4()
	dstIP := binary.LittleEndian.Uint32(dstBytes[:])
	sendData := []byte("np")
	replyBuf := make([]byte, 128) // >= sizeof(ICMP_ECHO_REPLY)(40) + len(sendData) + 8
	timeoutMs := uint32(timeout.Milliseconds())
	if timeoutMs == 0 {
		timeoutMs = 250
	}

	r1, _, _ := procIcmpSendEcho.Call(
		h,
		uintptr(dstIP),
		uintptr(unsafe.Pointer(&sendData[0])),
		uintptr(len(sendData)),
		0,
		uintptr(unsafe.Pointer(&replyBuf[0])),
		uintptr(len(replyBuf)),
		uintptr(timeoutMs),
	)
	runtime.KeepAlive(sendData)
	runtime.KeepAlive(replyBuf)
	if r1 == 0 {
		return 0, false, nil
	}
	status := binary.LittleEndian.Uint32(replyBuf[4:8])
	rtt := binary.LittleEndian.Uint32(replyBuf[8:12])
	if status != 0 {
		return 0, false, nil
	}
	return float64(rtt), true, nil
}

// ipOptionInformation matches Windows amd64 IP_OPTION_INFORMATION (16 bytes):
// verified via MinGW-w64: Ttl=0, Tos=1, Flags=2, OptionsSize=3, OptionsData=8.
type ipOptionInformation struct {
	Ttl         uint8
	Tos         uint8
	Flags       uint8
	OptionsSize uint8
	_           [4]byte
	OptionsData uintptr
}

// ICMPEchoV4TTLResult captures a single TTL-bounded IPv4 ICMP echo reply.
type ICMPEchoV4TTLResult struct {
	Responder   netip.Addr
	Status      uint32 // 0 = IP_SUCCESS, 11013 = IP_TTL_EXPIRED_TRANSIT
	RTTMs       float64
	ReachedDest bool
	TTLExpired  bool
}

// ICMPEchoV4WithTTL sends one synchronous IPv4 ICMP echo with a custom IP TTL.
func ICMPEchoV4WithTTL(dst netip.Addr, ttl uint8, timeout time.Duration) (ICMPEchoV4TTLResult, error) {
	if !dst.Is4() {
		return ICMPEchoV4TTLResult{}, errors.New("ICMPEchoV4WithTTL requires IPv4 address")
	}
	if ttl == 0 {
		ttl = 1
	}
	h, _, callErr := procIcmpCreateFile.Call()
	if h == uintptr(windows.InvalidHandle) || h == 0 {
		return ICMPEchoV4TTLResult{}, callErr
	}
	defer procIcmpCloseHandle.Call(h)

	dstBytes := dst.As4()
	dstIP := binary.LittleEndian.Uint32(dstBytes[:])
	sendData := []byte("np")
	replyBuf := make([]byte, 128) // >= sizeof(ICMP_ECHO_REPLY)(40) + len(sendData) + 8
	opt := ipOptionInformation{Ttl: ttl}
	timeoutMs := uint32(timeout.Milliseconds())
	if timeoutMs == 0 {
		timeoutMs = 500
	}

	r1, _, _ := procIcmpSendEcho.Call(
		h,
		uintptr(dstIP),
		uintptr(unsafe.Pointer(&sendData[0])),
		uintptr(len(sendData)),
		uintptr(unsafe.Pointer(&opt)),
		uintptr(unsafe.Pointer(&replyBuf[0])),
		uintptr(len(replyBuf)),
		uintptr(timeoutMs),
	)
	runtime.KeepAlive(&opt)
	runtime.KeepAlive(sendData)
	runtime.KeepAlive(replyBuf)
	if r1 == 0 {
		return ICMPEchoV4TTLResult{}, nil
	}
	var resp4 [4]byte
	copy(resp4[:], replyBuf[0:4])
	status := binary.LittleEndian.Uint32(replyBuf[4:8])
	rtt := binary.LittleEndian.Uint32(replyBuf[8:12])
	const ipTTLExpiredTransit = 11013
	return ICMPEchoV4TTLResult{
		Responder:   netip.AddrFrom4(resp4),
		Status:      status,
		RTTMs:       float64(rtt),
		ReachedDest: status == 0,
		TTLExpired:  status == ipTTLExpiredTransit,
	}, nil
}

// ICMPEchoV6Sync sends a strictly synchronous IPv6 ICMP echo (Event=0, ApcRoutine=0)
// with explicit Scope ID via Icmp6CreateFile + Icmp6SendEcho2 + Icmp6ParseReplies.
func ICMPEchoV6Sync(dst netip.Addr, scopeID uint32, timeout time.Duration) (rttMs float64, ok bool, err error) {
	if !dst.Is6() {
		return 0, false, errors.New("ICMPEchoV6Sync requires IPv6 address")
	}
	h, _, callErr := procIcmp6CreateFile.Call()
	if h == uintptr(windows.InvalidHandle) || h == 0 {
		return 0, false, callErr
	}
	defer procIcmpCloseHandle.Call(h)

	var srcSA [28]byte
	binary.LittleEndian.PutUint16(srcSA[0:2], windows.AF_INET6)
	binary.LittleEndian.PutUint32(srcSA[24:28], scopeID)

	var dstSA [28]byte
	binary.LittleEndian.PutUint16(dstSA[0:2], windows.AF_INET6)
	dstBytes := dst.As16()
	copy(dstSA[8:24], dstBytes[:])
	binary.LittleEndian.PutUint32(dstSA[24:28], scopeID)

	sendData := []byte("np")
	replyBuf := make([]byte, 128) // >= sizeof(ICMPV6_ECHO_REPLY)(36) + len(sendData) + 8
	timeoutMs := uint32(timeout.Milliseconds())
	if timeoutMs == 0 {
		timeoutMs = 300
	}

	// Strictly synchronous call: Event = 0, ApcRoutine = 0, ApcContext = 0.
	r1, _, _ := procIcmp6SendEcho2.Call(
		h,
		0, // Event = 0 (synchronous)
		0, // ApcRoutine = 0 (synchronous)
		0, // ApcContext = 0
		uintptr(unsafe.Pointer(&srcSA[0])),
		uintptr(unsafe.Pointer(&dstSA[0])),
		uintptr(unsafe.Pointer(&sendData[0])),
		uintptr(len(sendData)),
		0,
		uintptr(unsafe.Pointer(&replyBuf[0])),
		uintptr(len(replyBuf)),
		uintptr(timeoutMs),
	)
	runtime.KeepAlive(&srcSA)
	runtime.KeepAlive(&dstSA)
	runtime.KeepAlive(sendData)
	runtime.KeepAlive(replyBuf)
	if r1 == 0 {
		return 0, false, nil
	}

	parsed, _, _ := procIcmp6ParseReplies.Call(
		uintptr(unsafe.Pointer(&replyBuf[0])),
		uintptr(len(replyBuf)),
	)
	runtime.KeepAlive(replyBuf)
	if parsed == 0 {
		return 0, false, nil
	}
	status := binary.LittleEndian.Uint32(replyBuf[28:32])
	rtt := binary.LittleEndian.Uint32(replyBuf[32:36])
	if status != 0 {
		return 0, false, nil
	}
	return float64(rtt), true, nil
}

// RawAdapterSnapshot holds safe Go values extracted from GetAdaptersAddresses.
type RawAdapterSnapshot struct {
	Name        string
	Description string
	Friendly    string
	GUID        string
	DNSSuffix   string
	IfIndex     uint32
	IfType      uint32
	OperStatus  uint32
	MAC         string
	Addresses   []AdapterPrefix
	Gateways    []netip.Addr
}

// AdapterPrefix captures a single unicast IP and prefix length on an adapter.
type AdapterPrefix struct {
	IP           netip.Addr
	PrefixLength uint8
}

// EnumAdaptersSafe wraps golang.org/x/sys/windows.GetAdaptersAddresses.
func EnumAdaptersSafe() ([]RawAdapterSnapshot, error) {
	flags := uint32(windows.GAA_FLAG_INCLUDE_PREFIX | windows.GAA_FLAG_INCLUDE_GATEWAYS)
	size := uint32(15 * 1024)
	var buf []byte
	for attempt := 0; attempt < 4; attempt++ {
		buf = make([]byte, size)
		err := windows.GetAdaptersAddresses(windows.AF_UNSPEC, flags, 0, (*windows.IpAdapterAddresses)(unsafe.Pointer(&buf[0])), &size)
		if err == nil {
			break
		}
		if !errors.Is(err, windows.ERROR_BUFFER_OVERFLOW) {
			return nil, err
		}
		if attempt == 3 {
			return nil, err
		}
	}

	var out []RawAdapterSnapshot
	for aa := (*windows.IpAdapterAddresses)(unsafe.Pointer(&buf[0])); aa != nil; aa = aa.Next {
		snap := RawAdapterSnapshot{
			Name:        windows.BytePtrToString(aa.AdapterName),
			Description: windows.UTF16PtrToString(aa.Description),
			Friendly:    windows.UTF16PtrToString(aa.FriendlyName),
			GUID:        windows.BytePtrToString(aa.AdapterName),
			DNSSuffix:   strings.TrimSpace(windows.UTF16PtrToString(aa.DnsSuffix)),
			IfIndex:     aa.IfIndex,
			IfType:      aa.IfType,
			OperStatus:  aa.OperStatus,
		}
		if aa.PhysicalAddressLength == 6 {
			snap.MAC = formatMAC(aa.PhysicalAddress[:6])
		}
		for ua := aa.FirstUnicastAddress; ua != nil; ua = ua.Next {
			if ip, ok := socketAddrToNetip(ua.Address); ok {
				snap.Addresses = append(snap.Addresses, AdapterPrefix{
					IP:           ip,
					PrefixLength: ua.OnLinkPrefixLength,
				})
			}
		}
		for gw := aa.FirstGatewayAddress; gw != nil; gw = gw.Next {
			if ip, ok := socketAddrToNetip(gw.Address); ok {
				snap.Gateways = append(snap.Gateways, ip)
			}
		}
		out = append(out, snap)
	}
	runtime.KeepAlive(buf)
	return out, nil
}

func socketAddrToNetip(sa windows.SocketAddress) (netip.Addr, bool) {
	if sa.Sockaddr == nil {
		return netip.Addr{}, false
	}
	switch sa.Sockaddr.Addr.Family {
	case windows.AF_INET:
		raw := (*windows.RawSockaddrInet4)(unsafe.Pointer(sa.Sockaddr))
		return netip.AddrFrom4(raw.Addr), true
	case windows.AF_INET6:
		raw := (*windows.RawSockaddrInet6)(unsafe.Pointer(sa.Sockaddr))
		return netip.AddrFrom16(raw.Addr), true
	default:
		return netip.Addr{}, false
	}
}

// RawWlanProbe summarizes passive wlanapi calls without triggering WlanScan.
type RawWlanProbe struct {
	HasInterface           bool
	InterfaceCount         int
	InterfaceDescription   string
	Connected              bool
	SSID                   string
	BSSID                  string
	SignalQuality          uint32
	QueryInterfaceCode     uint32
	AvailableNetworksCode  uint32
	AvailableNetworkCount  uint32
	BssListCode            uint32
	BssEntryCount          uint32
	OpenHandleCode         uint32
	EnumInterfacesCode     uint32
}

// ProbeWlanPassive performs read-only WlanOpenHandle/EnumInterfaces/QueryInterface/
// GetAvailableNetworkList/GetNetworkBssList calls without calling WlanScan.
func ProbeWlanPassive() RawWlanProbe {
	var res RawWlanProbe
	var negVer uint32
	var clientHandle windows.Handle
	r1, _, _ := procWlanOpenHandle.Call(
		uintptr(2),
		0,
		uintptr(unsafe.Pointer(&negVer)),
		uintptr(unsafe.Pointer(&clientHandle)),
	)
	runtime.KeepAlive(&negVer)
	runtime.KeepAlive(&clientHandle)
	res.OpenHandleCode = uint32(r1)
	if r1 != 0 || clientHandle == 0 {
		return res
	}
	defer procWlanCloseHandle.Call(uintptr(clientHandle), 0)

	var listPtr unsafe.Pointer
	r1, _, _ = procWlanEnumInterfaces.Call(
		uintptr(clientHandle),
		0,
		uintptr(unsafe.Pointer(&listPtr)),
	)
	res.EnumInterfacesCode = uint32(r1)
	if r1 != 0 || listPtr == nil {
		return res
	}
	defer procWlanFreeMemory.Call(uintptr(listPtr))

	numItems := *(*uint32)(listPtr)
	res.InterfaceCount = int(numItems)
	if numItems == 0 {
		return res
	}
	res.HasInterface = true

	// Inspect first WLAN interface entry (offset 8, size 532).
	intfBytes := unsafe.Slice((*byte)(unsafe.Add(listPtr, wlanInterfaceInfoListOffset)), wlanInterfaceInfoSize)
	var intfGUID windows.GUID
	copy((*[16]byte)(unsafe.Pointer(&intfGUID))[:], intfBytes[0:16])
	descUnits := make([]uint16, 256)
	for i := 0; i < 256; i++ {
		descUnits[i] = binary.LittleEndian.Uint16(intfBytes[16+i*2 : 18+i*2])
	}
	res.InterfaceDescription = syscall.UTF16ToString(descUnits)
	state := binary.LittleEndian.Uint32(intfBytes[528:532])
	res.Connected = state == wlanInterfaceStateConnected

	// 1. WlanQueryInterface (current connection)
	var dataSize uint32
	var dataPtr unsafe.Pointer
	var opcodeValueType uint32
	qCode, _, _ := procWlanQueryInterface.Call(
		uintptr(clientHandle),
		uintptr(unsafe.Pointer(&intfGUID)),
		uintptr(wlanIntfOpcodeCurrentConnection),
		0,
		uintptr(unsafe.Pointer(&dataSize)),
		uintptr(unsafe.Pointer(&dataPtr)),
		uintptr(unsafe.Pointer(&opcodeValueType)),
	)
	runtime.KeepAlive(&intfGUID)
	runtime.KeepAlive(&dataSize)
	runtime.KeepAlive(&opcodeValueType)
	res.QueryInterfaceCode = uint32(qCode)
	if qCode == 0 && dataPtr != nil {
		if dataSize >= wlanAssocAttrOffset+60 {
			attr := unsafe.Slice((*byte)(dataPtr), dataSize)
			ssidLen := binary.LittleEndian.Uint32(attr[wlanAssocAttrOffset+wlanAssocSsidOffset : wlanAssocAttrOffset+wlanAssocSsidOffset+4])
			if ssidLen > 0 && ssidLen <= 32 {
				res.SSID = string(attr[wlanAssocAttrOffset+wlanAssocSsidOffset+4 : wlanAssocAttrOffset+wlanAssocSsidOffset+4+ssidLen])
			}
			res.BSSID = formatMAC(attr[wlanAssocAttrOffset+wlanAssocBssidOffset : wlanAssocAttrOffset+wlanAssocBssidOffset+6])
			res.SignalQuality = binary.LittleEndian.Uint32(attr[wlanAssocAttrOffset+wlanAssocSignalOffset : wlanAssocAttrOffset+wlanAssocSignalOffset+4])
		}
		procWlanFreeMemory.Call(uintptr(dataPtr))
	}

	// 2. WlanGetAvailableNetworkList (passive read-only)
	var availPtr unsafe.Pointer
	aCode, _, _ := procWlanGetAvailableNetList.Call(
		uintptr(clientHandle),
		uintptr(unsafe.Pointer(&intfGUID)),
		0,
		0,
		uintptr(unsafe.Pointer(&availPtr)),
	)
	runtime.KeepAlive(&intfGUID)
	res.AvailableNetworksCode = uint32(aCode)
	if aCode == 0 && availPtr != nil {
		res.AvailableNetworkCount = *(*uint32)(availPtr)
		procWlanFreeMemory.Call(uintptr(availPtr))
	}

	// 3. WlanGetNetworkBssList (passive read-only)
	var bssPtr unsafe.Pointer
	bCode, _, _ := procWlanGetNetworkBssList.Call(
		uintptr(clientHandle),
		uintptr(unsafe.Pointer(&intfGUID)),
		0, // pDot11Ssid = nil (all cached BSS entries)
		0, // dot11BssType = dot11_BSS_type_any (0 or 3)
		0, // bSecurityEnabled = false
		0, // pReserved = nil
		uintptr(unsafe.Pointer(&bssPtr)),
	)
	runtime.KeepAlive(&intfGUID)
	res.BssListCode = uint32(bCode)
	if bCode == 0 && bssPtr != nil {
		res.BssEntryCount = *(*uint32)(bssPtr)
		procWlanFreeMemory.Call(uintptr(bssPtr))
	}
	return res
}
