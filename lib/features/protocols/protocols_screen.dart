import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/condition_type.dart';
import '../../domain/guide.dart';
import '../../domain/inventory_filter.dart';
import '../../domain/product.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_check.dart';
import '../../domain/protocol_search.dart';
import '../common/az_index.dart';
import '../common/split_layout.dart';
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

  /// The list, for the A–Z index: a letter jumps to its first condition.
  final _scroll = ScrollController();
  late final _jumper = AzJumper(_scroll);
  final _letterKeys = <String, GlobalKey>{};

  /// Protocols near in meaning to the search, from the device's language
  /// model, for when words find nothing; and the search they were for.
  List<Protocol> _byMeaning = const [];
  String _meaningFor = '';
  Timer? _meaningWait;

  /// Tags to show; a protocol with any of them is shown, as on Inventory.
  final _tags = <String>{};

  /// Conditions the user opened or closed, by name in lowercase: true for
  /// open. The rest are open, or closed with more than [_openUpTo].
  Map<String, bool> _open = {};

  /// Up to this many conditions, all start open; with more, closed.
  static const _openUpTo = 10;

  @override
  void initState() {
    super.initState();
    unawaited(_restoreOpen());
  }

  Future<void> _restoreOpen() async {
    final raw = await ref.read(repositoryProvider).setting(openConditionsKey);
    if (raw == null || !mounted) return;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      setState(
        () => _open = {for (final e in map.entries) e.key: e.value == true},
      );
    } on FormatException {
      // Unreadable: every condition as it starts.
    }
  }

  void _setOpen(String condition, bool open) {
    setState(() => _open[condition.toLowerCase()] = open);
    unawaited(
      ref
          .read(repositoryProvider)
          .setSetting(openConditionsKey, jsonEncode(_open)),
    );
  }

  /// Every condition in [groups] opened or closed, kept as one.
  void _setAllOpen(List<ConditionGroup> groups, bool open) {
    setState(() {
      for (final g in groups) {
        _open[g.name.toLowerCase()] = open;
      }
    });
    unawaited(
      ref
          .read(repositoryProvider)
          .setSetting(openConditionsKey, jsonEncode(_open)),
    );
  }

  /// A condition heading's menu, on a long press: rename it, or move it
  /// under another. Only where the protocols can be changed.
  Future<void> _conditionMenu(ConditionGroup group) async {
    unawaited(HapticFeedback.mediumImpact());
    final all = ref.read(protocolsProvider).value ?? const <Protocol>[];
    final others = [
      for (final g in groupConditions(all, protocolTitle))
        if (g.name.toLowerCase() != group.name.toLowerCase()) g,
    ];
    final choice = await showSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('condition-rename'),
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Rename'),
              onTap: () => Navigator.pop(context, 'rename'),
            ),
            if (others.isNotEmpty)
              ListTile(
                key: const ValueKey('condition-move'),
                enabled: !group.hasTypes,
                leading: const Icon(Icons.subdirectory_arrow_right),
                title: const Text('Move Under'),
                // Why it is greyed: a type goes one level only.
                subtitle: group.hasTypes
                    ? const Text('Unavailable when it has types')
                    : null,
                onTap: () => Navigator.pop(context, 'move'),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'rename':
        await _rename(group);
      case 'move':
        await _move(group, others);
    }
  }

  Future<void> _rename(ConditionGroup group) async {
    final name = await askText(
      context,
      title: 'Rename condition',
      initial: group.name,
      action: 'Rename',
    );
    if (name == null || !mounted || name == group.name) return;
    if (name.contains(RegExp('[›>]'))) {
      showMessage(context, 'To make it a type, use Move Under.');
      return;
    }
    final service = ref.read(protocolServiceProvider);
    final before = await service.renameCondition(group.name, name);
    final open = _open.remove(group.name.toLowerCase());
    if (open != null) _setOpen(name, open);
    if (!mounted) return;
    showMessage(
      context,
      'Renamed $name',
      onUndo: () => unawaited(service.restore(before)),
    );
  }

  Future<void> _move(ConditionGroup group, List<ConditionGroup> others) async {
    final under = await showSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PasSheetHeader(
              title: 'Move Under',
              leadingLabel: 'Cancel',
              onLeading: () => Navigator.pop(context),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final g in others)
                    ListTile(
                      key: ValueKey('move-under-${g.name.toLowerCase()}'),
                      title: Text(g.name),
                      subtitle: Text(
                        '${g.name} $typeMark ${group.name}',
                        style: PasTypography.bodySmall.copyWith(
                          color: context.pasColors.conclusionText,
                        ),
                      ),
                      trailing: Text(
                        '${g.entries.length}',
                        style: PasTypography.bodyStandard.copyWith(
                          color: context.pasColors.conclusionText,
                        ),
                      ),
                      onTap: () => Navigator.pop(context, g.name),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (under == null || !mounted) return;
    final service = ref.read(protocolServiceProvider);
    final before = await service.moveCondition(group.name, under);
    if (!mounted) return;
    showMessage(
      context,
      'Moved under $under',
      onUndo: () => unawaited(service.restore(before)),
    );
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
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
    final groups = groupConditions(shown, protocolTitle);
    // From [azIndexFrom] conditions, an A–Z index, as on Inventory.
    final letters = azLetters(groups.map((g) => g.name), count: groups.length);
    // Searching or filtering shows everything found.
    final finding = _search.text.trim().isNotEmpty || _tags.isNotEmpty;
    bool isOpen(ConditionGroup g) =>
        finding || (_open[g.name.toLowerCase()] ?? groups.length <= _openUpTo);
    // Expand All or Collapse All, with conditions to open or close. A
    // search shows everything found open.
    final canFold = !finding && groups.length > 1;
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
        leading: sidebarButton(context),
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
          : Column(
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
                if (allTags.isNotEmpty || canFold)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: PasSpacing.compact,
                    ),
                    child: Row(
                      children: [
                        if (allTags.isNotEmpty)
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
                        const Spacer(),
                        // For the whole list, so here rather than on a
                        // heading: Collapse All while any is open.
                        if (canFold)
                          TextButton(
                            key: const ValueKey('conditions-fold'),
                            onPressed: () =>
                                _setAllOpen(groups, !groups.any(isOpen)),
                            child: Text(
                              groups.any(isOpen)
                                  ? 'Collapse All'
                                  : 'Expand All',
                            ),
                          ),
                      ],
                    ),
                  ),
                Expanded(
                  child: _list(
                    letters: letters,
                    groups: groups,
                    children: [
                      // How many, as Inventory shows it: under search and Filter.
                      // While searching or filtering, how many are found.
                      if (shown.isNotEmpty ||
                          close.isNotEmpty ||
                          shownGuides.isNotEmpty)
                        CountLine(
                          [
                            if (protocols.isNotEmpty)
                              // Everything listed, the close ones too.
                              countOf(
                                shown.length + close.length,
                                protocols.length,
                                'protocol',
                                'protocols',
                              ),
                            if (guides.isNotEmpty)
                              countOf(
                                shownGuides.length,
                                guides.length,
                                'guide',
                                'guides',
                              ),
                          ].join(' · '),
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
                              onPressed: () => openPage(
                                context,
                                '/tag/${Uri.encodeComponent(tag.$1)}',
                              ),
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
                                _allGuides
                                    ? 'Fewer'
                                    : 'All ${shownGuides.length}',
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
                        const SectionLabel(
                          'Favorites',
                          key: ValueKey('favorites'),
                        ),
                        CardList(
                          children: [
                            for (final protocol in favorites)
                              ProtocolRow(
                                key: ValueKey('favorite-${protocol.id}'),
                                protocol: protocol,
                                check: checkProtocol(protocol, products),
                                withCondition: true,
                              ),
                          ],
                        ),
                      ],
                      for (final (i, group) in groups.indexed) ...[
                        // The first of its letter is where the index lands.
                        _lettered(
                          first:
                              letters.isNotEmpty &&
                              (i == 0 ||
                                  indexLetter(groups[i - 1].name) !=
                                      indexLetter(group.name)),
                          letter: indexLetter(group.name),
                          child: ConditionHeading(
                            key: ValueKey(
                              'condition-${group.name.toLowerCase()}',
                            ),
                            group: group,
                            open: isOpen(group),
                            onToggle: finding
                                ? null
                                : () => _setOpen(group.name, !isOpen(group)),
                            onMenu: viewOnly
                                ? null
                                : () => _conditionMenu(group),
                          ),
                        ),
                        if (isOpen(group))
                          CardList(
                            children: [
                              for (final entry in group.entries)
                                ProtocolRow(
                                  protocol: entry.protocol,
                                  type: entry.type,
                                  heading: group.name,
                                  check: checkProtocol(
                                    entry.protocol,
                                    products,
                                  ),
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
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _lettered({
    required bool first,
    required String letter,
    required Widget child,
  }) => first
      ? KeyedSubtree(
          key: _letterKeys.putIfAbsent(letter, GlobalKey.new),
          child: child,
        )
      : child;

  /// The list under search and Filter, with the A–Z index over its right
  /// edge when there are [letters].
  Widget _list({
    required List<String> letters,
    required List<ConditionGroup> groups,
    required List<Widget> children,
  }) {
    final list = ListView(
      key: const ValueKey('protocol-list'),
      controller: _scroll,
      padding: EdgeInsets.only(
        bottom: PasSpacing.section,
        right: letters.isEmpty ? 0 : azIndexRoom,
      ),
      children: children,
    );
    if (letters.isEmpty) return list;
    void jumpTo(String letter) {
      final at = groups.indexWhere((g) => indexLetter(g.name) == letter);
      if (at < 0) return;
      unawaited(
        _jumper.jump(
          letter,
          key: _letterKeys.putIfAbsent(letter, GlobalKey.new),
          fraction: at / groups.length,
          mounted: () => mounted,
        ),
      );
    }

    return AzIndexed(
      list: list,
      letters: letters,
      onLetter: (letter) {
        _jumper.tapped();
        jumpTo(letter);
      },
      onDrag: jumpTo,
    );
  }
}

/// A condition's heading on the list: tap it to open or close it. Its gold
/// chevron leads, so it is not taken for a row's ›, which opens a page.
/// Closed, its types show on one line under it, as a repertory's index.
/// Pressed and held, its menu: Rename, Move Under.
class ConditionHeading extends StatelessWidget {
  const ConditionHeading({
    required this.group,
    required this.open,
    this.onToggle,
    this.onMenu,
    super.key,
  });

  final ConditionGroup group;
  final bool open;

  /// Null while searching, when everything found shows.
  final VoidCallback? onToggle;

  /// Its menu on a long press; null when it would have nothing in it.
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final count = group.entries.length;
    final types = group.types;
    // Its count in line with the rows' chevrons.
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PasSpacing.compact,
        PasSpacing.standard,
        PasSpacing.page + PasSpacing.comfortable - PasSpacing.tight,
        0,
      ),
      child: Semantics(
        header: true,
        button: onToggle != null,
        expanded: onToggle == null ? null : open,
        label:
            '${group.name}, $count '
            '${count == 1 ? 'protocol' : 'protocols'}',
        customSemanticsActions: {
          CustomSemanticsAction(label: 'More for ${group.name}'): ?onMenu,
        },
        excludeSemantics: true,
        child: InkWell(
          key: ValueKey('condition-heading-${group.name.toLowerCase()}'),
          onTap: onToggle,
          onLongPress: onMenu,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              PasSpacing.tight,
              PasSpacing.compact,
              PasSpacing.tight,
              PasSpacing.compact,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (onToggle != null) ...[
                      AnimatedRotation(
                        turns: open ? 0.25 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: Icon(
                          Icons.chevron_right,
                          size: 24,
                          color: colors.primaryAction,
                        ),
                      ),
                      const SizedBox(width: PasSpacing.tight),
                    ],
                    Expanded(
                      child: Text(
                        group.name,
                        style: PasTypography.title.copyWith(
                          fontSize: 20,
                          color: colors.evidenceText,
                        ),
                      ),
                    ),
                    const SizedBox(width: PasSpacing.tight),
                    Text(
                      '$count',
                      style: PasTypography.bodySmall.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                  ],
                ),
                if (!open && types.isNotEmpty)
                  Padding(
                    // Under the name, past the chevron.
                    padding: EdgeInsets.only(
                      top: 2,
                      left: onToggle == null ? 0 : 24 + PasSpacing.tight,
                    ),
                    child: TypesPreview(
                      types,
                      key: ValueKey(
                        'condition-types-${group.name.toLowerCase()}',
                      ),
                      style: PasTypography.bodySmall.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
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

/// "3 lines · 6 remedies", or "2 remedies" for one line.
String protocolShape(Protocol p) {
  final remedies = p.remedies.length;
  final parts = [
    if (p.lines.length > 1) '${p.lines.length} lines',
    '$remedies ${remedies == 1 ? 'remedy' : 'remedies'}',
  ];
  return parts.join(' · ');
}

/// A protocol in a list: a plum book, what it is for as its title (its
/// type under a heading, else its condition, even where the heading says
/// it too, so every row reads the same way), then what tells it apart
/// (its source, else its first remedies) with its reference, then its
/// shape, tags and anything to confirm. Where no heading says the
/// condition (Favorites, a tag, close matches), the title is its
/// conditions in full: "Cough › Gagging".
///
/// What is on hand shows on the protocol itself, per line or option:
/// across a whole protocol, or several, a count would mislead (an If or
/// an Or needs only some of its remedies).
class ProtocolRow extends StatelessWidget {
  const ProtocolRow({
    required this.protocol,
    required this.check,
    this.withCondition = false,
    this.showTags = true,
    this.type,
    this.heading,
    super.key,
  });

  final Protocol protocol;

  /// Its type under the heading ("Gagging", under Cough): then the type is
  /// its title.
  final String? type;

  /// The condition heading it is under, its title when it has no type.
  final String? heading;
  final ProtocolCheck check;

  /// Off on a tag's page, where the tag is the heading.
  final bool showTags;

  /// Led by its conditions, where no heading says them.
  final bool withCondition;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    // With no condition (under Other), what tells it apart is its title.
    final forSomething = protocol.conditions.isNotEmpty;
    final title = !forSomething
        ? protocolTitle(protocol)
        : type ??
              (withCondition ? null : heading) ??
              protocol.conditions.join(', ');
    // Its remedies are not counted: nothing to act on in the list.
    final detail = [
      if (protocol.lines.length > 1) '${protocol.lines.length} lines',
      if (showTags) ...protocol.tags,
      ?check.toConfirm,
    ].join(' · ');
    return SplitSelected(
      path: '/protocol/${protocol.id}',
      row: true,
      child: InkWell(
        key: withCondition ? null : ValueKey('protocol-${protocol.id}'),
        onTap: () => openPage(context, '/protocol/${protocol.id}'),
        child: Padding(
          // No icon: every row here is a protocol.
          padding: const EdgeInsets.symmetric(
            horizontal: PasSpacing.comfortable,
            vertical: PasSpacing.standard,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      key: ValueKey('protocol-title-${protocol.id}'),
                      style: PasTypography.bodyLarge.copyWith(
                        color: colors.evidenceText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    // What it is from, and where exactly when given: quiet,
                    // one line, cut to fit.
                    if ([
                          if (forSomething) protocolTitle(protocol),
                          if (protocol.reference?.trim() case final r?
                              when r.isNotEmpty)
                            r,
                        ].join(' · ')
                        case final reference when reference.isNotEmpty)
                      Text(
                        reference,
                        key: ValueKey('protocol-reference-${protocol.id}'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: PasTypography.bodySmall.copyWith(
                          color: colors.conclusionText,
                        ),
                      ),
                    if (detail.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        detail,
                        style: PasTypography.bodySmall.copyWith(
                          color: colors.conclusionText,
                        ),
                      ),
                    ],
                  ],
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
