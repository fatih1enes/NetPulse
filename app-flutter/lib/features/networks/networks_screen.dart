import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/application/engine_errors.dart';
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
    final l10n = AppLocalizations.of(context);
    final initialMac = net.currentGatewayMac ?? net.approvedGatewayMacBaseline ?? '';
    // No controller here: disposing one after showDialog returns breaks the closing animation.
    var enteredMac = initialMac;
    final isLow = net.identityConfidence == NetworkProfileIdentityConfidence.low;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(l10n.networksBaselineTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.networksBaselineSubtitle),
            const SizedBox(height: 6),
            if (isLow)
              Text(
                l10n.networksLowConfidenceWarning,
                style: TextStyle(color: Theme.of(dialogCtx).colorScheme.error),
              ),
            const SizedBox(height: 10),
            TextFormField(
              initialValue: enteredMac,
              onChanged: (value) => enteredMac = value,
              decoration: InputDecoration(
                labelText: l10n.networksApprovedMacLabel,
                hintText: '00:11:22:33:44:55',
                border: const OutlineInputBorder(),
              ),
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
            child: Text(l10n.networksApproveAction),
          ),
        ],
      ),
    );
    final targetMac = enteredMac.trim();
    if (confirmed != true || targetMac.isEmpty || !context.mounted) return;

    try {
      await ref.read(engineControllerProvider.notifier).approveGatewayBaseline(
            networkId: net.networkId,
            approvedGatewayMac: targetMac,
          );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.networksBaselineUpdated(targetMac))),
      );
    } catch (err) {
      if (!context.mounted) return;
      final isEn = l10n.localeName.startsWith('en');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            l10n.networksBaselineError(
              formatUserFriendlyEngineError(err, english: isEn),
            ),
          ),
        ),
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
      final isEn = l10n.localeName.startsWith('en');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatUserFriendlyEngineError(err, english: isEn)),
        ),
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
                                    ? l10n.networksActive
                                    : l10n.networksPast,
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
                                    ? l10n.networksConfidenceHigh
                                    : l10n.networksConfidenceLow,
                              ),
                            ),
                          ],
                        ),
                        const Divider(),
                        InfoRow(
                          label: l10n.networksConnectionType,
                          value: net.connectionType.toJson(),
                        ),
                        InfoRow(
                          label: l10n.networksSsidHmac,
                          value: net.ssidHmac != null
                              ? l10n.networksSsidPresent
                              : l10n.networksSsidNone,
                        ),
                        InfoRow(
                          label: l10n.networksWifiSsidAccess,
                          value: net.wifiSsidAccess.toJson(),
                        ),
                        InfoRow(label: l10n.networksSubnet, value: net.subnet),
                        InfoRow(
                          label: 'Gateway IPv4',
                          value: net.gatewayIp ?? '—',
                        ),
                        InfoRow(
                          label: 'Gateway IPv6',
                          value: net.gatewayIpv6 ?? '—',
                        ),
                        InfoRow(
                          label: l10n.networksApprovedMac,
                          value: net.approvedGatewayMacBaseline ?? '—',
                        ),
                        InfoRow(
                          label: l10n.networksCurrentMac,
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
                              label: Text(l10n.networksApproveBaseline),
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
