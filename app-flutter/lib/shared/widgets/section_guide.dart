import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';
import 'package:netpulse_app/shared/content/network_glossary_en.dart';

/// Structured term-definition entry shared between SectionGuide and the full glossary.
class GlossaryTerm {
  const GlossaryTerm({
    required this.term,
    required this.definition,
    required this.category,
  });

  final String term;
  final String definition;
  final String category;
}

/// Content model for exactly one collapsed-by-default SectionGuide per screen/tab.
class SectionGuideContent {
  const SectionGuideContent({
    required this.id,
    required this.title,
    required this.whatItDoes,
    required this.whyItMatters,
    required this.terms,
    required this.limitations,
  });

  final String id;
  final String title;
  final String whatItDoes;
  final String whyItMatters;
  final List<GlossaryTerm> terms;
  final String limitations;
}

/// Single, uncluttered, default-closed "Bu bölüm nedir?" guide widget per screen or tab.
/// Strictly follows `docs/UX_PRINCIPLES.md`:
/// - Collapsed by default so screens stay visually calm.
/// - Exactly 4 plain Turkish headings: Ne işe yarar?, Neden yapılır?, Terimler, Sınırlar / Dikkat.
class SectionGuide extends StatefulWidget {
  const SectionGuide({super.key, required this.content});

  final SectionGuideContent content;

  @override
  State<SectionGuide> createState() => _SectionGuideState();
}

class _SectionGuideState extends State<SectionGuide> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context);
    final c = localizedSectionGuide(widget.content, l10n);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ActionChip(
          avatar: Icon(
            _expanded ? Icons.expand_less : Icons.help_outline,
            size: 18,
          ),
          label: Text(l10n.sectionGuideButton),
          onPressed: () => setState(() => _expanded = !_expanded),
        ),
        if (_expanded) ...[
          const SizedBox(height: 8),
          Card(
            color: scheme.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${c.title} · ${l10n.sectionGuideSuffix}',
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.close,
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => _expanded = false),
                        icon: const Icon(Icons.close, size: 18),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  _SectionBlock(heading: l10n.sectionGuideWhat, body: c.whatItDoes),
                  const SizedBox(height: 8),
                  _SectionBlock(heading: l10n.sectionGuideWhy, body: c.whyItMatters),
                  const SizedBox(height: 8),
                  Text(
                    l10n.sectionGuideTerms,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final t in c.terms)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: RichText(
                        text: TextSpan(
                          style: theme.textTheme.bodySmall,
                          children: [
                            TextSpan(
                              text: '${t.term}: ',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            TextSpan(text: t.definition),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  _SectionBlock(
                    heading: l10n.sectionGuideLimits,
                    body: c.limitations,
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SectionBlock extends StatelessWidget {
  const _SectionBlock({required this.heading, required this.body});

  final String heading;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          heading,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(body, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
