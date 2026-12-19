import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/guide.dart';
import '../../domain/product.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_check.dart';
import '../../domain/protocol_search.dart';
import '../common/widgets.dart';
import '../guides/guide_widgets.dart';
import 'protocol_editor.dart';
import 'share_several_screen.dart';

/// The user's protocols, grouped by condition, each checked against the
/// inventory.
class ProtocolsScreen extends ConsumerStatefulWidget {
  const ProtocolsScreen({super.key});

  @override
  ConsumerState<ProtocolsScreen> createState() => _ProtocolsScreenState();
}

class _ProtocolsScreenState extends ConsumerState<ProtocolsScreen> {
  /// Every guide shown, not only the first four.
  bool _allGuides = false;

  final _search = TextEditingController();

  /// Protocols near in meaning to the search, from the device's language
  /// model, for when words find nothing; and the search they were for.
  List<Protocol> _byMeaning = const [];
  String _meaningFor = '';
  Timer? _meaningWait;

  /// Tags to show; a protocol with any of them is shown, as on Inventory.
  final _tags = <String>{};

  @override
  void dispose() {
    _search.dispose();
    _meaningWait?.cancel();
    super.dispose();
  }

  /// After a pause in typing, asks the device's language model which
  /// protocols are near in meaning, when the words themselves find nothing.
  void _askMeaning() {
    _meaningWait?.cancel();
    final query = _search.text;
    _meaningWait = Timer(const Duration(milliseconds: 350), () async {
      final protocols = ref.read(protocolsProvider).value ?? const <Protocol>[];
      final words = searchProtocols(protocols, query);
      if (query.trim().length < 3 ||
          words.matches.isNotEmpty ||
          words.close.isNotEmpty) {
        return;
      }
      final distances = await ref
          .read(appServicesProvider)
          .meaning
          .distances(query, [
            for (final p in protocols)
              meaningText(p, alsoCalled: alsoCalledFor(p, protocols)),
          ]);
      if (!mounted || _search.text != query || distances == null) return;
      setState(() {
        _meaningFor = query;
        _byMeaning = nearestInMeaning(protocols, distances);
      });
    });
  }

