import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/shared/content/network_glossary.dart';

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
  String _category = 'Tümü';

  @override
  Widget build(BuildContext context) {
    final all = kAllGlossaryTerms;
    final categories = <String>{'Tümü', ...all.map((t) => t.category)}.toList();
    final q = _query.trim().toLowerCase();
    final filtered = all.where((t) {
      if (_category != 'Tümü' && t.category != _category) return false;
      if (q.isEmpty) return true;
      return t.term.toLowerCase().contains(q) ||
          t.definition.toLowerCase().contains(q) ||
          t.category.toLowerCase().contains(q);
    }).toList(growable: false);

    return AlertDialog(
      title: const Text('Ağ Terimleri Sözlüğü'),
      content: SizedBox(
        width: 640,
        height: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Terim veya açıklama ara...',
                border: OutlineInputBorder(),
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
                    label: Text(cat),
                    selected: _category == cat,
                    onSelected: (_) => setState(() => _category = cat),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(child: Text('Eşleşen terim bulunamadı.'))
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
          child: const Text('Kapat'),
        ),
      ],
    );
  }
}
