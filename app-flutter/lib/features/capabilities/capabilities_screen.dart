import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/application/engine_errors.dart';
import 'package:netpulse_app/core/app_preferences.dart';
import 'package:netpulse_app/core/export_writer.dart';
import 'package:netpulse_app/features/common/enum_labels.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/generated/default_client/models/cleanup_stale_devices_report.dart';
import 'package:netpulse_app/generated/default_client/models/purge_preview.dart';
import 'package:netpulse_app/generated/default_client/models/purge_report.dart';
import 'package:netpulse_app/generated/default_client/models/reset_storage_report.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';
import 'package:netpulse_app/shared/content/network_glossary.dart';
import 'package:netpulse_app/shared/widgets/glossary_dialog.dart';
import 'package:netpulse_app/shared/widgets/section_guide.dart';

class CapabilitiesScreen extends ConsumerStatefulWidget {
  const CapabilitiesScreen({super.key});

  @override
  ConsumerState<CapabilitiesScreen> createState() => _CapabilitiesScreenState();
}

class _CapabilitiesScreenState extends ConsumerState<CapabilitiesScreen> {
  String? _exportedJson;
  String? _savedPath;
  PurgeReport? _lastPurgeReport;
  CleanupStaleDevicesReport? _lastStaleReport;
  ResetStorageReport? _lastResetReport;
  String? _kvkkError;
  bool _busy = false;

