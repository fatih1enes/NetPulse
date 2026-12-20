import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/generated/default_client/models/scan_mode_strategy.dart';
import 'package:netpulse_app/generated/default_client/models/scan_rate_profile.dart';
import 'package:netpulse_app/generated/default_client/models/start_scan_request_mode.dart';

/// User choices returned from the flexible scan configuration dialog.
class ScanConfigSelection {
  const ScanConfigSelection({
    required this.legacyMode,
    required this.scanMode,
    required this.rateProfile,
    required this.explicitApproval,
    required this.explicitExternalTarget,
    required this.highRiskConfirmed,
    this.targetCidr,
  });

  final StartScanRequestMode legacyMode;
  final ScanModeStrategy scanMode;
  final ScanRateProfile rateProfile;
  final bool explicitApproval;
  final bool explicitExternalTarget;
  final bool highRiskConfirmed;
  final String? targetCidr;
}

class ParsedCidrInfo {
  const ParsedCidrInfo({
    required this.valid,
    this.prefixBits = 0,
    this.estimatedHosts = 0,
    this.isPrivateOrLinkLocal = false,
    this.isOffLink = false,
    this.errorText,
  });

  final bool valid;
  final int prefixBits;
  final int estimatedHosts;
  final bool isPrivateOrLinkLocal;
  final bool isOffLink;
  final String? errorText;

  bool get isExternal => !isPrivateOrLinkLocal || isOffLink;
}

int? _ipv4ToInt(String ip) {
  final parts = ip.trim().split('.');
  if (parts.length != 4) return null;
  final nums = parts.map(int.tryParse).toList();
  if (nums.any((n) => n == null || n < 0 || n > 255)) return null;
  return (nums[0]! << 24) | (nums[1]! << 16) | (nums[2]! << 8) | nums[3]!;
}

bool _inRange(int ip, String base, int bits) {
  final baseInt = _ipv4ToInt(base)!;
  final mask = bits == 0 ? 0 : (0xFFFFFFFF << (32 - bits)) & 0xFFFFFFFF;
  return (ip & mask) == (baseInt & mask);
}

int _cidrPrefixBits(String? cidr) {
  if (cidr == null || !cidr.contains('/')) return 24;
  return int.tryParse(cidr.split('/').last.trim()) ?? 24;
}

/// Validates IPv4 CIDR identically to the Go engine guardrails.
ParsedCidrInfo inspectCustomIpv4Cidr(String raw, String? activeSubnet) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return const ParsedCidrInfo(valid: false, errorText: 'Bir IPv4 CIDR aralığı girin (ör. 192.168.10.0/24).');
  }
  if (trimmed.contains(':')) {
    return const ParsedCidrInfo(valid: false, errorText: 'IPv6 /64 kör süpürme yasaktır; yalnızca IPv4 CIDR girin.');
  }
  final parts = trimmed.split('/');
  if (parts.length != 2) {
    return const ParsedCidrInfo(valid: false, errorText: 'Geçerli biçim: A.B.C.D/maske (ör. 192.168.1.0/24).');
  }
  final ip = _ipv4ToInt(parts[0]);
  final bits = int.tryParse(parts[1]);
  if (ip == null || bits == null || bits < 0 || bits > 32) {
    return const ParsedCidrInfo(valid: false, errorText: 'Geçersiz IPv4 adresi veya önek uzunluğu.');
  }
  if (bits < 16) {
    return const ParsedCidrInfo(valid: false, errorText: '/16 üstü (65.534+ host) bloklar güvenlik nedeniyle reddedilir.');
  }
  final mask = (0xFFFFFFFF << (32 - bits)) & 0xFFFFFFFF;
  final start = ip & mask;
  final end = start | ((~mask) & 0xFFFFFFFF);
  if (_inRange(start, '127.0.0.0', 8) || _inRange(end, '127.0.0.0', 8)) {
    return const ParsedCidrInfo(valid: false, errorText: 'Loopback (127.0.0.0/8) aralığı taranamaz.');
  }
  if (_inRange(start, '224.0.0.0', 4) || _inRange(end, '224.0.0.0', 4)) {
    return const ParsedCidrInfo(valid: false, errorText: 'Multicast (224.0.0.0/4) aralığı taranamaz.');
  }
  if (_inRange(start, '0.0.0.0', 8)) {
    return const ParsedCidrInfo(valid: false, errorText: 'Belirsiz (0.0.0.0/8) aralık taranamaz.');
  }
  if (_inRange(start, '240.0.0.0', 4) || end == 0xFFFFFFFF) {
    return const ParsedCidrInfo(valid: false, errorText: 'Rezerve / sınırlı yayın (255.255.255.255) aralığı taranamaz.');
  }
  final total = 1 << (32 - bits);
  final hosts = bits >= 31 ? total : (total - 2);
  final isPrivate = (_inRange(start, '10.0.0.0', 8) && _inRange(end, '10.0.0.0', 8)) ||
      (_inRange(start, '172.16.0.0', 12) && _inRange(end, '172.16.0.0', 12)) ||
      (_inRange(start, '192.168.0.0', 16) && _inRange(end, '192.168.0.0', 16)) ||
      (_inRange(start, '169.254.0.0', 16) && _inRange(end, '169.254.0.0', 16));

  var isOffLink = false;
  if (activeSubnet != null && activeSubnet.contains('/')) {
    final sp = activeSubnet.split('/');
    final sIp = _ipv4ToInt(sp[0]);
    final sBits = int.tryParse(sp[1]);
    if (sIp != null && sBits != null && sBits > 0 && sBits <= 32) {
      final sMask = (0xFFFFFFFF << (32 - sBits)) & 0xFFFFFFFF;
      final sStart = sIp & sMask;
      final sEnd = sStart | ((~sMask) & 0xFFFFFFFF);
      isOffLink = start < sStart || end > sEnd;
    }
  }
  return ParsedCidrInfo(
    valid: true,
    prefixBits: bits,
    estimatedHosts: hosts,
    isPrivateOrLinkLocal: isPrivate,
    isOffLink: isOffLink,
  );
}

