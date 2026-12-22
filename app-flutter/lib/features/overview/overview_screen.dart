import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/application/engine_errors.dart';
import 'package:netpulse_app/features/common/enum_labels.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/features/devices/device_utils.dart';
import 'package:netpulse_app/features/overview/scan_config_dialog.dart';
import 'package:netpulse_app/generated/default_client/models/device_status.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile_identity_confidence.dart';
import 'package:netpulse_app/generated/default_client/models/scan_mode_strategy.dart';
import 'package:netpulse_app/generated/default_client/models/scan_progress.dart';
import 'package:netpulse_app/generated/default_client/models/scan_progress_stage.dart';
import 'package:netpulse_app/generated/default_client/models/scan_rate_profile.dart';
import 'package:netpulse_app/generated/default_client/models/start_scan_request_mode.dart';
import 'package:netpulse_app/generated/default_client/models/trust_state.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';
import 'package:netpulse_app/shared/content/network_glossary.dart';
import 'package:netpulse_app/shared/widgets/section_guide.dart';

String _stageLabel(AppLocalizations l10n, ScanProgressStage stage) {
  return switch (stage) {
    ScanProgressStage.idle => l10n.scanStageIdle,
    ScanProgressStage.stage1Passive => l10n.scanStage1,
    ScanProgressStage.stage2Own24 => l10n.scanStage2,
    ScanProgressStage.stage3RemainingBlocks => l10n.scanStage3,
    ScanProgressStage.completed => l10n.scanStageCompleted,
    ScanProgressStage.cancelled => l10n.scanStageCancelled,
    ScanProgressStage.failed => l10n.scanStageFailed,
  };
}

/// Determinate ratio (0..1) once the total is known; null (indeterminate) otherwise.
double? _progressValue(ScanProgress? p) {
  if (p == null || p.hostsTotalEstimate <= 0) return null;
  return (p.hostsProcessed / p.hostsTotalEstimate).clamp(0.0, 1.0).toDouble();
}

class OverviewScreen extends ConsumerWidget {
  const OverviewScreen({super.key});

