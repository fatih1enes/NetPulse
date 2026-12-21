import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_errors.dart';
import 'package:netpulse_app/generated/default_client/models/activity_progress.dart';
import 'package:netpulse_app/generated/default_client/models/scan_rate_profile.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';

String formatElapsedDuration(int ms, {bool english = false}) {
  final unit = english ? 's' : 'sn';
  if (ms < 100) return '<0.1 $unit';
  return '${(ms / 1000.0).toStringAsFixed(1)} $unit';
}

String formatElapsedDurationTr(int ms) => formatElapsedDuration(ms);

String formatDurationRangeTr(int minMs, int maxMs, {bool english = false}) {
  final secUnit = english ? 's' : 'sn';
  final minUnit = english ? 'min' : 'dk';
  final lo = (minMs / 1000.0).clamp(0.5, 36000.0);
  final hi = (maxMs / 1000.0).clamp(lo, 72000.0);
  String fmt(double s) {
    if (s >= 60) {
      return '${(s / 60).ceil()} $minUnit';
    }
    if (s < 10 && (s - s.roundToDouble()).abs() > 0.1) {
      return '${s.toStringAsFixed(1)} $secUnit';
    }
    return '${s.round()} $secUnit';
  }

  final loTxt = fmt(lo);
  final hiTxt = fmt(hi);
  if (loTxt == hiTxt) return '~$loTxt';
  return '~$loTxt–$hiTxt';
}

String _activityStageLabel(AppLocalizations l10n, String stage) {
  return switch (stage) {
    'idle' => l10n.stageIdle,
    'probing' => l10n.stageProbing,
    'tracing' => l10n.stageTracing,
    'resolving' => l10n.stageResolving,
    'dnssec' => l10n.stageDnssec,
    'scanning' => l10n.stageScanning,
    'preparing' => l10n.stagePreparing,
    'auditing' => l10n.stageAuditing,
    'mdns' => l10n.stageMdns,
    'ssdp' => l10n.stageSsdp,
    'onvif' => l10n.stageOnvif,
    'port_probe' => l10n.stagePortProbe,
    'http_rtsp_banner' => l10n.stageHttpRtsp,
    'completed' => l10n.stageCompleted,
    'cancelled' => l10n.stageCancelled,
    'failed' => l10n.stageFailed,
    _ => stage,
  };
}

String estimatePingDurationText({
  required int count,
  required int intervalMs,
  required int timeoutMs,
  bool english = false,
}) {
  final c = count.clamp(1, 50);
  final iv = intervalMs.clamp(100, 5000);
  final to = timeoutMs.clamp(100, 5000);
  final minMs = (c - 1) * iv + c * 15;
  final maxMs = (c - 1) * iv + c * to;
  return formatDurationRangeTr(minMs, maxMs, english: english);
}

String estimateTracerouteDurationText({
  required int maxHops,
  required int timeoutMs,
  bool english = false,
}) {
  final h = maxHops.clamp(1, 30);
  final to = timeoutMs.clamp(100, 5000);
  final minMs = 500;
  final maxMs = h * to;
  final suffix = english ? '(upper bound)' : '(üst sınır)';
  return '${formatDurationRangeTr(minMs, maxMs, english: english)} $suffix';
}

String estimateDnsDurationText({
  required int resolverCount,
  required bool checkDnssec,
  bool english = false,
}) {
  final steps = resolverCount.clamp(1, 10) + (checkDnssec ? 2 : 0);
  final minMs = steps * 80;
  final maxMs = steps * 1500;
  return formatDurationRangeTr(minMs, maxMs, english: english);
}

String estimatePortScanDurationText({
  required int portCount,
  required ScanRateProfile rateProfile,
  required int timeoutMs,
  bool english = false,
}) {
  final p = portCount.clamp(1, 65535);
  final conc = switch (rateProfile) {
    ScanRateProfile.gentle => 8,
    ScanRateProfile.balanced => 16,
    ScanRateProfile.fastLan => 32,
  };
  final to = timeoutMs.clamp(50, 5000);
  final minMs = ((p * 20) / conc).round().clamp(500, 360000);
  final maxMs = ((p * to) / conc).round() + 500;
  return formatDurationRangeTr(minMs, maxMs, english: english);
}

String estimateCameraAuditDurationText({
  required int layerCount,
  required ScanRateProfile rateProfile,
  int targetCount = 0,
  bool hasBannerLayer = true,
  bool hasMulticastLayers = true,
  bool english = false,
}) {
  final targets = targetCount.clamp(0, 64);
  if (targets == 0) {
    final l = layerCount.clamp(1, 5);
    return formatDurationRangeTr(l * 200, l * 600, english: english);
  }
  final workers = switch (rateProfile) {
    ScanRateProfile.gentle => 6,
    ScanRateProfile.balanced => 10,
    ScanRateProfile.fastLan => 18,
  };
  final perPortMs = switch (rateProfile) {
    ScanRateProfile.gentle => 450,
    ScanRateProfile.balanced => 400,
    ScanRateProfile.fastLan => 350,
  };
  final portsPerTarget = hasBannerLayer ? 6 : 0;
  final multicastMs = hasMulticastLayers ? 500 : 0;
  final minMs = (multicastMs + ((targets * portsPerTarget * 60) / workers).round())
      .clamp(500, 120000);
  final maxMs =
      (multicastMs + ((targets * portsPerTarget * perPortMs) / workers).round() + 1000)
          .clamp(minMs + 1000, 180000);
  return formatDurationRangeTr(minMs, maxMs, english: english);
}

class LiveActivityCard extends StatelessWidget {
  const LiveActivityCard({
    super.key,
    required this.progress,
    required this.estimatedLabel,
    required this.onStop,
    this.fallbackStage,
  });

  final ActivityProgress? progress;
  final String estimatedLabel;
  final VoidCallback onStop;
  final String? fallbackStage;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isEn = Localizations.localeOf(context).languageCode == 'en';
    final p = progress;
    final total = p?.total ?? 0;
    final completed = p?.completed ?? 0;
    final ratio = total > 0 ? (completed / total).clamp(0.0, 1.0).toDouble() : null;
    final elapsedSec = formatElapsedDuration(p?.elapsedMs ?? 0, english: isEn);
    final stageText = p != null
        ? _activityStageLabel(l10n, p.stage)
        : (fallbackStage ?? l10n.liveRunningFallback);
    final items = p?.liveItems ?? const <String>[];
    final shownItems = items.length > 5 ? items.sublist(items.length - 5) : items;

    return Card(
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    stageText,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: onStop,
                  icon: const Icon(Icons.stop_circle_outlined, size: 18),
                  label: Text(l10n.liveStop),
                ),
              ],
            ),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: ratio,
              backgroundColor: scheme.surfaceContainerHighest,
              minHeight: 6,
            ),
            const SizedBox(height: 6),
            Text(
              '${total > 0 ? '$completed/$total · ' : ''}'
              '${l10n.liveElapsedLabel}: $elapsedSec · ${l10n.liveEstimatedLabel}: $estimatedLabel'
              '${p != null && p.found > 0 ? ' · ${l10n.liveFoundLabel}: ${p.found}' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (shownItems.isNotEmpty) ...[
              const SizedBox(height: 6),
              for (final line in shownItems)
                Text(
                  '• ${localizeEngineMessage(line, english: isEn)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ],
        ),
      ),
    );
  }
}
