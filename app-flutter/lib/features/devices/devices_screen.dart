import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/application/engine_errors.dart';
import 'package:netpulse_app/core/export_writer.dart';
import 'package:netpulse_app/features/common/enum_labels.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/features/devices/device_utils.dart';
import 'package:netpulse_app/generated/default_client/models/device.dart';
import 'package:netpulse_app/generated/default_client/models/device_classification_category.dart';
import 'package:netpulse_app/generated/default_client/models/device_status.dart';
import 'package:netpulse_app/generated/default_client/models/trust_state.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';
import 'package:netpulse_app/shared/content/network_glossary.dart';
import 'package:netpulse_app/shared/widgets/section_guide.dart';

class DevicesScreen extends ConsumerStatefulWidget {
  const DevicesScreen({super.key});

  @override
  ConsumerState<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends ConsumerState<DevicesScreen> {
  String _search = '';
  DeviceQuickFilter _quickFilter = DeviceQuickFilter.all;
  DeviceSortMode _sortMode = DeviceSortMode.ipNumeric;
  bool _pinKnownFirst = false;
  DeviceClassificationCategory? _categoryFilter;
  bool _networkGearOnly = false;
  bool _showTombstones = false;
  bool _activeNetworkOnly = true;
  bool _privateBannerDismissed = false;
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _hasActiveFilters =>
      _search.trim().isNotEmpty ||
      _quickFilter != DeviceQuickFilter.all ||
      _categoryFilter != null ||
      _networkGearOnly;

  void _clearFilters() {
    setState(() {
      _search = '';
      _searchController.clear();
      _quickFilter = DeviceQuickFilter.all;
      _categoryFilter = null;
      _networkGearOnly = false;
    });
  }

  bool _isBaseVisible(Device d, EngineState state) {
    if (_activeNetworkOnly &&
        state.activeNetwork != null &&
        !state.isOnActiveNetwork(d)) {
      return false;
    }
    if (!_showTombstones && d.mergedInto != null) {
      return false;
    }
    return true;
  }

  bool _isLaa(Device d) {
    final primary = d.addresses.isNotEmpty ? d.addresses.first : null;
    return isLocallyAdministeredOrMulticastMac(primary?.mac);
  }

  bool _matches(Device d, EngineState state, AppLocalizations l10n) {
    if (!_isBaseVisible(d, state)) return false;
    final isLaa = _isLaa(d);
    final isPrivate = isPrivateAddressDevice(d, isLaa);
    final hasVendor = (d.identity.vendor?.trim().isNotEmpty ?? false);

    switch (_quickFilter) {
      case DeviceQuickFilter.all:
        break;
      case DeviceQuickFilter.online:
        if (d.status != DeviceStatus.online) return false;
      case DeviceQuickFilter.known:
        if (d.trustState != TrustState.known) return false;
      case DeviceQuickFilter.branded:
        if (!hasVendor) return false;
      case DeviceQuickFilter.privateAddress:
        if (!isPrivate) return false;
      case DeviceQuickFilter.unknown:
        if (d.trustState != TrustState.unknown) return false;
      case DeviceQuickFilter.staleOffline:
        if (d.status != DeviceStatus.stale &&
            d.status != DeviceStatus.offline) {
          return false;
        }
    }
    if (_networkGearOnly) {
      final isGateway = d.classification.category ==
          DeviceClassificationCategory.routerGateway;
      if (isGateway || !isNetworkGearVendor(d.identity.vendor)) {
        return false;
      }
    } else if (_categoryFilter != null &&
        d.classification.category != _categoryFilter) {
      return false;
    }
    return deviceMatchesSearch(d, l10n, _search);
  }

  int _compareDevices(Device a, Device b) {
    if (_pinKnownFirst) {
      final ka = a.trustState == TrustState.known ? 0 : 1;
      final kb = b.trustState == TrustState.known ? 0 : 1;
      if (ka != kb) return ka.compareTo(kb);
    }
    switch (_sortMode) {
      case DeviceSortMode.ipNumeric:
        final ipA = a.addresses.isNotEmpty ? a.addresses.first.ip : null;
        final ipB = b.addresses.isNotEmpty ? b.addresses.first.ip : null;
        final cmp = compareIpNumeric(ipA, ipB);
        if (cmp != 0) return cmp;
      case DeviceSortMode.lastSeenNewest:
        final cmp = b.lastSeenAt.compareTo(a.lastSeenAt);
        if (cmp != 0) return cmp;
      case DeviceSortMode.statusOnlineFirst:
        final cmp = statusSortRank(a.status).compareTo(statusSortRank(b.status));
        if (cmp != 0) return cmp;
        final timeCmp = b.lastSeenAt.compareTo(a.lastSeenAt);
        if (timeCmp != 0) return timeCmp;
    }
    return a.deviceId.compareTo(b.deviceId);
  }

  Color _statusDotColor(DeviceStatus status, ColorScheme scheme) {
    return switch (status) {
      DeviceStatus.online => Colors.green,
      DeviceStatus.stale => Colors.amber.shade700,
      DeviceStatus.offline => scheme.outline,
      DeviceStatus.unknown => scheme.onSurfaceVariant,
    };
  }

  Future<void> _toggleKnown(Device d) async {
    final nextTrust =
        d.trustState == TrustState.known ? TrustState.unknown : TrustState.known;
    try {
      await ref.read(engineControllerProvider.notifier).updateDevice(
            deviceId: d.deviceId,
            trustState: nextTrust,
          );
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$err')),
      );
    }
  }