  Future<bool> _confirmScanAuthorization(
    BuildContext context, {
    String? activeSubnet,
    bool highRisk = false,
  }) async {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        icon: Icon(
          highRisk ? Icons.warning_amber_rounded : Icons.verified_user_outlined,
          color: highRisk ? scheme.error : scheme.primary,
          size: 32,
        ),
        title: Text(
          highRisk ? l10n.scanDialogHighRiskTitle : l10n.scanAuthDialogTitle,
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Text(
            highRisk
                ? l10n.scanDialogHighRiskBody
                : (activeSubnet != null && activeSubnet.trim().isNotEmpty
                    ? l10n.scanAuthDialogBody(activeSubnet.trim())
                    : l10n.scanAuthDialogBodyGeneric),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(
              highRisk
                  ? l10n.scanHighRiskDialogConfirmButton
                  : l10n.scanAuthConfirmButton,
            ),
          ),
        ],
      ),
    );
    return accepted == true;
  }

  Future<void> _runQuickScan(
    BuildContext context,
    WidgetRef ref, {
    String? activeSubnet,
    bool explicitApproval = false,
    bool highRiskConfirmed = false,
  }) async {
    final ctrl = ref.read(engineControllerProvider.notifier);
    try {
      await ctrl.startScan(
        mode: StartScanRequestMode.quick,
        scanMode: ScanModeStrategy.own24,
        rateProfile: ScanRateProfile.gentle,
        explicitApproval: explicitApproval,
        highRiskConfirmed: highRiskConfirmed,
      );
    } on ScanApprovalRequiredException {
      if (!context.mounted) return;
      final ok = await _confirmScanAuthorization(
        context,
        activeSubnet: activeSubnet,
      );
      if (!ok || !context.mounted) return;
      await _runQuickScan(
        context,
        ref,
        activeSubnet: activeSubnet,
        explicitApproval: true,
        highRiskConfirmed: highRiskConfirmed,
      );
    } on ScanHighRiskConfirmationRequiredException {
      if (!context.mounted) return;
      final ok = await _confirmScanAuthorization(
        context,
        activeSubnet: activeSubnet,
        highRisk: true,
      );
      if (!ok || !context.mounted) return;
      await _runQuickScan(
        context,
        ref,
        activeSubnet: activeSubnet,
        explicitApproval: true,
        highRiskConfirmed: true,
      );
    } on ScanCancelledException {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).scanCancelledSnack),
        ),
      );
    } catch (err) {
      if (!context.mounted) return;
      final isEn = AppLocalizations.of(context).localeName.startsWith('en');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatUserFriendlyEngineError(err, english: isEn))),
      );
    }
  }

  Future<void> _openAndRunScan(
    BuildContext context,
    WidgetRef ref, {
    String? activeSubnet,
    bool forceLargeSubnetApproval = false,
    bool forceHighRiskApproval = false,
  }) async {
    final selection = await showScanConfigDialog(
      context,
      activeSubnet: activeSubnet,
      forceLargeSubnetApproval: forceLargeSubnetApproval,
      forceHighRiskApproval: forceHighRiskApproval,
    );
    if (selection == null || !context.mounted) return;

    await _startSelectedScan(context, ref, selection, activeSubnet: activeSubnet);
  }

  Future<void> _startSelectedScan(
    BuildContext context,
    WidgetRef ref,
    ScanConfigSelection selection, {
    String? activeSubnet,
  }) async {
    final ctrl = ref.read(engineControllerProvider.notifier);
    try {
      await ctrl.startScan(
        mode: selection.legacyMode,
        scanMode: selection.scanMode,
        rateProfile: selection.rateProfile,
        targetCidr: selection.targetCidr,
        explicitApproval: selection.explicitApproval,
        explicitExternalTarget: selection.explicitExternalTarget,
        highRiskConfirmed: selection.highRiskConfirmed,
      );
    } on ScanApprovalRequiredException {
      if (!context.mounted) return;
      final ok = await _confirmScanAuthorization(
        context,
        activeSubnet: selection.targetCidr ?? activeSubnet,
      );
      if (!ok || !context.mounted) return;
      await _startSelectedScan(
        context,
        ref,
        ScanConfigSelection(
          legacyMode: selection.legacyMode,
          scanMode: selection.scanMode,
          rateProfile: selection.rateProfile,
          explicitApproval: true,
          explicitExternalTarget: selection.explicitExternalTarget,
          highRiskConfirmed: selection.highRiskConfirmed,
          targetCidr: selection.targetCidr,
        ),
        activeSubnet: activeSubnet,
      );
    } on ScanHighRiskConfirmationRequiredException {
      if (!context.mounted) return;
      final ok = await _confirmScanAuthorization(
        context,
        activeSubnet: selection.targetCidr ?? activeSubnet,
        highRisk: true,
      );
      if (!ok || !context.mounted) return;
      await _startSelectedScan(
        context,
        ref,
        ScanConfigSelection(
          legacyMode: selection.legacyMode,
          scanMode: selection.scanMode,
          rateProfile: selection.rateProfile,
          explicitApproval: true,
          explicitExternalTarget: selection.explicitExternalTarget,
          highRiskConfirmed: true,
          targetCidr: selection.targetCidr,
        ),
        activeSubnet: activeSubnet,
      );
    } on ScanCancelledException {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).scanCancelledSnack),
        ),
      );
    } catch (err) {
      if (!context.mounted) return;
      final isEn = AppLocalizations.of(context).localeName.startsWith('en');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatUserFriendlyEngineError(err, english: isEn))),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isEn = l10n.localeName.startsWith('en');
    final loc = ref.watch(engineLocationProvider);
    final state = ref.watch(engineControllerProvider);
    final ctrl = ref.read(engineControllerProvider.notifier);
    final isConnected = state.connectionState == EngineConnectionState.connected;
    final currentNetId = state.health?.currentNetworkId;
    NetworkProfile? activeNet;
    if (currentNetId != null) {
      for (final n in state.networks) {
        if (n.networkId == currentNetId) {
          activeNet = n;
          break;
        }
      }
    }
    final showingHistoricalOnly =
        isConnected && state.networks.isNotEmpty && activeNet == null;
    final cameraFindingsCount = state.cameraAudit?.findings.length ?? 0;

    return ListView(
      children: [
        Text(l10n.overviewTitle, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 6),
        const SectionGuide(content: kGuideOverview),
        const SizedBox(height: 12),
        if (!loc.found)
          Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.overviewEngineMissingTitle,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onErrorContainer,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    loc.errorMessage != null
                        ? localizeEngineMessage(loc.errorMessage!, english: isEn)
                        : l10n.overviewEngineNotFoundFallback,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                  if (loc.searchedPaths.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      l10n.overviewSearchedPaths(loc.searchedPaths.join(', ')),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onErrorContainer,
                          ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.overviewEngineControls,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(l10n.responsibleUseNotice),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: loc.found &&
                              (state.connectionState ==
                                      EngineConnectionState.disconnected ||
                                  state.connectionState ==
                                      EngineConnectionState.error)
                          ? () => ctrl
                              .startSidecar(executablePath: loc.path!)
                              .catchError((Object _) {})
                          : null,
                      icon: const Icon(Icons.play_arrow),
                      label: Text(
                        state.connectionState == EngineConnectionState.error
                            ? l10n.overviewRestartEngine
                            : l10n.overviewStartEngine,
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: state.connectionState !=
                              EngineConnectionState.disconnected
                          ? () => ctrl.stop()
                          : null,
                      icon: const Icon(Icons.stop),
                      label: Text(l10n.overviewStopEngine),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: isConnected && !state.isScanning
                          ? () => _runQuickScan(
                                context,
                                ref,
                                activeSubnet: activeNet?.subnet,
                              )
                          : null,
                      icon: const Icon(Icons.radar),
                      label: Text(l10n.overviewQuickScan),
                    ),
                    OutlinedButton.icon(
                      onPressed: isConnected && !state.isScanning
                          ? () => _openAndRunScan(
                                context,
                                ref,
                                activeSubnet: activeNet?.subnet,
                              )
                          : null,
                      icon: const Icon(Icons.tune),
                      label: Text(l10n.overviewAdvancedScan),
                    ),
                    if (state.isScanning)
                      FilledButton.icon(
                        onPressed: ctrl.cancelScan,
                        icon: const Icon(Icons.stop_circle_outlined),
                        label: Text(l10n.overviewCancelScan),
                      ),
                  ],
                ),
                if (state.connectionState == EngineConnectionState.starting) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 8),
                      Text(l10n.overviewEngineStarting),
                    ],
                  ),
                ],
                if (state.isScanning) ...[
                  const SizedBox(height: 12),
                  Card(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            state.scanProgress != null
                                ? _stageLabel(l10n, state.scanProgress!.stage)
                                : l10n.scanStarting,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 6),
                          LinearProgressIndicator(
                            value: _progressValue(state.scanProgress),
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            minHeight: 6,
                          ),
                          if (state.scanProgress != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              l10n.overviewProgressLine(
                                state.scanProgress!.blocksCompleted,
                                state.scanProgress!.blocksTotal,
                                state.scanProgress!.hostsProcessed,
                                state.scanProgress!.hostsTotalEstimate,
                                state.scanProgress!.hostsFound,
                                localizedRateProfile(l10n, state.scanProgress!.rateProfile),
                                '${(state.scanProgress!.elapsedMs / 1000.0).toStringAsFixed(1)} ${isEn ? 's' : 'sn'}',
                              ),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
                if (state.scanNote != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n.overviewLastStatus(
                      localizeEngineMessage(state.scanNote!, english: isEn),
                    ),
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
                if (state.lastError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n.overviewLastStatus(
                      formatUserFriendlyEngineError(state.lastError!, english: isEn),
                    ),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Builder(
          builder: (context) {
            final pool = activeNet != null
                ? state.activeNetworkDevices
                : state.activeDevices;
            if (pool.isEmpty) return const SizedBox.shrink();
            var onlineCnt = 0;
            var knownCnt = 0;
            var privateCnt = 0;
            for (final d in pool) {
              if (d.status == DeviceStatus.online) onlineCnt++;
              if (d.trustState == TrustState.known) knownCnt++;
              final mac =
                  d.addresses.isNotEmpty ? d.addresses.first.mac : null;
              if (isPrivateAddressDevice(
                d,
                isLocallyAdministeredOrMulticastMac(mac),
              )) {
                privateCnt++;
              }
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                l10n.overviewSimpleSummary(
                  pool.length,
                  onlineCnt,
                  knownCnt,
                  privateCnt,
                ),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
              ),
            );
          },
        ),
        if (showingHistoricalOnly)
          Card(
            color: Theme.of(context).colorScheme.tertiaryContainer,
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(
                    Icons.history_outlined,
                    color: Theme.of(context).colorScheme.onTertiaryContainer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l10n.overviewHistoricalOnlyBanner,
                      style: TextStyle(
                        color:
                            Theme.of(context).colorScheme.onTertiaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _MetricCard(
              title: activeNet != null
                  ? l10n.overviewMetricActiveThisNet
                  : l10n.overviewMetricActiveAllNets,
              value: activeNet != null
                  ? '${state.activeNetworkDevices.length}'
                  : '${state.activeDevices.length}',
              icon: Icons.devices_outlined,
            ),
            _MetricCard(
              title: l10n.overviewMetricNetworks,
              value: '${state.networks.length}',
              icon: Icons.router_outlined,
            ),
            _MetricCard(
              title: l10n.overviewMetricEvents,
              value: '${state.events.length}',
              icon: Icons.notifications_outlined,
            ),
            _MetricCard(
              title: l10n.overviewMetricCameraFindings,
              value: '$cameraFindingsCount',
              icon: Icons.videocam_outlined,
            ),
            _MetricCard(
              title: l10n.overviewMetricIdentityConfidence,
              value: activeNet == null
                  ? '—'
                  : (activeNet.identityConfidence ==
                          NetworkProfileIdentityConfidence.high
                      ? l10n.identityConfidenceHigh
                      : l10n.identityConfidenceLow),
              icon: Icons.verified_user_outlined,
            ),
          ],
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.value,
    required this.icon,
  });

  final String title;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 210,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(icon),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.labelMedium),
                    Text(
                      value,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
