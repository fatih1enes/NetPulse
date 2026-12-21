import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile_identity_confidence.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';
import 'package:netpulse_app/shared/content/network_glossary.dart';
import 'package:netpulse_app/shared/widgets/section_guide.dart';

class NetworksScreen extends ConsumerWidget {
  const NetworksScreen({super.key});

  Future<void> _approveBaseline(
    BuildContext context,
    WidgetRef ref,
    NetworkProfile net,
  ) async {
    final initialMac = net.currentGatewayMac ?? net.approvedGatewayMacBaseline ?? '';
    final macController = TextEditingController(text: initialMac);
    final isLow = net.identityConfidence == NetworkProfileIdentityConfidence.low;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Gateway MAC Baseline Onayı'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Yeni ağ mı, modem mi değişti?'),
            const SizedBox(height: 6),
            if (isLow)
              Text(
                'Uyarı: Bu profilin kimlik güveni DÜŞÜK (identity_confidence: low). SSID erişimi olmadan aynı alt ağdaki farklı modemler çakışabilir.',
                style: TextStyle(color: Theme.of(dialogCtx).colorScheme.error),
              ),
            const SizedBox(height: 10),
            TextField(
              controller: macController,
              decoration: const InputDecoration(
                labelText: 'Onaylanacak Gateway MAC',
                hintText: '00:11:22:33:44:55',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Baseline Onayla'),
          ),
        ],
      ),
    );
    final targetMac = macController.text.trim();
    macController.dispose();
    if (confirmed != true || targetMac.isEmpty || !context.mounted) return;

    try {
      await ref.read(engineControllerProvider.notifier).approveGatewayBaseline(
            networkId: net.networkId,
            approvedGatewayMac: targetMac,
          );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gateway baseline güncellendi: $targetMac')),
      );
    } catch (err) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Baseline onay hatası: $err')),
      );
    }
  }

  Future<void> _deleteNetwork(
    BuildContext context,
    WidgetRef ref,
    NetworkProfile net,
    bool isActive,
    AppLocalizations l10n,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(l10n.networksDeleteConfirmTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.networksDeleteConfirmBody),
            if (isActive) ...[
              const SizedBox(height: 8),
              Text(
                l10n.networksDeleteActiveWarning,
                style: TextStyle(color: Theme.of(dialogCtx).colorScheme.error),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(l10n.networksDeleteButton),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(engineControllerProvider.notifier).deleteNetworkProfile(
            net.networkId,
            allowActive: isActive,
          );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.networksDeletedToast)),
      );
    } catch (err) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$err')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(engineControllerProvider);
    final networks = state.networks;
    final currentNetId = state.health?.currentNetworkId;
    final scheme = Theme.of(context).colorScheme;

    return ListView(
      children: [
        Text(l10n.networksTitle, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 6),
        const SectionGuide(content: kGuideNetworks),
        const SizedBox(height: 12),
        if (networks.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(l10n.networksEmpty),
            ),
          )
        else
          for (final net in networks)
            Builder(
              builder: (context) {
                final isActive =
                    currentNetId != null && net.networkId == currentNetId;
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                net.networkId,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            Chip(
                              backgroundColor: isActive
                                  ? scheme.primaryContainer
                                  : scheme.surfaceContainerHighest,
                              label: Text(
                                isActive
                                    ? 'Şu an aktif'
                                    : 'Kayıtlı (geçmiş ağ)',
                                style: TextStyle(
                                  color: isActive
                                      ? scheme.onPrimaryContainer
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Chip(
                              label: Text(
                                net.identityConfidence ==
                                        NetworkProfileIdentityConfidence.high
                                    ? 'Güven: yüksek'
                                    : 'Güven: düşük',
                              ),
                            ),
                          ],
                        ),
                        const Divider(),
                        InfoRow(
                          label: 'Bağlantı tipi',
                          value: net.connectionType.toJson(),
                        ),
                        InfoRow(
                          label: 'SSID HMAC durumu',
                          value: net.ssidHmac != null
                              ? 'Mevcut (özet)'
                              : 'Yok (null)',
                        ),
                        InfoRow(
                          label: 'Wi-Fi SSID erişimi',
                          value: net.wifiSsidAccess.toJson(),
                        ),
                        InfoRow(label: 'Alt ağ (subnet)', value: net.subnet),
                        InfoRow(
                          label: 'Gateway IPv4',
                          value: net.gatewayIp ?? '—',
                        ),
                        InfoRow(
                          label: 'Gateway IPv6',
                          value: net.gatewayIpv6 ?? '—',
                        ),
                        InfoRow(
                          label: 'Onaylı Gateway MAC',
                          value: net.approvedGatewayMacBaseline ?? '—',
                        ),
                        InfoRow(
                          label: 'Güncel Gateway MAC',
                          value: net.currentGatewayMac ?? '—',
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.end,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => _deleteNetwork(
                                context,
                                ref,
                                net,
                                isActive,
                                l10n,
                              ),
                              icon: const Icon(Icons.delete_outline),
                              label: Text(l10n.networksDeleteButton),
                            ),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  _approveBaseline(context, ref, net),
                              icon: const Icon(Icons.verified_outlined),
                              label: const Text('Gateway Baseline Onayla'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
      ],
    );
  }
}
