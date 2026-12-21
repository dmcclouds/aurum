import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../common/form_rows.dart';
import '../common/widgets.dart';
import 'help_content.dart';

/// Help: a search field, then the topics in groups. Each topic opens a
/// page of its own.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final results = searchHelp(_query);
    final searching = _query.trim().isNotEmpty;
    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(bottom: largeTitle(context, 'Help')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: PasSpacing.section),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PasSpacing.page,
              PasSpacing.tight,
              PasSpacing.page,
              0,
            ),
            child: CupertinoSearchTextField(
              key: const ValueKey('help-search'),
              controller: _search,
              placeholder: 'Search Help',
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          if (!searching)
            for (final (group, titles) in helpGroups)
              FormSection(
                title: group,
                rows: [
                  for (final title in titles)
                    _TopicRow(title, key: ValueKey('help-topic-$title')),
                ],
              )
          else if (results.isEmpty)
            Padding(
              padding: const EdgeInsets.all(PasSpacing.generous),
              child: Text(
                'No results for “${_query.trim()}”',
                textAlign: TextAlign.center,
                style: PasTypography.bodyStandard.copyWith(
                  color: colors.conclusionText,
                ),
              ),
            )
          else
            FormSection(
              key: const ValueKey('help-results'),
              title: results.length == 1
                  ? '1 result'
                  : '${results.length} results',
              rows: [
                for (final (section, paragraph) in results)
                  InkWell(
                    onTap: () => _open(context, section.title),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: PasSpacing.comfortable,
                        vertical: PasSpacing.standard,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            section.title,
                            style: PasTypography.bodySmall.copyWith(
                              color: colors.primaryAction,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            helpExample(paragraph) ?? paragraph,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: PasTypography.bodyStandard.copyWith(
                              color: colors.evidenceText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

void _open(BuildContext context, String title) =>
    context.push('/settings/help/${Uri.encodeComponent(title)}');

/// A topic's icon, on a tile in its area's colour as in Settings.
Widget _topicTile(BuildContext context, String title) => switch (title) {
  'Adding a remedy' => IconTile.gold(context, Icons.edit_outlined),
  'Combinations' => IconTile.gold(context, Icons.join_inner),
  'Potencies' => IconTile.gold(context, Icons.water_drop_outlined),
  'How many, and where' => IconTile.gold(context, Icons.inventory_2_outlined),
  'Locations and cases' => IconTile.teal(context, Icons.place_outlined),
  'Kits' => IconTile.teal(context, Icons.grid_view),
  'To Buy' => IconTile.gold(context, Icons.shopping_basket_outlined),
  'Finding things' => IconTile.gold(context, Icons.search),
  'Changing and deleting' => IconTile.gold(context, Icons.edit_note),
  'Protocols' => IconTile.plum(context, Icons.menu_book_outlined),
  'Guides' => IconTile.plum(context, Icons.alt_route),
  'Protocols as text' => IconTile.plum(context, Icons.notes),
  'iCloud' => IconTile.teal(context, Icons.cloud_outlined),
  'Sharing with family' => IconTile.teal(context, Icons.people_outline),
  'Import and export' => IconTile.gold(context, Icons.file_download_outlined),
  'Privacy' => IconTile.grey(context, Icons.lock_outline),
  'On iPad' => IconTile.grey(context, Icons.tablet_mac_outlined),
  'Light and dark' => IconTile.grey(context, Icons.light_mode_outlined),
  'Free and Pro' => IconTile.gold(context, Icons.star_outline),
  _ => IconTile.grey(context, Icons.info_outline),
};

class _TopicRow extends StatelessWidget {
  const _TopicRow(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return InkWell(
      onTap: () => _open(context, title),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: PasSpacing.comfortable,
            vertical: PasSpacing.compact,
          ),
          child: Row(
            children: [
              _topicTile(context, title),
              const SizedBox(width: PasSpacing.standard),
              Expanded(
                child: Text(
                  title,
                  style: PasTypography.bodyLarge.copyWith(
                    color: colors.evidenceText,
                  ),
                ),
              ),
              Icon(Icons.chevron_right, color: colors.conclusionText),
            ],
          ),
        ),
      ),
    );
  }
}

/// One topic: its title, its paragraphs, then topics to read next.
class HelpTopicScreen extends StatelessWidget {
  const HelpTopicScreen({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final section = helpSection(title);
    final related = helpRelated[title] ?? const <String>[];
    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(bottom: largeTitle(context, title)),
      body: ListView(
        key: const ValueKey('help-topic-page'),
        padding: const EdgeInsets.only(bottom: PasSpacing.section),
        children: [
          for (final paragraph in section?.paragraphs ?? const <String>[])
            if (helpExample(paragraph) case final example?)
              _Example(example)
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  PasSpacing.page,
                  PasSpacing.compact,
                  PasSpacing.page,
                  PasSpacing.tight,
                ),
                child: Text(
                  paragraph,
                  style: PasTypography.bodyLarge.copyWith(
                    color: colors.evidenceText,
                    height: 1.45,
                  ),
                ),
              ),
          if (related.isNotEmpty)
            FormSection(
              title: 'Related',
              rows: [
                for (final other in related)
                  _TopicRow(other, key: ValueKey('help-related-$other')),
              ],
            ),
        ],
      ),
    );
  }
}

/// An example as it is written in a file: in a fixed-width face, on a
/// tinted card, scrolling sideways when a line is long.
class _Example extends StatelessWidget {
  const _Example(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PasSpacing.page,
        PasSpacing.tight,
        PasSpacing.page,
        PasSpacing.compact,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: colors.primarySurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.divider),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(PasSpacing.standard),
          child: Text(
            text,
            style: PasTypography.bodyStandard.copyWith(
              color: colors.evidenceText,
              fontFamily: 'Menlo',
              fontFamilyFallback: const ['Courier', 'monospace'],
              height: 1.5,
            ),
          ),
        ),
      ),
    );
  }
}
