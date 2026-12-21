import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/application/engine_errors.dart';
import 'package:netpulse_app/features/common/enum_labels.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/generated/default_client/models/activity_progress.dart';
import 'package:netpulse_app/generated/default_client/models/camera_audit_layer.dart';
import 'package:netpulse_app/generated/default_client/models/device_status.dart';
import 'package:netpulse_app/generated/default_client/models/scan_rate_profile.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';
import 'package:netpulse_app/shared/content/network_glossary.dart';
import 'package:netpulse_app/shared/widgets/live_activity_card.dart';
import 'package:netpulse_app/shared/widgets/section_guide.dart';

class CameraAuditScreen extends ConsumerStatefulWidget {
  const CameraAuditScreen({super.key});

  @override
  ConsumerState<CameraAuditScreen> createState() => _CameraAuditScreenState();
}

class _CameraAuditScreenState extends ConsumerState<CameraAuditScreen> {
  static const Set<CameraAuditLayer> _v1SupportedLayers = {
    CameraAuditLayer.mdns,
    CameraAuditLayer.ssdp,
    CameraAuditLayer.onvif,
    CameraAuditLayer.portProbe,
    CameraAuditLayer.httpRtspBanner,
  };

  CancelToken? _cancelToken;
  Timer? _pollTimer;
  ActivityProgress? _activity;
  ScanRateProfile _rateProfile = ScanRateProfile.gentle;
  final Set<CameraAuditLayer> _selectedLayers = {
    CameraAuditLayer.mdns,
    CameraAuditLayer.ssdp,
    CameraAuditLayer.onvif,
    CameraAuditLayer.portProbe,
    CameraAuditLayer.httpRtspBanner,
  };
  bool _running = false;
  String? _statusMsg;
  String? _error;

  void _stopAudit() {
    _cancelToken?.cancel();
    unawaited(ref.read(engineControllerProvider.notifier).cancelActivity());
  }