  Future<void> _exportData() async {
    setState(() {
      _busy = true;
      _kvkkError = null;
      _savedPath = null;
    });
    try {
      final jsonStr =
          await ref.read(engineControllerProvider.notifier).exportStorage();
      if (mounted) {
        setState(() => _exportedJson = jsonStr);
      }
    } catch (err) {
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        final isEn = l10n.localeName.startsWith('en');
        setState(() => _kvkkError = l10n.settingsExportError(
              formatUserFriendlyEngineError(err, english: isEn),
            ));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveExportLocally(String jsonStr) async {
    try {
      final path = await writeLocalExportFile(
        prefix: 'netpulse-export',
        extension: 'json',
        contents: jsonStr,
      );
      if (mounted) {
        setState(() => _savedPath = path);
      }
    } catch (err) {
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        final isEn = l10n.localeName.startsWith('en');
        setState(() => _kvkkError = l10n.settingsSaveError(
              formatUserFriendlyEngineError(err, english: isEn),
            ));
      }
    }
  }

  Future<void> _confirmAndPurge({int? standardDays}) async {
    PurgePreview? preview;
    try {
      preview = await ref
          .read(engineControllerProvider.notifier)
          .previewPurgeStorage(standardDays: standardDays);
    } catch (_) {
      preview = null;
    }
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final previewBlock = preview == null
        ? ''
        : l10n.settingsPurgePreviewBlock(
            preview.expiredEvents,
            preview.expiredObservations,
            preview.expiredScanRuns,
            preview.expiredCameraFindings,
            preview.expiredRandomDevices,
          );
    final bodyDays = standardDays ?? 30;
    final first = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.settingsPurgeStep1Title),
        content: Text('${l10n.settingsPurgeBody(bodyDays)}$previewBlock'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.settingsPurgeContinue),
          ),
        ],
      ),
    );
    if (first != true || !mounted) return;

    final second = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.settingsPurgeStep2Title),
        content: Text(l10n.settingsPurgeIrreversible),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.settingsPurgeConfirm),
          ),
        ],
      ),
    );
    if (second != true || !mounted) return;

    setState(() {
      _busy = true;
      _kvkkError = null;
    });
    try {
      final rep = await ref
          .read(engineControllerProvider.notifier)
          .purgeStorage(
            confirm: true,
            deleteBackups: false,
            standardDays: standardDays,
          );
      if (mounted) {
        setState(() => _lastPurgeReport = rep);
      }
    } catch (err) {
      if (mounted) {
        final isEn = l10n.localeName.startsWith('en');
        setState(() => _kvkkError = l10n.settingsPurgeError(
              formatUserFriendlyEngineError(err, english: isEn),
            ));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmAndCleanupStale(AppLocalizations l10n) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.dataCleanupStaleTitle),
        content: Text(l10n.dataCleanupStaleBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.dataCleanupConfirmAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _kvkkError = null;
    });
    try {
      final rep = await ref
          .read(engineControllerProvider.notifier)
          .cleanupStaleDevices(confirm: true);
      if (mounted) {
        setState(() => _lastStaleReport = rep);
      }
    } catch (err) {
      if (mounted) {
        final isEn = l10n.localeName.startsWith('en');
        setState(() => _kvkkError = formatUserFriendlyEngineError(err, english: isEn));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmAndResetAll(AppLocalizations l10n) async {
    var delBackups = false;
    var delExports = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setLocal) => AlertDialog(
          title: Text(l10n.dataCleanupResetTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.dataCleanupResetBody),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: delBackups,
                onChanged: (v) => setLocal(() => delBackups = v ?? false),
                title: Text(l10n.dataCleanupDeleteBackups),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: delExports,
                onChanged: (v) => setLocal(() => delExports = v ?? false),
                title: Text(l10n.dataCleanupDeleteExports),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: Text(l10n.dataCleanupConfirmReset),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _kvkkError = null;
    });
    try {
      final rep = await ref
          .read(engineControllerProvider.notifier)
          .resetStorage(
            confirm: true,
            deleteBackups: delBackups,
            deleteExports: delExports,
          );
      if (mounted) {
        setState(() => _lastResetReport = rep);
      }
    } catch (err) {
      if (mounted) {
        final isEn = l10n.localeName.startsWith('en');
        setState(() => _kvkkError = formatUserFriendlyEngineError(err, english: isEn));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(engineControllerProvider);
    final prefs = ref.watch(appPreferencesProvider);
    final prefsCtrl = ref.read(appPreferencesProvider.notifier);
    final caps = state.capabilities;
    final connected = state.connectionState == EngineConnectionState.connected;

    return ListView(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.settingsTitle,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => showNetworkGlossaryDialog(context),
              icon: const Icon(Icons.menu_book_outlined),
              label: Text(l10n.settingsGlossaryButton),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const SectionGuide(content: kGuideCapabilities),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${l10n.settingsThemeLabel}:',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                ChoiceChip(
                  label: Text(l10n.themeSystem),
                  selected: prefs.themeMode == ThemeMode.system,
                  onSelected: (_) => prefsCtrl.setThemeMode(ThemeMode.system),
                ),
                ChoiceChip(
                  label: Text(l10n.themeLight),
                  selected: prefs.themeMode == ThemeMode.light,
                  onSelected: (_) => prefsCtrl.setThemeMode(ThemeMode.light),
                ),
                ChoiceChip(
                  label: Text(l10n.themeDark),
                  selected: prefs.themeMode == ThemeMode.dark,
                  onSelected: (_) => prefsCtrl.setThemeMode(ThemeMode.dark),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.dataCleanupTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(l10n.locationPrivacyNote),
                const SizedBox(height: 4),
                Text(l10n.settingsExportWarning),
                const SizedBox(height: 4),
                Text(l10n.dataCleanupAutoNote),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: connected && !_busy ? _exportData : null,
                      icon: const Icon(Icons.download_outlined),
                      label: Text(l10n.settingsExportJson),
                    ),
                    if (_exportedJson != null) ...[
                      OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: _exportedJson!));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(l10n.settingsJsonCopied)),
                          );
                        },
                        icon: const Icon(Icons.copy_outlined),
                        label: Text(l10n.settingsCopyClipboard),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _saveExportLocally(_exportedJson!),
                        icon: const Icon(Icons.save_alt_outlined),
                        label: Text(l10n.settingsSaveLocal),
                      ),
                    ],
                    OutlinedButton.icon(
                      onPressed: connected && !_busy
                          ? () => _confirmAndPurge(standardDays: 7)
                          : null,
                      icon: const Icon(Icons.cleaning_services_outlined),
                      label: Text(l10n.dataCleanupPurge7d),
                    ),
                    OutlinedButton.icon(
                      onPressed: connected && !_busy ? _confirmAndPurge : null,
                      icon: const Icon(Icons.delete_outline),
                      label: Text(l10n.settingsPurgeRecords),
                    ),
                    OutlinedButton.icon(
                      onPressed: connected && !_busy
                          ? () => _confirmAndCleanupStale(l10n)
                          : null,
                      icon: const Icon(Icons.person_remove_outlined),
                      label: Text(l10n.dataCleanupStaleButton),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: connected && !_busy
                          ? () => _confirmAndResetAll(l10n)
                          : null,
                      icon: const Icon(Icons.restart_alt_outlined),
                      label: Text(l10n.dataCleanupResetButton),
                    ),
                  ],
                ),
                if (_kvkkError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _kvkkError!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ],
                if (_savedPath != null) ...[
                  const SizedBox(height: 8),
                  Text(l10n.settingsSavedLabel(_savedPath!)),
                ],
                if (_exportedJson != null) ...[
                  const SizedBox(height: 8),
                  Text(l10n.settingsExportPreview(_exportedJson!.length)),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.all(8),
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    child: SelectableText(
                      _exportedJson!.length > 320
                          ? '${_exportedJson!.substring(0, 320)}...'
                          : _exportedJson!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
                if (_lastPurgeReport != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    l10n.settingsLastPurgeReport,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  InfoRow(
                    label: l10n.settingsDeletedEvents,
                    value: '${_lastPurgeReport!.deletedEvents}',
                  ),
                  InfoRow(
                    label: l10n.settingsDeletedObservations,
                    value: '${_lastPurgeReport!.deletedObservations}',
                  ),
                  InfoRow(
                    label: l10n.settingsDeletedScans,
                    value: '${_lastPurgeReport!.deletedScanRuns}',
                  ),
                  InfoRow(
                    label: l10n.settingsDeletedCameraFindings,
                    value: '${_lastPurgeReport!.deletedCameraFindings}',
                  ),
                  InfoRow(
                    label: l10n.settingsDeletedRandomDevices,
                    value: '${_lastPurgeReport!.deletedRandomDevices}',
                  ),
                  InfoRow(
                    label: l10n.settingsDeletedBackups,
                    value: _lastPurgeReport!.deletedBackupFiles.isEmpty
                        ? l10n.settingsNoneValue
                        : _lastPurgeReport!.deletedBackupFiles.join(', '),
                  ),
                  InfoRow(
                    label: l10n.settingsRetainedBackups,
                    value: _lastPurgeReport!.retainedBackupFiles.isEmpty
                        ? l10n.settingsNoneValue
                        : _lastPurgeReport!.retainedBackupFiles.join(', '),
                  ),
                  InfoRow(
                    label: l10n.settingsRetentionNote,
                    value: _lastPurgeReport!.retainedTablesNote,
                  ),
                ],
                if (_lastStaleReport != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    l10n.dataCleanupStaleTitle,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  InfoRow(
                    label: l10n.settingsDeletedDevices,
                    value: '${_lastStaleReport!.deletedDevices}',
                  ),
                  InfoRow(
                    label: l10n.settingsDeletedAddresses,
                    value: '${_lastStaleReport!.deletedAddresses}',
                  ),
                  InfoRow(
                    label: l10n.settingsDeletedObservations,
                    value: '${_lastStaleReport!.deletedObservations}',
                  ),
                ],
                if (_lastResetReport != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    l10n.dataCleanupResetTitle,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  InfoRow(
                    label: l10n.settingsDeletedNetworks,
                    value: '${_lastResetReport!.deletedNetworks}',
                  ),
                  InfoRow(
                    label: l10n.settingsDeletedDevices,
                    value: '${_lastResetReport!.deletedDevices}',
                  ),
                  InfoRow(
                    label: l10n.settingsDeletedScans,
                    value: '${_lastResetReport!.deletedScanRuns}',
                  ),
                  InfoRow(
                    label: l10n.settingsDeletedEvents,
                    value: '${_lastResetReport!.deletedEvents}',
                  ),
                  InfoRow(
                    label: l10n.settingsDeletedCameraFindings,
                    value: '${_lastResetReport!.deletedCameraFindings}',
                  ),
                  if (_lastResetReport!.deletedBackupFiles.isNotEmpty)
                    InfoRow(
                      label: l10n.settingsDeletedBackups,
                      value: _lastResetReport!.deletedBackupFiles.join(', '),
                    ),
                  if (_lastResetReport!.deletedExportFiles.isNotEmpty)
                    InfoRow(
                      label: l10n.settingsDeletedExports,
                      value: _lastResetReport!.deletedExportFiles.join(', '),
                    ),
                  if (_lastResetReport!.warnings.isNotEmpty)
                    InfoRow(
                      label: l10n.dataCleanupWarningsLabel,
                      value: _lastResetReport!.warnings.join(' | '),
                    ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.settingsSafetyTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                for (final notice in localizedMandatorySafetyNotices(l10n))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text('• $notice'),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: caps == null
                ? Text(l10n.settingsNoCapsYet)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.settingsCapabilitiesTitle,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const Divider(),
                      InfoRow(label: 'schema_version', value: caps.schemaVersion),
                      InfoRow(label: 'engine', value: caps.engine),
                      InfoRow(
                        label: 'platform_version',
                        value: caps.platformVersion,
                      ),
                      InfoRow(
                        label: 'local_network_access',
                        value: caps.localNetworkAccess.toJson(),
                      ),
                      InfoRow(
                        label: 'wifi_ssid_access',
                        value: caps.wifiSsidAccess.toJson(),
                      ),
                      InfoRow(
                        label: 'traceroute_mode',
                        value: caps.capabilities.tracerouteMode.toJson(),
                      ),
                      InfoRow(
                        label: 'mac_discovery',
                        value: '${caps.capabilities.macDiscovery}',
                      ),
                      InfoRow(label: 'mdns', value: '${caps.capabilities.mdns}'),
                      InfoRow(label: 'ssdp', value: '${caps.capabilities.ssdp}'),
                      InfoRow(
                        label: 'onvif_discovery',
                        value: '${caps.capabilities.onvifDiscovery}',
                      ),
                      InfoRow(label: 'raw_arp', value: '${caps.capabilities.rawArp}'),
                      InfoRow(
                        label: 'passive_arp_monitor',
                        value: '${caps.capabilities.passiveArpMonitor}',
                      ),
                      InfoRow(
                        label: 'neighbor_table_monitor',
                        value: '${caps.capabilities.neighborTableMonitor}',
                      ),
                      InfoRow(label: 'tcp_scan', value: '${caps.capabilities.tcpScan}'),
                      InfoRow(
                        label: 'icmp_probe',
                        value: '${caps.capabilities.icmpProbe}',
                      ),
                      InfoRow(
                        label: 'icmp_via_system_ping',
                        value: '${caps.capabilities.icmpViaSystemPing}',
                      ),
                      InfoRow(
                        label: 'wol_available',
                        value: '${caps.capabilities.wolAvailable}',
                      ),
                      InfoRow(
                        label: 'wifi_connected_link_info',
                        value: '${caps.capabilities.wifiConnectedLinkInfo}',
                      ),
                      InfoRow(
                        label: 'wifi_nearby_channel_scan',
                        value: '${caps.capabilities.wifiNearbyChannelScan}',
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}
