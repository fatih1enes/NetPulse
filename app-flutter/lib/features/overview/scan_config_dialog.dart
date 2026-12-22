import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/generated/default_client/models/scan_mode_strategy.dart';
import 'package:netpulse_app/generated/default_client/models/scan_rate_profile.dart';
import 'package:netpulse_app/generated/default_client/models/start_scan_request_mode.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';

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
ParsedCidrInfo inspectCustomIpv4Cidr(
  String raw,
  String? activeSubnet, {
  bool english = false,
}) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return ParsedCidrInfo(
      valid: false,
      errorText: english
          ? 'Enter an IPv4 CIDR range (e.g. 192.168.10.0/24).'
          : 'Bir IPv4 CIDR aralığı girin (ör. 192.168.10.0/24).',
    );
  }
  if (trimmed.contains(':')) {
    return ParsedCidrInfo(
      valid: false,
      errorText: english
          ? 'Blind IPv6 /64 sweeps are prohibited; enter an IPv4 CIDR range.'
          : 'IPv6 /64 kör süpürme yasaktır; yalnızca IPv4 CIDR girin.',
    );
  }
  final parts = trimmed.split('/');
  if (parts.length != 2) {
    return ParsedCidrInfo(
      valid: false,
      errorText: english
          ? 'Valid format: A.B.C.D/mask (e.g. 192.168.1.0/24).'
          : 'Geçerli biçim: A.B.C.D/maske (ör. 192.168.1.0/24).',
    );
  }
  final ip = _ipv4ToInt(parts[0]);
  final bits = int.tryParse(parts[1]);
  if (ip == null || bits == null || bits < 0 || bits > 32) {
    return ParsedCidrInfo(
      valid: false,
      errorText: english
          ? 'Invalid IPv4 address or prefix length.'
          : 'Geçersiz IPv4 adresi veya önek uzunluğu.',
    );
  }
  if (bits < 16) {
    return ParsedCidrInfo(
      valid: false,
      errorText: english
          ? 'Ranges larger than /16 (65,534+ hosts) are rejected for safety.'
          : '/16 üstü (65.534+ host) bloklar güvenlik nedeniyle reddedilir.',
    );
  }
  final mask = (0xFFFFFFFF << (32 - bits)) & 0xFFFFFFFF;
  final start = ip & mask;
  final end = start | ((~mask) & 0xFFFFFFFF);
  if (_inRange(start, '127.0.0.0', 8) || _inRange(end, '127.0.0.0', 8)) {
    return ParsedCidrInfo(
      valid: false,
      errorText: english
          ? 'Loopback range (127.0.0.0/8) cannot be scanned.'
          : 'Loopback (127.0.0.0/8) aralığı taranamaz.',
    );
  }
  if (_inRange(start, '224.0.0.0', 4) || _inRange(end, '224.0.0.0', 4)) {
    return ParsedCidrInfo(
      valid: false,
      errorText: english
          ? 'Multicast range (224.0.0.0/4) cannot be scanned.'
          : 'Multicast (224.0.0.0/4) aralığı taranamaz.',
    );
  }
  if (_inRange(start, '0.0.0.0', 8)) {
    return ParsedCidrInfo(
      valid: false,
      errorText: english
          ? 'Unspecified range (0.0.0.0/8) cannot be scanned.'
          : 'Belirsiz (0.0.0.0/8) aralık taranamaz.',
    );
  }
  if (_inRange(start, '240.0.0.0', 4) || end == 0xFFFFFFFF) {
    return ParsedCidrInfo(
      valid: false,
      errorText: english
          ? 'Reserved / limited broadcast (255.255.255.255) cannot be scanned.'
          : 'Rezerve / sınırlı yayın (255.255.255.255) aralığı taranamaz.',
    );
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

String estimateDurationText(
  int hosts,
  ScanRateProfile rate, {
  bool english = false,
}) {
  final secUnit = english ? 's' : 'sn';
  final minUnit = english ? 'min' : 'dk';
  if (hosts <= 0) return '1–3 $secUnit';
  // Worst case (silent host) per probe: ICMP + 3 TCP dials, divided by worker concurrency:
  // gentle (250+3*180)/8 ~ 99 ms, balanced (250+3*200)/16 ~ 53 ms, fast_lan (200+3*160)/32 ~ 21 ms.
  final perHostMs = switch (rate) {
    ScanRateProfile.gentle => 100,
    ScanRateProfile.balanced => 55,
    ScanRateProfile.fastLan => 22,
  };
  final loSec = ((hosts * perHostMs) / 1000.0 * 0.7).ceil().clamp(1, 36000);
  final hiSec = ((hosts * perHostMs) / 1000.0 * 1.6).ceil().clamp(loSec + 1, 72000);
  String fmt(int s) => s >= 60 ? '${(s / 60).ceil()} $minUnit' : '$s $secUnit';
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
    final l10n = AppLocalizations.of(context);
    final isEn = l10n.localeName.startsWith('en');
    final scheme = Theme.of(context).colorScheme;
    final customInfo = inspectCustomIpv4Cidr(
      _cidrCtrl.text,
      widget.activeSubnet,
      english: isEn,
    );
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

    final canSubmit =
        (!isCustom || customInfo.valid) && (!needsExternalFlag || _explicitExternal);

    final modes = <(ScanModeStrategy, String, String)>[
      (
        ScanModeStrategy.passiveOnly,
        l10n.scanDialogModePassiveTitle,
        l10n.scanDialogModePassiveDesc,
      ),
      (
        ScanModeStrategy.own24,
        l10n.scanDialogModeOwn24Title,
        l10n.scanDialogModeOwn24Desc,
      ),
      (
        ScanModeStrategy.sample,
        l10n.scanDialogModeSampleTitle,
        l10n.scanDialogModeSampleDesc,
      ),
      (
        ScanModeStrategy.full,
        l10n.scanDialogModeFullTitle,
        l10n.scanDialogModeFullDesc,
      ),
      (
        ScanModeStrategy.customCidr,
        l10n.scanDialogModeCustomTitle,
        l10n.scanDialogModeCustomDesc,
      ),
    ];

    return AlertDialog(
      title: Text(l10n.scanDialogTitle),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.activeSubnet != null
                    ? l10n.scanDialogDetectedSubnet(widget.activeSubnet!, _activeBits)
                    : l10n.scanDialogNoSubnet,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              Text(l10n.responsibleUseNotice),
              const SizedBox(height: 12),
              Text(l10n.scanDialogModeHeading, style: Theme.of(context).textTheme.titleSmall),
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
                      l10n.scanDialogModeSubtitle(
                        desc,
                        _estimatedHostsFor(mode, customInfo),
                        estimateDurationText(
                          _estimatedHostsFor(mode, customInfo),
                          _rateProfile,
                          english: isEn,
                        ),
                      ),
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
                    labelText: l10n.scanDialogCustomCidrLabel,
                    border: const OutlineInputBorder(),
                    isDense: true,
                    errorText: customInfo.errorText,
                    helperText: customInfo.valid
                        ? l10n.scanDialogCustomCidrHelper(
                            customInfo.estimatedHosts,
                            customInfo.isExternal
                                ? l10n.scanDialogScopeExternal
                                : l10n.scanDialogScopePrivate,
                          )
                        : null,
                  ),
                ),
                if (needsExternalFlag)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _explicitExternal,
                    onChanged: (v) => setState(() => _explicitExternal = v),
                    title: Text(l10n.scanDialogAllowExternalTitle),
                    subtitle: Text(l10n.scanDialogAllowExternalSub),
                  ),
              ],
              const SizedBox(height: 10),
              Text(l10n.scanDialogRateHeading, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: Text('${l10n.rateGentle} (gentle)'),
                    selected: _rateProfile == ScanRateProfile.gentle,
                    onSelected: (_) => setState(() => _rateProfile = ScanRateProfile.gentle),
                  ),
                  ChoiceChip(
                    label: Text('${l10n.rateBalanced} (balanced)'),
                    selected: _rateProfile == ScanRateProfile.balanced,
                    onSelected: (_) => setState(() => _rateProfile = ScanRateProfile.balanced),
                  ),
                  ChoiceChip(
                    label: Text('${l10n.rateFastLan} (fast_lan)'),
                    selected: _rateProfile == ScanRateProfile.fastLan,
                    onSelected: (_) => setState(() => _rateProfile = ScanRateProfile.fastLan),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                _rateProfile == ScanRateProfile.gentle
                    ? l10n.scanDialogRateGentleDesc
                    : _rateProfile == ScanRateProfile.balanced
                        ? l10n.scanDialogRateBalancedDesc
                        : l10n.scanDialogRateFastDesc,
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
                          l10n.scanDialogHighRiskTitle,
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                color: scheme.onErrorContainer,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.scanDialogHighRiskBody,
                          style: TextStyle(color: scheme.onErrorContainer),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: canSubmit
              ? () async {
                  var approved = false;
                  var riskOk = _highRiskConfirmed;
                  if (needsLargeApproval && !approved) {
                    final subnetLabel = isCustom
                        ? _cidrCtrl.text.trim()
                        : (widget.activeSubnet ?? '');
                    final ok = await showDialog<bool>(
                      context: context,
                      barrierDismissible: false,
                      builder: (ctx) => AlertDialog(
                        icon: Icon(
                          Icons.verified_user_outlined,
                          color: scheme.primary,
                          size: 32,
                        ),
                        title: Text(l10n.scanAuthDialogTitle),
                        content: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 440),
                          child: Text(
                            subnetLabel.isNotEmpty
                                ? l10n.scanAuthDialogBody(subnetLabel)
                                : l10n.scanAuthDialogBodyGeneric,
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(false),
                            child: Text(l10n.cancel),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.of(ctx).pop(true),
                            child: Text(l10n.scanAuthConfirmButton),
                          ),
                        ],
                      ),
                    );
                    if (ok != true || !context.mounted) return;
                    approved = true;
                  }
                  if (needsHighRisk && !riskOk) {
                    final ok = await showDialog<bool>(
                      context: context,
                      barrierDismissible: false,
                      builder: (ctx) => AlertDialog(
                        icon: Icon(
                          Icons.warning_amber_rounded,
                          color: scheme.error,
                          size: 32,
                        ),
                        title: Text(l10n.scanDialogHighRiskTitle),
                        content: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 440),
                          child: Text(l10n.scanDialogHighRiskBody),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(false),
                            child: Text(l10n.cancel),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.of(ctx).pop(true),
                            child: Text(l10n.scanHighRiskDialogConfirmButton),
                          ),
                        ],
                      ),
                    );
                    if (ok != true || !context.mounted) return;
                    riskOk = true;
                  }
                  final legacy = (_scanMode == ScanModeStrategy.full ||
                          _scanMode == ScanModeStrategy.customCidr)
                      ? StartScanRequestMode.full
                      : StartScanRequestMode.quick;
                  Navigator.of(context).pop(
                    ScanConfigSelection(
                      legacyMode: legacy,
                      scanMode: _scanMode,
                      rateProfile: _rateProfile,
                      explicitApproval: approved,
                      explicitExternalTarget: _explicitExternal,
                      highRiskConfirmed: riskOk,
                      targetCidr: isCustom ? _cidrCtrl.text.trim() : null,
                    ),
                  );
                }
              : null,
          child: Text(l10n.scanDialogStartButton),
        ),
      ],
    );
  }
}