  Future<void> _runAudit() async {
    final token = CancelToken();
    final started = DateTime.now();
    final ctrl = ref.read(engineControllerProvider.notifier);
    setState(() {
      _cancelToken = token;
      _running = true;
      _activity = null;
      _statusMsg = null;
      _error = null;
    });
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted || !_running) return;
      unawaited(
        ctrl.getActivityProgress().then((p) {
          if (mounted && _running) {
            setState(() => _activity = p);
          }
        }).catchError((_) {}),
      );
    });
    try {
      await ctrl.runCameraAudit(
        rateProfile: _rateProfile,
        layers: _selectedLayers.toList(),
        cancelToken: token,
      );
      if (mounted) {
        final elapsedMs = DateTime.now().difference(started).inMilliseconds;
        setState(
          () => _statusMsg = 'Tamamlandı (${formatElapsedDurationTr(elapsedMs)}).',
        );
      }
    } catch (err) {
      if (mounted) {
        if (token.isCancelled) {
          setState(() => _statusMsg = 'Kullanıcı tarafından durduruldu.');
        } else {
          setState(() => _error = formatUserFriendlyEngineError(err));
        }
      }
    } finally {
      _pollTimer?.cancel();
      _pollTimer = null;
      if (mounted) {
        setState(() {
          _cancelToken = null;
          _running = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _cancelToken?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(engineControllerProvider);
    final report = state.cameraAudit;
    final findings = report?.findings ?? const [];
    final scheme = Theme.of(context).colorScheme;
    final pool = state.activeNetwork != null
        ? state.activeNetworkDevices
        : state.activeDevices;
    final targetCount = pool
        .where((d) =>
            d.status == DeviceStatus.online || d.status == DeviceStatus.stale)
        .length
        .clamp(0, 64);
    final estimatedText = estimateCameraAuditDurationText(
      layerCount: _selectedLayers.length,
      rateProfile: _rateProfile,
      targetCount: targetCount,
      hasBannerLayer: _selectedLayers.contains(CameraAuditLayer.httpRtspBanner),
      hasMulticastLayers: _selectedLayers.contains(CameraAuditLayer.mdns) ||
          _selectedLayers.contains(CameraAuditLayer.ssdp) ||
          _selectedLayers.contains(CameraAuditLayer.onvif),
    );

    return ListView(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.cameraTitle,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            if (_running)
              OutlinedButton(
                onPressed: null,
                child: Text(l10n.cameraRunning),
              )
            else
              FilledButton.icon(
                onPressed:
                    state.connectionState == EngineConnectionState.connected
                        ? _runAudit
                        : null,
                icon: const Icon(Icons.security_outlined),
                label: Text(l10n.cameraRunButton),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Tahmini süre: $estimatedText',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (_running) ...[
          const SizedBox(height: 8),
          LiveActivityCard(
            progress: _activity,
            estimatedLabel: estimatedText,
            onStop: _stopAudit,
            fallbackStage: 'Kamera denetimi başlatılıyor...',
          ),
        ],
        if (_statusMsg != null && !_running) ...[
          const SizedBox(height: 6),
          Text(_statusMsg!, style: Theme.of(context).textTheme.bodySmall),
        ],
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text('Hata: $_error', style: TextStyle(color: scheme.error)),
        ],
        const SizedBox(height: 6),
        const Align(
          alignment: Alignment.centerLeft,
          child: SectionGuide(content: kGuideCamera),
        ),
        const SizedBox(height: 8),
        Card(
          child: ExpansionTile(
            title: const Text('Gelişmiş ayarlar'),
            initiallyExpanded: false,
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text('Hız profili:'),
                    ChoiceChip(
                      label: const Text('Nazik (gentle)'),
                      selected: _rateProfile == ScanRateProfile.gentle,
                      onSelected: _running
                          ? null
                          : (_) => setState(
                                () => _rateProfile = ScanRateProfile.gentle,
                              ),
                    ),
                    ChoiceChip(
                      label: const Text('Dengeli (balanced)'),
                      selected: _rateProfile == ScanRateProfile.balanced,
                      onSelected: _running
                          ? null
                          : (_) => setState(
                                () => _rateProfile = ScanRateProfile.balanced,
                              ),
                    ),
                    ChoiceChip(
                      label: const Text('Hızlı (fast_lan)'),
                      selected: _rateProfile == ScanRateProfile.fastLan,
                      onSelected: _running
                          ? null
                          : (_) => setState(
                                () => _rateProfile = ScanRateProfile.fastLan,
                              ),
                    ),
                  ],
                ),
              ),
              if (_rateProfile == ScanRateProfile.fastLan) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Uyarı: fast_lan yalnızca kendi ağınız içindir; ağ ekipmanına daha fazla yük bindirebilir.',
                    style: TextStyle(color: scheme.error),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Keşif katmanları:',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final layer in CameraAuditLayer.values)
                      FilterChip(
                        label: Text(
                          _v1SupportedLayers.contains(layer)
                              ? '${layer.toJson()} (v1.0 aktif)'
                              : '${layer.toJson()} (v1.1)',
                        ),
                        selected: _selectedLayers.contains(layer),
                        onSelected: (_running ||
                                !_v1SupportedLayers.contains(layer))
                            ? null
                            : (sel) {
                                setState(() {
                                  if (sel) {
                                    _selectedLayers.add(layer);
                                  } else if (_selectedLayers.length > 1) {
                                    _selectedLayers.remove(layer);
                                  }
                                });
                              },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Katman 1 (LAN) kapsamında mDNS, SSDP, ONVIF WS-Discovery, kamera portları (37777/34567) ve HTTP/RTSP başlık analizi aktiftir. Parola denemesi yapılmaz; HTTP gövdesi okunmaz.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'İzin verilen ağlarda (ev, ofis, konakladığınız otel odası vb.) kullanın.',
                ),
                SizedBox(height: 4),
                Text(
                  'Sınır: Misafir Wi-Fi, istemci izolasyonu (AP isolation) veya ayrı alt ağ/VLAN kullanılan ortamlarda diğer cihazlar bu taramada görünmeyebilir (0 cihaz bulundu ≠ ağ boş).',
                ),
                SizedBox(height: 4),
                Text(kOfflineCameraNotice),
              ],
            ),
          ),
        ),
        if (report?.clientIsolationDetected == true) ...[
          const SizedBox(height: 8),
          Card(
            color: scheme.tertiaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                state.activeNetworkDevices.length > 1
                    ? 'Çoklu yayın (mDNS/SSDP) yanıtı sınırlı olabilir; ağda cihazlar görünüyor ancak yayın keşfi kısıtlı olabilir (0 bulgu ≠ ağ boş).'
                    : 'İstemci izolasyonu tespit edildi. Aynı Wi-Fi ağındaki cihazlar gizlenebilir: 0 cihaz bulundu ≠ ağ boş.',
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (findings.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                l10n.cameraEmpty,
                textAlign: TextAlign.center,
              ),
            ),
          )
        else
          for (final f in findings)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            f.ip,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        Chip(label: Text(localizedRiskLevel(l10n, f.riskLevel))),
                        const SizedBox(width: 6),
                        Chip(label: Text('Katman: ${f.sourceLayer.toJson()}')),
                      ],
                    ),
                    if (f.falsePositiveWatchNote != null &&
                        f.falsePositiveWatchNote!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: scheme.tertiaryContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Yanlış pozitif uyarısı: ${f.falsePositiveWatchNote!}',
                          style: TextStyle(color: scheme.onTertiaryContainer),
                        ),
                      ),
                    ],
                    const Divider(),
                    InfoRow(label: 'MAC', value: f.mac ?? '—'),
                    InfoRow(
                      label: 'MAC kaynağı',
                      value: f.macSource?.toJson() ?? '—',
                    ),
                    InfoRow(
                      label: 'Susturma anahtarı',
                      value: f.fingerprintKey ?? '—',
                    ),
                    InfoRow(
                      label: 'Sezgisel skor',
                      value: formatHeuristicScore(f.heuristicScore),
                    ),
                    InfoRow(
                      label: 'Kalibre edilmiş güven',
                      value: formatCalibratedConfidence(f.calibratedConfidence),
                    ),
                    if (f.evidence.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      const Text('Kanıtlar:'),
                      for (final ev in f.evidence)
                        Text('• ${ev.code}: ${ev.detail}'),
                    ],
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