  Future<void> _renameDevice(Device d, AppLocalizations l10n) async {
    // No controller here: disposing one after showDialog returns breaks the closing animation.
    var newName = d.customName ?? '';
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(l10n.devicesRenameDialogTitle),
        content: TextFormField(
          initialValue: newName,
          onChanged: (value) => newName = value,
          autofocus: true,
          decoration: InputDecoration(
            labelText: l10n.deviceDetailCustomNameLabel,
            border: const OutlineInputBorder(),
          ),
          onFieldSubmitted: (_) => Navigator.of(dialogCtx).pop(true),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    if (saved != true || !mounted) return;
    try {
      await ref.read(engineControllerProvider.notifier).updateDevice(
            deviceId: d.deviceId,
            customName: newName.trim(), // '' clears the name, null would keep it.
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.deviceDetailSaved)),
      );
    } catch (err) {
      if (!mounted) return;
      final isEn = l10n.localeName.startsWith('en');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatUserFriendlyEngineError(err, english: isEn)),
        ),
      );
    }
  }

  Future<void> _showExportCsvDialog(
    BuildContext context,
    AppLocalizations l10n,
    List<Device> devices,
  ) async {
    final csv = buildDevicesCsv(devices);
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(l10n.devicesExportCsvDialogTitle),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.devicesExportPrivacyWarning),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                color: Theme.of(dialogCtx).colorScheme.surfaceContainerHighest,
                child: SelectableText(
                  csv.length > 400 ? '${csv.substring(0, 400)}...' : csv,
                  style: Theme.of(dialogCtx).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(l10n.close),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: csv));
              if (!dialogCtx.mounted) return;
              Navigator.of(dialogCtx).pop();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(l10n.devicesCsvCopied)),
              );
            },
            icon: const Icon(Icons.copy_outlined),
            label: Text(l10n.devicesCopyCsv),
          ),
          FilledButton.icon(
            onPressed: () async {
              try {
                final path = await writeLocalExportFile(
                  prefix: 'netpulse-devices',
                  extension: 'csv',
                  contents: csv,
                );
                if (!dialogCtx.mounted) return;
                Navigator.of(dialogCtx).pop();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n.devicesCsvSaved(path))),
                );
              } catch (err) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('$err')),
                );
              }
            },
            icon: const Icon(Icons.save_alt_outlined),
            label: Text(l10n.devicesSaveCsv),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(engineControllerProvider);
    final scheme = Theme.of(context).colorScheme;

    final basePool = state.devices
        .where((d) => _isBaseVisible(d, state))
        .toList(growable: false);

    final countAll = basePool.length;
    var countOnline = 0;
    var countKnown = 0;
    var countBranded = 0;
    var countPrivate = 0;
    var countStaleOff = 0;
    var countGear = 0;
    final categoryCounts = <DeviceClassificationCategory, int>{
      for (final cat in DeviceClassificationCategory.values) cat: 0,
    };
    for (final d in basePool) {
      if (d.status == DeviceStatus.online) countOnline++;
      if (d.status == DeviceStatus.stale || d.status == DeviceStatus.offline) {
        countStaleOff++;
      }
      if (d.trustState == TrustState.known) countKnown++;
      if (d.identity.vendor?.trim().isNotEmpty ?? false) countBranded++;
      if (isPrivateAddressDevice(d, _isLaa(d))) countPrivate++;
      categoryCounts[d.classification.category] =
          (categoryCounts[d.classification.category] ?? 0) + 1;
      if (d.classification.category != DeviceClassificationCategory.routerGateway &&
          isNetworkGearVendor(d.identity.vendor)) {
        countGear++;
      }
    }
    final mergedCount =
        state.devices.where((d) => d.mergedInto != null).length;

    final filtered = state.devices
        .where((d) => _matches(d, state, l10n))
        .toList(growable: false)
      ..sort(_compareDevices);
    final hasActiveNet = state.activeNetwork != null;
    final categoryMenuValue = _networkGearOnly
        ? '__gear__'
        : (_categoryFilter?.toJson() ?? '__all__');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.devicesTitle,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            OutlinedButton.icon(
              onPressed: filtered.isEmpty
                  ? null
                  : () => _showExportCsvDialog(context, l10n, filtered),
              icon: const Icon(Icons.download_outlined),
              label: Text(l10n.devicesExportCsv),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Align(
          alignment: Alignment.centerLeft,
          child: SectionGuide(content: kGuideDevices),
        ),
        if (!_privateBannerDismissed && countPrivate > 5) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: scheme.secondaryContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.lightbulb_outline,
                  size: 18,
                  color: scheme.onSecondaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.devicesPrivateAddrBanner,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSecondaryContainer,
                        ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: l10n.close,
                  icon: Icon(
                    Icons.close,
                    size: 18,
                    color: scheme.onSecondaryContainer,
                  ),
                  onPressed: () =>
                      setState(() => _privateBannerDismissed = true),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        // Top control row: Search | Sort + Known first | Scope SegmentedButton | More (merged records)
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 320,
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: l10n.devicesSearchHint,
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _search = v),
              ),
            ),
            DropdownButton<DeviceSortMode>(
              value: _sortMode,
              underline: const SizedBox.shrink(),
              items: [
                DropdownMenuItem(
                  value: DeviceSortMode.ipNumeric,
                  child: Text(l10n.devicesSortIp),
                ),
                DropdownMenuItem(
                  value: DeviceSortMode.lastSeenNewest,
                  child: Text(l10n.devicesSortLastSeen),
                ),
                DropdownMenuItem(
                  value: DeviceSortMode.statusOnlineFirst,
                  child: Text(l10n.devicesSortStatus),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _sortMode = v);
              },
            ),
            FilterChip(
              avatar: const Icon(Icons.push_pin_outlined, size: 16),
              label: Text(l10n.devicesPinKnown),
              selected: _pinKnownFirst,
              onSelected: (sel) => setState(() => _pinKnownFirst = sel),
            ),
            if (hasActiveNet)
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: true,
                    label: Text(l10n.devicesFilterActiveNet),
                  ),
                  ButtonSegment(
                    value: false,
                    label: Text(l10n.devicesFilterAllNets),
                  ),
                ],
                selected: {_activeNetworkOnly},
                onSelectionChanged: (sel) =>
                    setState(() => _activeNetworkOnly = sel.first),
              ),
            if (mergedCount > 0)
              PopupMenuButton<String>(
                tooltip: l10n.devicesMoreOptions,
                icon: const Icon(Icons.more_vert),
                onSelected: (val) {
                  if (val == 'toggle_merged') {
                    setState(() => _showTombstones = !_showTombstones);
                  }
                },
                itemBuilder: (_) => [
                  CheckedPopupMenuItem<String>(
                    value: 'toggle_merged',
                    checked: _showTombstones,
                    child: Text(
                      l10n.devicesChipWithCount(
                        l10n.devicesShowTombstones,
                        mergedCount,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 8),
        // Single mutually-exclusive quick filter row (counted)
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ChoiceChip(
              label: Text(
                l10n.devicesChipWithCount(l10n.devicesQuickFilterAll, countAll),
              ),
              selected: _quickFilter == DeviceQuickFilter.all,
              onSelected: (_) =>
                  setState(() => _quickFilter = DeviceQuickFilter.all),
            ),
            ChoiceChip(
              label: Text(
                l10n.devicesChipWithCount(
                  l10n.devicesQuickFilterOnline,
                  countOnline,
                ),
              ),
              selected: _quickFilter == DeviceQuickFilter.online,
              onSelected: (_) =>
                  setState(() => _quickFilter = DeviceQuickFilter.online),
            ),
            ChoiceChip(
              label: Text(
                l10n.devicesChipWithCount(
                  l10n.devicesQuickFilterKnown,
                  countKnown,
                ),
              ),
              selected: _quickFilter == DeviceQuickFilter.known,
              onSelected: (_) =>
                  setState(() => _quickFilter = DeviceQuickFilter.known),
            ),
            ChoiceChip(
              label: Text(
                l10n.devicesChipWithCount(
                  l10n.devicesQuickFilterBranded,
                  countBranded,
                ),
              ),
              selected: _quickFilter == DeviceQuickFilter.branded,
              onSelected: (_) =>
                  setState(() => _quickFilter = DeviceQuickFilter.branded),
            ),
            ChoiceChip(
              label: Text(
                l10n.devicesChipWithCount(
                  l10n.devicesQuickFilterPrivateAddr,
                  countPrivate,
                ),
              ),
              selected: _quickFilter == DeviceQuickFilter.privateAddress,
              onSelected: (_) => setState(
                () => _quickFilter = DeviceQuickFilter.privateAddress,
              ),
            ),
            ChoiceChip(
              label: Text(
                l10n.devicesChipWithCount(
                  l10n.devicesQuickFilterStaleOffline,
                  countStaleOff,
                ),
              ),
              selected: _quickFilter == DeviceQuickFilter.staleOffline,
              onSelected: (_) =>
                  setState(() => _quickFilter = DeviceQuickFilter.staleOffline),
            ),
          ],
        ),
        const SizedBox(height: 6),
        // Separate counted Category dropdown + Clear filters action
        Row(
          children: [
            Text(
              '${l10n.devicesCategoryFilterLabel}:',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(width: 8),
            DropdownButton<String>(
              value: categoryMenuValue,
              isDense: true,
              items: [
                DropdownMenuItem(
                  value: '__all__',
                  child: Text(
                    l10n.devicesCategoryOptionCount(
                      l10n.devicesCategoryAll,
                      countAll,
                    ),
                  ),
                ),
                DropdownMenuItem(
                  value: '__gear__',
                  child: Text(
                    l10n.devicesCategoryOptionCount(
                      l10n.devicesNetworkGearBadge,
                      countGear,
                    ),
                    style: countGear == 0
                        ? TextStyle(
                            color: scheme.onSurfaceVariant
                                .withValues(alpha: 0.55),
                          )
                        : null,
                  ),
                ),
                for (final cat in DeviceClassificationCategory.values)
                  DropdownMenuItem(
                    value: cat.toJson(),
                    child: Text(
                      l10n.devicesCategoryOptionCount(
                        localizedDeviceCategory(l10n, cat),
                        categoryCounts[cat] ?? 0,
                      ),
                      style: (categoryCounts[cat] ?? 0) == 0
                          ? TextStyle(
                              color: scheme.onSurfaceVariant
                                  .withValues(alpha: 0.55),
                            )
                          : null,
                    ),
                  ),
              ],
              onChanged: (val) {
                setState(() {
                  if (val == null || val == '__all__') {
                    _categoryFilter = null;
                    _networkGearOnly = false;
                  } else if (val == '__gear__') {
                    _categoryFilter = null;
                    _networkGearOnly = true;
                  } else {
                    _networkGearOnly = false;
                    _categoryFilter = DeviceClassificationCategory.values
                        .firstWhere((c) => c.toJson() == val);
                  }
                });
              },
            ),
            const Spacer(),
            if (_hasActiveFilters)
              TextButton.icon(
                onPressed: _clearFilters,
                icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                label: Text(l10n.devicesClearFilters),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: filtered.isEmpty
              ? Card(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _hasActiveFilters
                                ? l10n.devicesFilteredEmpty
                                : l10n.devicesEmptyNotice,
                            textAlign: TextAlign.center,
                          ),
                          if (_hasActiveFilters) ...[
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: _clearFilters,
                              icon: const Icon(Icons.filter_alt_off_outlined),
                              label: Text(l10n.devicesClearFilters),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final d = filtered[index];
                    final primary =
                        d.addresses.isNotEmpty ? d.addresses.first : null;
                    final isLaa = _isLaa(d);
                    final isPrivate = isPrivateAddressDevice(d, isLaa);
                    final macTail = shortMacDiscriminator(primary?.mac);
                    final custom = d.customName?.trim();
                    final isGateway = d.classification.category ==
                        DeviceClassificationCategory.routerGateway;
                    final isGearCandidate = !isGateway &&
                        isNetworkGearVendor(d.identity.vendor);

                    final displayTitle = (custom != null && custom.isNotEmpty)
                        ? custom
                        : (d.identity.hostname ??
                            d.identity.mdnsName ??
                            d.identity.ssdpFriendlyName ??
                            (isPrivate
                                ? l10n.devicesPrivateAddrTitle
                                : (d.identity.vendor ??
                                    primary?.ip ??
                                    d.deviceId)));

                    final relTime = formatRelativeLastSeen(l10n, d.lastSeenAt);
                    final dotColor = _statusDotColor(d.status, scheme);
                    final isKnown = d.trustState == TrustState.known;

                    final titleWidget = Row(
                      children: [
                        Flexible(
                          child: Text(
                            displayTitle,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isPrivate && custom == null) ...[
                          const SizedBox(width: 6),
                          Tooltip(
                            message: l10n.devicesPrivateAddrTooltip,
                            child: Icon(
                              Icons.visibility_off_outlined,
                              size: 15,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (macTail != null) ...[
                          const SizedBox(width: 8),
                          Text(
                            macTail,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ],
                    );

                    return Card(
                      child: ListTile(
                        leading: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Icon(
                              isPrivate
                                  ? Icons.devices_other_outlined
                                  : iconForDeviceCategory(
                                      d.classification.category,
                                    ),
                            ),
                            Positioned(
                              right: -2,
                              bottom: -2,
                              child: Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: dotColor,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: scheme.surface,
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        title: titleWidget,
                        subtitle: Text(
                          [
                            if (primary != null) primary.ip,
                            if (d.identity.vendor != null &&
                                displayTitle != d.identity.vendor)
                              d.identity.vendor!,
                            relTime,
                          ].join(' · '),
                        ),
                        trailing: Wrap(
                          spacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (isGateway)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(l10n.catRouter),
                              )
                            else if (isGearCandidate)
                              Tooltip(
                                message: l10n.devicesNetworkGearTooltip,
                                child: Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(l10n.devicesNetworkGearBadge),
                                ),
                              ),
                            if (d.mergedInto != null)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(l10n.devicesMergedBadge),
                              ),
                            IconButton(
                              tooltip: isKnown
                                  ? l10n.devicesUnmarkKnown
                                  : l10n.devicesMarkKnown,
                              icon: Icon(
                                isKnown
                                    ? Icons.verified_user
                                    : Icons.verified_user_outlined,
                                color: isKnown ? Colors.green : null,
                                size: 20,
                              ),
                              onPressed: () => _toggleKnown(d),
                            ),
                            IconButton(
                              tooltip: l10n.devicesRenameTooltip,
                              icon: const Icon(Icons.edit_outlined, size: 20),
                              onPressed: () => _renameDevice(d, l10n),
                            ),
                          ],
                        ),
                        onTap: () => context.go('/devices/${d.deviceId}'),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
