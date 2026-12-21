import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';
import 'package:netpulse_app/shared/content/network_glossary_en.dart';

/// Opens the single centralized, searchable, category-filterable Network Terms Glossary.
Future<void> showNetworkGlossaryDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const NetworkGlossaryDialog(),
  );
}

class NetworkGlossaryDialog extends StatefulWidget {
  const NetworkGlossaryDialog({super.key});

  @override
  State<NetworkGlossaryDialog> createState() => _NetworkGlossaryDialogState();
}

class _NetworkGlossaryDialogState extends State<NetworkGlossaryDialog> {
  String _query = '';
  String _category = '__all__';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final all = glossaryTermsForLocale(l10n);
    final categories = <String>{'__all__', ...all.map((t) => t.category)}.toList();
    final q = _query.trim().toLowerCase();
    final filtered = all.where((t) {
      if (_category != '__all__' && t.category != _category) return false;
      if (q.isEmpty) return true;
      return t.term.toLowerCase().contains(q) ||
          t.definition.toLowerCase().contains(q) ||
          t.category.toLowerCase().contains(q);
    }).toList(growable: false);

    return AlertDialog(
      title: Text(l10n.glossaryTitle),
      content: SizedBox(
        width: 640,
        height: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: l10n.glossarySearchHint,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final cat in categories)
                  ChoiceChip(
                    label: Text(cat == '__all__' ? l10n.glossaryAll : cat),
                    selected: _category == cat,
                    onSelected: (_) => setState(() => _category = cat),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: filtered.isEmpty
                  ? Center(child: Text(l10n.glossaryEmpty))
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, idx) {
                        final item = filtered[idx];
                        return ListTile(
                          dense: true,
                          title: Text(item.term),
                          subtitle: Text(item.definition),
                          trailing: Chip(label: Text(item.category)),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.close),
        ),
      ],
    );
  }
}