String estimateDurationText(int hosts, ScanRateProfile rate) {
  if (hosts <= 0) return '1–3 sn';
  // Worst case (silent host) per probe: ICMP + 3 TCP dials, divided by worker concurrency:
  // gentle (250+3*180)/8 ~ 99 ms, balanced (250+3*200)/16 ~ 53 ms, fast_lan (200+3*160)/32 ~ 21 ms.
  final perHostMs = switch (rate) {
    ScanRateProfile.gentle => 100,
    ScanRateProfile.balanced => 55,
    ScanRateProfile.fastLan => 22,
  };
  final loSec = ((hosts * perHostMs) / 1000.0 * 0.7).ceil().clamp(1, 36000);
  final hiSec = ((hosts * perHostMs) / 1000.0 * 1.6).ceil().clamp(loSec + 1, 72000);
  String fmt(int s) => s >= 60 ? '${(s / 60).ceil()} dk' : '$s sn';
  return '${fmt(loSec)} – ${fmt(hiSec)}';
}

Future<ScanConfigSelection?> showScanConfigDialog(
  BuildContext context, {
  String? activeSubnet,
  bool forceLargeSubnetApproval = false,
  bool forceHighRiskApproval = false,
}) {
  return showDialog<ScanConfigSelection>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ScanConfigDialog(
      activeSubnet: activeSubnet,
      forceLargeSubnetApproval: forceLargeSubnetApproval,
      forceHighRiskApproval: forceHighRiskApproval,
    ),
  );
}

class _ScanConfigDialog extends StatefulWidget {
  const _ScanConfigDialog({
    this.activeSubnet,
    this.forceLargeSubnetApproval = false,
    this.forceHighRiskApproval = false,
  });

  final String? activeSubnet;
  final bool forceLargeSubnetApproval;
  final bool forceHighRiskApproval;

  @override
  State<_ScanConfigDialog> createState() => _ScanConfigDialogState();
}

class _ScanConfigDialogState extends State<_ScanConfigDialog> {
  late ScanModeStrategy _scanMode;
  late ScanRateProfile _rateProfile;
  late final TextEditingController _cidrCtrl;
  bool _explicitApproval = false;
  bool _explicitExternal = false;
  bool _highRiskConfirmed = false;

  int get _activeBits => _cidrPrefixBits(widget.activeSubnet);
  bool get _isLargeSubnet => widget.forceLargeSubnetApproval || _activeBits < 24;

  @override
  void initState() {
    super.initState();
    _scanMode = _isLargeSubnet ? ScanModeStrategy.own24 : ScanModeStrategy.full;
    _rateProfile = _isLargeSubnet ? ScanRateProfile.gentle : ScanRateProfile.balanced;
    _cidrCtrl = TextEditingController(text: widget.activeSubnet ?? '');
  }