  Future<void> _chooseTags(List<String> allTags) => showSheet<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The same top as the Inventory filter.
            PasSheetHeader(
              title: 'Tags',
              leadingLabel: 'Clear',
              onLeading: () {
                setState(_tags.clear);
                setSheet(() {});
              },
              trailingLabel: 'Done',
              onTrailing: () => Navigator.pop(context),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                PasSpacing.page,
                0,
                PasSpacing.page,
                PasSpacing.standard,
              ),
              child: Text(
                'For protocols and guides.',
                textAlign: TextAlign.center,
                style: PasTypography.bodySmall.copyWith(
                  color: context.pasColors.conclusionText,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                PasSpacing.page,
                0,
                PasSpacing.page,
                PasSpacing.section,
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final tag in allTags)
                    FilterChip(
                      key: ValueKey('protocol-tag-$tag'),
                      label: Text(tag),
                      selected: _tags.contains(tag),
                      onSelected: (on) {
                        setState(() => on ? _tags.add(tag) : _tags.remove(tag));
                        setSheet(() {});
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  /// The tag typed in the search, or chosen in Filter, that products
  /// have, with how many: (tag, count). Null when none do.
  (String, int)? _productTag(List<Product> products) {
    final typed = _search.text.trim().toLowerCase();
    for (final product in products) {
      for (final t in product.tags) {
        if (t.toLowerCase() == typed || _tags.contains(t)) {
          return (t, products.where((p) => p.tags.contains(t)).length);
        }
      }
    }
    return null;
  }

  /// The + menu: a protocol, a guide, or protocols from a spreadsheet.
  Future<void> _addMenu() async {
    final choice = await showSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('add-protocol'),
              leading: const Icon(Icons.description_outlined),
              title: const Text('New protocol'),
              onTap: () => Navigator.pop(context, 'protocol'),
            ),
            ListTile(
              key: const ValueKey('add-guide'),
              leading: const Icon(guideIcon),
              title: const Text('New guide'),
              subtitle: const Text('Your questions, leading to remedies'),
              onTap: () => Navigator.pop(context, 'guide'),
            ),
            ListTile(
              key: const ValueKey('import-protocols'),
              leading: const Icon(Icons.file_download_outlined),
              title: const Text('Import'),
              subtitle: const Text('Protocols written as text'),
              onTap: () => Navigator.pop(context, 'import'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'protocol':
        await startNewProtocol(context, ref);
      case 'guide':
        await startNewGuide(context, ref);
      case 'import':
        await context.push('/settings/import');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final protocols = ref.watch(protocolsProvider).value ?? const <Protocol>[];
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final viewOnly = ref.watch(viewOnlyProvider);
    final guides = ref.watch(guidesProvider).value ?? const <Guide>[];
    final allTags = {
      ...ref.watch(protocolTagsProvider),
      ...guides.expand((g) => g.tags),
    }.toList();
    _tags.retainAll(allTags);
    bool tagged(Protocol p) => _tags.isEmpty || p.tags.any(_tags.contains);
    bool guideTagged(Guide g) => _tags.isEmpty || g.tags.any(_tags.contains);
    final guideSearch = searchGuides(guides, _search.text);
    // Guides first, favorites first among them; then close ones.
    final shownGuides =
        [
          ...guideSearch.matches.where(guideTagged),
          ...guideSearch.close.where(guideTagged),
        ]..sort((a, b) {
          if (a.favorite != b.favorite) return a.favorite ? -1 : 1;
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
    final search = searchProtocols(protocols, _search.text);
    final shown = search.matches.where(tagged).toList();
    final close = [
      ...search.close,
      // Words found nothing: what the device's language model finds near.
      if (search.matches.isEmpty &&
          search.close.isEmpty &&
          _meaningFor == _search.text)
        ..._byMeaning,
    ].where(tagged).toList();
    final groups = groupByCondition(shown);
    // Favorites first, while not searching or filtering.
    final favorites = _search.text.trim().isEmpty && _tags.isEmpty
        ? (protocols.where((p) => p.favorite).toList()..sort(
            (a, b) => favoriteTitle(
              a,
            ).toLowerCase().compareTo(favoriteTitle(b).toLowerCase()),
          ))
        : const <Protocol>[];

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        bottom: largeTitle(context, 'Protocols'),
        actions: [
          if (protocols.length + guides.length > 1)
            TextButton(
              key: const ValueKey('protocols-select'),
              onPressed: () => openShareSeveral(context),
              child: const Text('Select'),
            ),
          if (!viewOnly)
            IconButton(
              key: const ValueKey('protocols-add-menu'),
              tooltip: 'Add',
              icon: const Icon(Icons.add),
              onPressed: _addMenu,
            ),
        ],
      ),
      body: protocols.isEmpty && guides.isEmpty
          ? _Empty(viewOnly: viewOnly)
          : ListView(
              key: const ValueKey('protocol-list'),
              padding: const EdgeInsets.only(bottom: PasSpacing.section),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    PasSpacing.page,
                    PasSpacing.compact,
                    PasSpacing.page,
                    0,
                  ),
                  child: TextField(
                    key: const ValueKey('protocol-search'),
                    controller: _search,
                    onChanged: (_) {
                      setState(() {});
                      _askMeaning();
                    },
                    decoration: InputDecoration(
                      hintText: guides.isEmpty
                          ? 'Search condition, remedy, tag…'
                          : 'Search guides, conditions, remedies…',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear',
                              icon: const Icon(Icons.close),
                              onPressed: () => setState(_search.clear),
                            ),
                    ),
                  ),
                ),
                if (allTags.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: PasSpacing.compact,
                    ),
                    child: Row(
                      children: [
                        TextButton.icon(
                          key: const ValueKey('protocol-filter'),
                          onPressed: () => _chooseTags(allTags),
                          icon: const Icon(Icons.filter_list, size: 18),
                          label: Text(
                            _tags.isEmpty
                                ? 'Filter'
                                : 'Filter · ${_tags.length}',
                          ),
                        ),
                        if (_tags.isNotEmpty)
                          TextButton(
                            key: const ValueKey('protocol-filter-clear'),
                            onPressed: () => setState(_tags.clear),
                            child: const Text('Clear'),
                          ),
                      ],
                    ),
                  ),
                // A tag products share too: one quiet line to them, as
                // Inventory offers a tag's protocols.
                if (_productTag(products) case final tag?)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: PasSpacing.compact,
                      ),
                      child: TextButton.icon(
                        key: const ValueKey('products-tagged'),
                        onPressed: () =>
                            context.push('/tag/${Uri.encodeComponent(tag.$1)}'),
                        icon: const Icon(Icons.chevron_right, size: 18),
                        iconAlignment: IconAlignment.end,
                        label: Text(
                          tag.$2 == 1
                              ? '1 product tagged ${tag.$1}'
                              : '${tag.$2} products tagged ${tag.$1}',
                        ),
                      ),
                    ),
                  ),
                if (shown.isEmpty && close.isEmpty && shownGuides.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(PasSpacing.section),
                    child: Text(
                      'Nothing matches.',
                      textAlign: TextAlign.center,
                      style: PasTypography.bodyStandard.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                  ),
                if (shownGuides.isNotEmpty) ...[
                  // Four at most until All, unless searching or filtering.
                  if (shownGuides.length > 4 &&
                      _search.text.trim().isEmpty &&
                      _tags.isEmpty)
                    SectionLabel(
                      'Guides',
                      key: const ValueKey('guides'),
                      trailing: TextButton(
                        key: const ValueKey('all-guides'),
                        onPressed: () =>
                            setState(() => _allGuides = !_allGuides),
                        child: Text(
                          _allGuides ? 'Fewer' : 'All ${shownGuides.length}',
                        ),
                      ),
                    )
                  else
                    const SectionLabel('Guides', key: ValueKey('guides')),
                  GuideGrid(
                    guides:
                        _allGuides ||
                            _search.text.trim().isNotEmpty ||
                            _tags.isNotEmpty
                        ? shownGuides
                        : shownGuides.take(4).toList(),
                  ),
                ],
                if (favorites.isNotEmpty) ...[
                  const SectionLabel('Favorites', key: ValueKey('favorites')),
                  CardList(
                    children: [
                      for (final protocol in favorites)
                        ProtocolRow(
                          key: ValueKey('favorite-${protocol.id}'),
                          protocol: protocol,
                          check: checkProtocol(protocol, products),
                          withCondition: true,
                          showReference: toldApartByReference(
                            favorites,
                            favoriteTitle,
                          ).contains(protocol.id),
                        ),
                    ],
                  ),
                ],
                for (final (condition, list) in groups) ...[
                  SectionLabel(condition),
                  CardList(
                    children: [
                      for (final protocol in list)
                        ProtocolRow(
                          protocol: protocol,
                          check: checkProtocol(protocol, products),
                          showReference: toldApartByReference(
                            list,
                          ).contains(protocol.id),
                        ),
                    ],
                  ),
                ],
                // Close matches: a typo, another form of a word, or a word
                // that means much the same ("muscle aches", "sore muscles").
                if (close.isNotEmpty) ...[
                  SectionLabel(
                    shown.isEmpty ? 'Close matches' : 'Also close',
                    key: const ValueKey('close-matches'),
                  ),
                  CardList(
                    children: [
                      for (final protocol in close)
                        ProtocolRow(
                          protocol: protocol,
                          check: checkProtocol(protocol, products),
                          showReference: toldApartByReference(
                            close,
                          ).contains(protocol.id),
                        ),
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}

/// Protocols whose condition, name, source, tags, notes or remedies hold
/// every word of [query]. The forgiving search comes later; this one
/// matches the start of words.

/// Protocols under each of their conditions, A to Z, and A to Z within.
List<(String, List<Protocol>)> groupByCondition(List<Protocol> protocols) {
  final groups = <String, List<Protocol>>{};
  final shown = <String, String>{};
  for (final protocol in protocols) {
    final conditions = protocol.conditions.isEmpty
        ? const ['Other']
        : protocol.conditions;
    for (final condition in conditions) {
      final key = condition.toLowerCase();
      shown.putIfAbsent(key, () => condition);
      groups.putIfAbsent(key, () => []).add(protocol);
    }
  }
  final keys = groups.keys.toList()..sort();
  return [
    for (final key in keys)
      (
        shown[key]!,
        groups[key]!..sort(
          (a, b) => protocolTitle(
            a,
          ).toLowerCase().compareTo(protocolTitle(b).toLowerCase()),
        ),
      ),
  ];
}

/// What a protocol's row is called under its condition: its source, else
/// its first remedies ("Belladonna, Aconite…"), so
/// several for one condition can be told apart.
String protocolTitle(Protocol p) {
  if (p.source case final title?) return title;
  final names = [for (final r in p.remedies) r.name ?? r.writtenName];
  if (names.isEmpty) return 'Protocol';
  return names.length > 2 ? '${names.take(2).join(', ')}…' : names.join(', ');
}

/// A favorite's row says what it is for too: "Fever · Banerji".
String favoriteTitle(Protocol p) =>
    [p.conditions.join(', '), ?p.source].join(' · ');

/// The protocols in [list] that would look the same by [title] (two from
/// one source for one condition) and have a reference to tell them apart:
/// only these show it, so every other row stays as it is.
Set<String> toldApartByReference(
  List<Protocol> list, [
  String Function(Protocol) title = protocolTitle,
]) {
  final counts = <String, int>{};
  for (final p in list) {
    final key = title(p).toLowerCase();
    counts[key] = (counts[key] ?? 0) + 1;
  }
  return {
    for (final p in list)
      if ((counts[title(p).toLowerCase()] ?? 0) > 1 &&
          (p.reference?.trim().isNotEmpty ?? false))
        p.id,
  };
}

/// "3 lines · 6 remedies", or "2 remedies" for one line.
String protocolShape(Protocol p) {
  final remedies = p.remedies.length;
  final parts = [
    if (p.lines.length > 1) '${p.lines.length} lines',
    '$remedies ${remedies == 1 ? 'remedy' : 'remedies'}',
  ];
  return parts.join(' · ');
}

/// A protocol in a list, under its condition's heading: a plum book, what
/// tells it apart (its name, else its source, else its first remedies),
/// then its shape, tags and anything to confirm. Where no heading says the
/// condition (Favorites), its title says it too: "Fever · Banerji".
///
/// What is on hand shows on the protocol itself, per line or option:
/// across a whole protocol, or several, a count would mislead (an If… or
/// an Or needs only some of its remedies).
class ProtocolRow extends StatelessWidget {
  const ProtocolRow({
    required this.protocol,
    required this.check,
    this.withCondition = false,
    this.showTags = true,
    this.showReference = false,
    super.key,
  });

  final Protocol protocol;
  final ProtocolCheck check;

  /// Its reference on a line of its own, cut to fit: where another row
  /// would read the same ([toldApartByReference]).
  final bool showReference;

  /// Off on a tag's page, where the tag is the heading.
  final bool showTags;

  /// Led by its conditions, where no heading says them.
  final bool withCondition;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final aurum = context.aurum;
    final detail = [
      protocolShape(protocol),
      if (showTags) ...protocol.tags,
      ?check.toConfirm,
    ].join(' · ');
    return InkWell(
      key: withCondition ? null : ValueKey('protocol-${protocol.id}'),
      onTap: () => context.push('/protocol/${protocol.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: PasSpacing.standard,
          vertical: PasSpacing.standard,
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: aurum.protocolsTint,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(
                Icons.menu_book_outlined,
                size: 19,
                color: aurum.protocols,
              ),
            ),
            const SizedBox(width: PasSpacing.standard),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    withCondition
                        ? favoriteTitle(protocol)
                        : protocolTitle(protocol),
                    style: PasTypography.bodyLarge.copyWith(
                      color: colors.evidenceText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (showReference)
                    Text(
                      protocol.reference!.trim(),
                      key: ValueKey('protocol-reference-${protocol.id}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: PasTypography.bodySmall.copyWith(
                        color: colors.evidenceText,
                      ),
                    ),
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    style: PasTypography.bodySmall.copyWith(
                      color: colors.conclusionText,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: colors.conclusionText),
          ],
        ),
      ),
    );
  }
}

class _Empty extends ConsumerWidget {
  const _Empty({required this.viewOnly});

