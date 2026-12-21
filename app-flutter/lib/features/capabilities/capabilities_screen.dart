import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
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
        setState(() => _kvkkError = 'Dışa aktarma hatası: $err');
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
        setState(() => _kvkkError = 'Dosya kaydetme hatası: $err');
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
    final previewBlock = preview == null
        ? ''
        : '\n\nTahmini silinecek kayıt sayıları:\n'
            '• Olaylar: ${preview.expiredEvents}\n'
            '• Cihaz gözlemleri: ${preview.expiredObservations}\n'
            '• Tarama kayıtları: ${preview.expiredScanRuns}\n'
            '• Kamera bulguları: ${preview.expiredCameraFindings}\n'
            '• Bilinmeyen rastgele MAC cihazları: ${preview.expiredRandomDevices}';

    final first = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Süresi Dolan Verileri Temizle (Adım 1/2)'),
        content: Text(
          'Bu işlem tüm veritabanını silmez; yalnızca saklama süresi dolmuş kayıtları temizler:\n'
          '• 30 günden eski olaylar, cihaz gözlemleri, tarama kayıtları ve kamera bulguları\n'
          '• 7 günden eski, referanssız ve bilinmeyen (unknown) rastgele MAC cihazları\n\n'
          'Güncel kayıtlar, known/ignored cihazlar, network_profiles ve aktif merge tombstone kayıtları korunur. Yedek .db dosyaları bu düğmede silinmez (delete_backups: false).'
          '$previewBlock',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Devam Et'),
          ),
        ],
      ),
    );
    if (first != true || !mounted) return;

    final second = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kesin Onay (Adım 2/2 — confirm: true)'),
        content: const Text(
          'Bu işlem geri alınamaz. Temizleme sonrası canlı olay akışı ve cihaz anlık görüntüsü yeniden eşitlenir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Kalıcı Olarak Temizle'),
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
        setState(() => _kvkkError = 'Temizleme hatası: $err');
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
        setState(() => _kvkkError = '$err');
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
        setState(() => _kvkkError = '$err');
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
                const Text(kLocationPrivacyNote),
                const SizedBox(height: 4),
                const Text(
                  'Uyarı: Dışa aktarılan dosyalar hassas ağ verisi içerir.',
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: connected && !_busy ? _exportData : null,
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('Verileri Dışa Aktar (JSON)'),
                    ),
                    if (_exportedJson != null) ...[
                      OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: _exportedJson!));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('JSON panoya kopyalandı.')),
                          );
                        },
                        icon: const Icon(Icons.copy_outlined),
                        label: const Text('Panoya Kopyala'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _saveExportLocally(_exportedJson!),
                        icon: const Icon(Icons.save_alt_outlined),
                        label: const Text('Varsayılan Klasöre Kaydet'),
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
                      label: const Text('Verileri Temizle'),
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
                  Text('Kaydedildi: $_savedPath'),
                ],
                if (_exportedJson != null) ...[
                  const SizedBox(height: 8),
                  Text('Dışa aktarma önizlemesi (${_exportedJson!.length} karakter):'),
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
                    'Son Temizleme Raporu',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  InfoRow(
                    label: 'Silinen olaylar',
                    value: '${_lastPurgeReport!.deletedEvents}',
                  ),
                  InfoRow(
                    label: 'Silinen gözlemler',
                    value: '${_lastPurgeReport!.deletedObservations}',
                  ),
                  InfoRow(
                    label: 'Silinen tarama kayıtları',
                    value: '${_lastPurgeReport!.deletedScanRuns}',
                  ),
                  InfoRow(
                    label: 'Silinen kamera bulguları',
                    value: '${_lastPurgeReport!.deletedCameraFindings}',
                  ),
                  InfoRow(
                    label: 'Silinen rastgele MAC cihazları',
                    value: '${_lastPurgeReport!.deletedRandomDevices}',
                  ),
                  InfoRow(
                    label: 'Silinen yedekler',
                    value: _lastPurgeReport!.deletedBackupFiles.isEmpty
                        ? 'Yok'
                        : _lastPurgeReport!.deletedBackupFiles.join(', '),
                  ),
                  InfoRow(
                    label: 'Korunan yedekler',
                    value: _lastPurgeReport!.retainedBackupFiles.isEmpty
                        ? 'Yok'
                        : _lastPurgeReport!.retainedBackupFiles.join(', '),
                  ),
                  InfoRow(
                    label: 'Koruma notu',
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
                    label: 'Silinen cihazlar',
                    value: '${_lastStaleReport!.deletedDevices}',
                  ),
                  InfoRow(
                    label: 'Silinen adresler',
                    value: '${_lastStaleReport!.deletedAddresses}',
                  ),
                  InfoRow(
                    label: 'Silinen gözlemler',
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
                    label: 'Silinen ağlar',
                    value: '${_lastResetReport!.deletedNetworks}',
                  ),
                  InfoRow(
                    label: 'Silinen cihazlar',
                    value: '${_lastResetReport!.deletedDevices}',
                  ),
                  InfoRow(
                    label: 'Silinen taramalar',
                    value: '${_lastResetReport!.deletedScanRuns}',
                  ),
                  InfoRow(
                    label: 'Silinen olaylar',
                    value: '${_lastResetReport!.deletedEvents}',
                  ),
                  InfoRow(
                    label: 'Silinen kamera bulguları',
                    value: '${_lastResetReport!.deletedCameraFindings}',
                  ),
                  if (_lastResetReport!.deletedBackupFiles.isNotEmpty)
                    InfoRow(
                      label: 'Silinen yedekler',
                      value: _lastResetReport!.deletedBackupFiles.join(', '),
                    ),
                  if (_lastResetReport!.deletedExportFiles.isNotEmpty)
                    InfoRow(
                      label: 'Silinen dışa aktarımlar',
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
                ? const Text('Motor kabiliyet verisi henüz yüklenmedi.')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Platform Kabiliyetleri',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const Divider(),
                      InfoRow(label: 'Şema sürümü (schema_version)', value: caps.schemaVersion),
                      InfoRow(label: 'Motor (engine)', value: caps.engine),
                      InfoRow(
                        label: 'Platform sürümü (platform_version)',
                        value: caps.platformVersion,
                      ),
                      InfoRow(
                        label: 'Yerel ağ erişimi (local_network_access)',
                        value: caps.localNetworkAccess.toJson(),
                      ),
                      InfoRow(
                        label: 'Wi-Fi SSID erişimi (wifi_ssid_access)',
                        value: caps.wifiSsidAccess.toJson(),
                      ),
                      InfoRow(
                        label: 'İz sürme modu (traceroute_mode)',
                        value: caps.capabilities.tracerouteMode.toJson(),
                      ),
                      InfoRow(
                        label: 'MAC keşfi (mac_discovery)',
                        value: '${caps.capabilities.macDiscovery}',
                      ),
                      InfoRow(label: 'mDNS keşfi (mdns)', value: '${caps.capabilities.mdns}'),
                      InfoRow(label: 'SSDP keşfi (ssdp)', value: '${caps.capabilities.ssdp}'),
                      InfoRow(
                        label: 'ONVIF keşfi (onvif_discovery)',
                        value: '${caps.capabilities.onvifDiscovery}',
                      ),
                      InfoRow(label: 'Ham ARP (raw_arp)', value: '${caps.capabilities.rawArp}'),
                      InfoRow(
                        label: 'Pasif ARP izleme (passive_arp_monitor)',
                        value: '${caps.capabilities.passiveArpMonitor}',
                      ),
                      InfoRow(
                        label: 'Komşu tablosu izleme (neighbor_table_monitor)',
                        value: '${caps.capabilities.neighborTableMonitor}',
                      ),
                      InfoRow(label: 'TCP port tarama (tcp_scan)', value: '${caps.capabilities.tcpScan}'),
                      InfoRow(
                        label: 'ICMP yoklama (icmp_probe)',
                        value: '${caps.capabilities.icmpProbe}',
                      ),
                      InfoRow(
                        label: 'Sistem ping ile ICMP (icmp_via_system_ping)',
                        value: '${caps.capabilities.icmpViaSystemPing}',
                      ),
                      InfoRow(
                        label: 'Wake-on-LAN (wol_available)',
                        value: '${caps.capabilities.wolAvailable}',
                      ),
                      InfoRow(
                        label: 'Bağlı Wi-Fi bilgisi (wifi_connected_link_info)',
                        value: '${caps.capabilities.wifiConnectedLinkInfo}',
                      ),
                      InfoRow(
                        label: 'Yakın kanal taraması (wifi_nearby_channel_scan)',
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