  @override
  void dispose() {
    _cidrCtrl.dispose();
    super.dispose();
  }

  int _estimatedHostsFor(ScanModeStrategy mode, ParsedCidrInfo customInfo) {
    final fullHosts = _activeBits >= 31 ? 1 : ((1 << (32 - _activeBits)) - 2);
    return switch (mode) {
      ScanModeStrategy.passiveOnly => 0,
      ScanModeStrategy.own24 => 254,
      ScanModeStrategy.sample => 16,
      ScanModeStrategy.full => fullHosts,
      ScanModeStrategy.customCidr => customInfo.valid ? customInfo.estimatedHosts : 0,
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final customInfo = inspectCustomIpv4Cidr(_cidrCtrl.text, widget.activeSubnet);
    final isCustom = _scanMode == ScanModeStrategy.customCidr;
    final needsLargeApproval = (_scanMode != ScanModeStrategy.passiveOnly && _isLargeSubnet) ||
        (isCustom && customInfo.valid && customInfo.prefixBits < 24);
    final needsExternalFlag = isCustom && customInfo.valid && customInfo.isExternal;
    final needsHighRisk = widget.forceHighRiskApproval ||
        (_scanMode == ScanModeStrategy.full &&
            (_activeBits <= 20 || _rateProfile == ScanRateProfile.fastLan)) ||
        (isCustom &&
            customInfo.valid &&
            (customInfo.isExternal ||
                customInfo.prefixBits <= 20 ||
                _rateProfile == ScanRateProfile.fastLan));

    final canSubmit = (!isCustom || customInfo.valid) &&
        (!needsLargeApproval || _explicitApproval) &&
        (!needsExternalFlag || _explicitExternal) &&
        (!needsHighRisk || _highRiskConfirmed);

    final modes = <(ScanModeStrategy, String, String)>[
      (
        ScanModeStrategy.passiveOnly,
        'Pasif Keşif (passive_only)',
        'Yalnızca komşu tablosu ve yerel duyurular; aktif IP süpürme yok.',
      ),
      (
        ScanModeStrategy.own24,
        'Kendi /24 Bloğum (own_24)',
        'Yalnızca bulunduğunuz /24 bloğundaki ~254 IP taranır.',
      ),
      (
        ScanModeStrategy.sample,
        'Hafif Örnekleme (sample)',
        'Pasif kayıtlar + oran-limitli en fazla 16 komşu hedef.',
      ),
      (
        ScanModeStrategy.full,
        'Kademeli Tam Alt Ağ (full)',
        'Önce pasif → kendi /24 → kalan /24 blokları sıralı taranır.',
      ),
      (
        ScanModeStrategy.customCidr,
        'Özel IPv4 CIDR (custom_cidr)',
        'Belirttiğiniz IPv4 aralığı (/16–/32) kademeli /24 bloklarla taranır.',
      ),
    ];

    return AlertDialog(
      title: const Text('Gelişmiş Tarama Seçenekleri'),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.activeSubnet != null
                    ? 'Algılanan alt ağ: ${widget.activeSubnet} (/ $_activeBits)'
                    : 'Aktif alt ağ bilgisi henüz alınmadı; varsayılan güvenli profil önerilir.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              const Text(kResponsibleUseNotice),
              const SizedBox(height: 12),
              Text('Tarama Modu', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 6),
              for (final (mode, title, desc) in modes)
                Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  color: _scanMode == mode
                      ? scheme.secondaryContainer
                      : scheme.surfaceContainerLow,
                  child: ListTile(
                    dense: true,
                    onTap: () => setState(() {
                      _scanMode = mode;
                      if (mode == ScanModeStrategy.full && _activeBits < 24) {
                        _rateProfile = ScanRateProfile.gentle;
                      }
                    }),
                    leading: Icon(
                      _scanMode == mode
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                    ),
                    title: Text(title),
                    subtitle: Text(
                      '$desc (~${_estimatedHostsFor(mode, customInfo)} host · '
                      'tahmini ${estimateDurationText(_estimatedHostsFor(mode, customInfo), _rateProfile)})',
                    ),
                  ),
                ),
              if (isCustom) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _cidrCtrl,
                  onChanged: (_) => setState(() {
                    _explicitExternal = false;
                    _highRiskConfirmed = false;
                  }),
                  decoration: InputDecoration(
                    labelText: 'Özel IPv4 CIDR aralığı (ör. 192.168.10.0/24)',
                    border: const OutlineInputBorder(),
                    isDense: true,
                    errorText: customInfo.errorText,
                    helperText: customInfo.valid
                        ? 'Tahmini host: ${customInfo.estimatedHosts} · '
                            '${customInfo.isExternal ? 'Dış / yerel-dışı aralık' : 'Yerel özel aralık'}'
                        : null,
                  ),
                ),
                if (needsExternalFlag)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _explicitExternal,
                    onChanged: (v) => setState(() => _explicitExternal = v),
                    title: const Text(
                      'Dış / yerel-dışı hedefe izin ver (explicit_external_target)',
                    ),
                    subtitle: const Text(
                      'Varsayılan kapalıdır. Yalnızca açık yetkiniz olan ağ bloklarında açın.',
                    ),
                  ),
              ],
              const SizedBox(height: 10),
              Text('Hız / Ağ Yükü Profili', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('Nazik (gentle)'),
                    selected: _rateProfile == ScanRateProfile.gentle,
                    onSelected: (_) => setState(() => _rateProfile = ScanRateProfile.gentle),
                  ),
                  ChoiceChip(
                    label: const Text('Dengeli (balanced)'),
                    selected: _rateProfile == ScanRateProfile.balanced,
                    onSelected: (_) => setState(() => _rateProfile = ScanRateProfile.balanced),
                  ),
                  ChoiceChip(
                    label: const Text('Hızlı (fast_lan)'),
                    selected: _rateProfile == ScanRateProfile.fastLan,
                    onSelected: (_) => setState(() => _rateProfile = ScanRateProfile.fastLan),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                _rateProfile == ScanRateProfile.gentle
                    ? 'Nazik profil: kurumsal, kampüs, otel ve hassas ağlar için önerilen düşük yük ayarı.'
                    : _rateProfile == ScanRateProfile.balanced
                        ? 'Dengeli profil: ev ve küçük ofis ağları için orta hız.'
                        : 'Hızlı profil: yalnızca kendi ağınızda kullanın; ek onay gerektirir.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (needsHighRisk) ...[
                const SizedBox(height: 12),
                Card(
                  color: scheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Yüksek Yük / Geniş Ağ Uyarısı',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                color: scheme.onErrorContainer,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Bu seçim switch/NAC/IDS güvenlik alarmlarını tetikleyebilir, bağlantınızı geçici olarak kısıtlayabilir ve uzun sürebilir. '
                          'İstemci izolasyonu aktifse yalnızca ağ geçidi veya izinli sunucular yanıt verir. İstediğiniz an "Taramayı Durdur" düğmesiyle kesebilirsiniz.',
                          style: TextStyle(color: scheme.onErrorContainer),
                        ),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _highRiskConfirmed,
                          onChanged: (v) => setState(() => _highRiskConfirmed = v ?? false),
                          title: Text(
                            'Yüksek yük, tahmini süre ve olası NAC/IDS riskini kabul ediyorum.',
                            style: TextStyle(color: scheme.onErrorContainer),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (needsLargeApproval) ...[
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _explicitApproval,
                  onChanged: (v) => setState(() => _explicitApproval = v ?? false),
                  title: const Text('Bu ağda tarama yetkim/iznim var.'),
                  subtitle: const Text('/24 üstü ağlarda bu açık onay zorunludur.'),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: canSubmit
              ? () {
                  final legacy = (_scanMode == ScanModeStrategy.full ||
                          _scanMode == ScanModeStrategy.customCidr)
                      ? StartScanRequestMode.full
                      : StartScanRequestMode.quick;
                  Navigator.of(context).pop(
                    ScanConfigSelection(
                      legacyMode: legacy,
                      scanMode: _scanMode,
                      rateProfile: _rateProfile,
                      explicitApproval: _explicitApproval || needsLargeApproval,
                      explicitExternalTarget: _explicitExternal,
                      highRiskConfirmed: _highRiskConfirmed,
                      targetCidr: isCustom ? _cidrCtrl.text.trim() : null,
                    ),
                  );
                }
              : null,
          child: const Text('Taramayı Başlat'),
        ),
      ],
    );
  }
}