  final bool viewOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    // As PasEmptyState lays it out (Inventory, Locations), with keyed
    // buttons of its own.
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(PasSpacing.section),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.menu_book_outlined,
              size: 40,
              color: colors.secondaryAction,
            ),
            const SizedBox(height: PasSpacing.comfortable),
            Text(
              'No protocols yet',
              textAlign: TextAlign.center,
              style: PasTypography.title.copyWith(color: colors.evidenceText),
            ),
            const SizedBox(height: PasSpacing.compact),
            Text(
              'Keep your own protocols and guides here, checked against your '
              'inventory.',
              textAlign: TextAlign.center,
              style: PasTypography.bodyStandard.copyWith(
                color: colors.secondaryAction,
              ),
            ),
            if (!viewOnly) ...[
              const SizedBox(height: PasSpacing.comfortable),
              FilledButton(
                key: const ValueKey('empty-add-protocol'),
                onPressed: () => startNewProtocol(context, ref),
                child: const Text('Add a protocol'),
              ),
              const SizedBox(height: PasSpacing.compact),
              TextButton(
                key: const ValueKey('empty-add-guide'),
                onPressed: () => startNewGuide(context, ref),
                child: const Text('Make a guide'),
              ),
              TextButton(
                key: const ValueKey('empty-import-protocols'),
                onPressed: () => context.push('/settings/import'),
                child: const Text('Import'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
