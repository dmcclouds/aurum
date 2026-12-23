import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/inventory_filter.dart';
import '../../domain/potency.dart';
import '../../domain/product.dart';
import '../common/split_layout.dart';
import '../common/widgets.dart';
import '../product/quick_actions.dart';

/// One card per remedy, with a chip for each potency, lowest first; a
/// potency with none left is marked out. Tapping a card opens the remedy's page.
/// From [indexFrom] remedies on, an A–Z index down the right edge jumps to
/// a letter, as in Contacts, and its last mark, [endMark], to the
/// Combinations below the remedies, when there are any.
class RemedyList extends ConsumerStatefulWidget {
  const RemedyList({required this.products, this.header, super.key});

  final List<Product> products;

  /// Shown above the first card: the count line.
  final Widget? header;

  /// Fewer remedies than this scroll easily, so show no index.
  static const indexFrom = 30;

  /// The index's last mark, only when a combination is held: to
  /// Combinations (a mix, as protocols write it).
  static const endMark = '+';

  @override
  ConsumerState<RemedyList> createState() => _RemedyListState();
}

class _RemedyListState extends ConsumerState<RemedyList> {
  final _scroll = ScrollController();
  final _keys = <String, GlobalKey>{};

  /// On Combinations, where [RemedyList.endMark] lands.
  final _endKey = GlobalKey();
  String? _current;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  GlobalKey _keyFor(String name) => _keys.putIfAbsent(name, GlobalKey.new);

  /// Scrolls to the first remedy filed under [letter]. The list builds only
  /// what is near the screen, so this jumps to an estimate first, then
  /// settles on the card once it is built.
  Future<void> _jumpTo(String letter, List<RemedyGroup> groups) async {
    if (letter == _current) return;
    _current = letter;
    unawaited(HapticFeedback.selectionClick());
    final end = letter == RemedyList.endMark;
    final index = end
        ? groups.length
        : groups.indexWhere((g) => indexLetter(g.name) == letter);
    if (index < 0) return;
    final key = end ? _endKey : _keyFor(groups[index].name);
    for (var attempt = 0; attempt < 4; attempt++) {
      final target = key.currentContext;
      if (target != null && target.mounted) {
        await Scrollable.ensureVisible(target);
        return;
      }
      if (!_scroll.hasClients) return;
      final position = _scroll.position;
      final whole = position.maxScrollExtent + position.viewportDimension;
      _scroll.jumpTo(
        (whole * index / groups.length).clamp(0.0, position.maxScrollExtent),
      );
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final index = remedyIndex(widget.products);
    final groups = index.remedies;
    // Combinations and other products after the remedies, each on its own.
    final sections = [
      if (index.combinations.isNotEmpty)
        ('Combinations', 'combinations', index.combinations),
      if (index.others.isNotEmpty) ('Other products', 'others', index.others),
    ];
    final header = widget.header;
    final extra = header == null ? 0 : 1;
    final letters = groups.length < RemedyList.indexFrom
        ? <String>[]
        : {for (final g in groups) indexLetter(g.name)}.toList();
    // # (numbers and symbols) sorts last, as in Contacts.
    if (letters.remove('#')) letters.add('#');
    if (letters.isNotEmpty && index.combinations.isNotEmpty) {
      letters.add(RemedyList.endMark);
    }
    final list = ListView.builder(
      key: const ValueKey('remedy-list'),
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: PasSpacing.section),
      itemCount: groups.length + extra + sections.length,
      itemBuilder: (context, index) {
        if (index < extra) return header!;
        if (index >= groups.length + extra) {
          final at = index - groups.length - extra;
          final (title, key, products) = sections[at];
          final section = _ProductSection(
            key: ValueKey('section-$key'),
            title: title,
            products: products,
            indexed: letters.isNotEmpty,
          );
          return key == 'combinations'
              ? KeyedSubtree(key: _endKey, child: section)
              : section;
        }
        final at = index - extra;
        final group = groups[at];
        // The first of its letter carries the letter, as in the Products
        // view; a jump from the index lands on it.
        final letter = indexLetter(group.name);
        final first = at == 0 || indexLetter(groups[at - 1].name) != letter;
        final card = Padding(
          padding: EdgeInsets.fromLTRB(
            PasSpacing.page,
            0,
            // Room for the index beside the cards.
            letters.isEmpty ? PasSpacing.page : PasSpacing.page + 14,
            PasSpacing.compact,
          ),
          child: SplitSelected(
            path: '/remedy/${Uri.encodeComponent(group.name)}',
            child: RemedyCard(
              key: ValueKey('remedy-${group.name}'),
              group: group,
              onTap: () => openPage(
                context,
                '/remedy/${Uri.encodeComponent(group.name)}',
              ),
            ),
          ),
        );
        if (!first) return KeyedSubtree(key: _keyFor(group.name), child: card);
        return Column(
          key: _keyFor(group.name),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [LetterHeading(letter), card],
        );
      },
    );
    if (letters.isEmpty) return list;
    return Stack(
      children: [
        list,
        Positioned(
          top: 0,
          bottom: PasSpacing.section,
          right: 0,
          child: _AzIndex(
            letters: letters,
            onLetter: (letter) {
              _current = null;
              _jumpTo(letter, groups);
            },
            onDrag: (letter) => _jumpTo(letter, groups),
          ),
        ),
      ],
    );
  }
}

/// The letters down the right edge: tap one, or drag along them.
class _AzIndex extends StatelessWidget {
  const _AzIndex({
    required this.letters,
    required this.onLetter,
    required this.onDrag,
  });

  final List<String> letters;
  final ValueChanged<String> onLetter;
  final ValueChanged<String> onDrag;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return LayoutBuilder(
      builder: (context, constraints) {
        String at(double dy) {
          final i = (dy / constraints.maxHeight * letters.length).floor();
          return letters[i.clamp(0, letters.length - 1)];
        }

        return Semantics(
          label: 'Index, A to Z',
          child: GestureDetector(
            key: const ValueKey('az-index'),
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: (d) => onDrag(at(d.localPosition.dy)),
            onVerticalDragUpdate: (d) => onDrag(at(d.localPosition.dy)),
            child: SizedBox(
              width: 28,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final letter in letters)
                    Flexible(
                      child: Semantics(
                        button: true,
                        label: letter == RemedyList.endMark
                            ? 'Jump to Combinations'
                            : 'Jump to $letter',
                        excludeSemantics: true,
                        child: InkWell(
                          key: ValueKey('az-$letter'),
                          onTap: () => onLetter(letter),
                          child: SizedBox(
                            width: 28,
                            height: 18,
                            child: Center(
                              child: Text(
                                letter,
                                style: PasTypography.caption.copyWith(
                                  color: colors.primaryAction,
                                  fontWeight: FontWeight.w700,
                                  height: 1,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class RemedyCard extends StatelessWidget {
  const RemedyCard({required this.group, required this.onTap, super.key});

  final RemedyGroup group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    // Bottles of the remedy, filled; potencies only inside a combination,
    // outlined with a diamond: they are not bottles of it.
    final held = group.potencyCounts;
    final inCombinations = group.inCombinationsOnly;
    final pills =
        [
          for (final MapEntry(key: potency, value: count) in held.entries)
            (potency, count, false),
          for (final potency in inCombinations) (potency, 0, true),
        ]..sort((a, b) {
          final (pa, pb) = (a.$1, b.$1);
          if (pa == null) return pb == null ? 0 : 1;
          if (pb == null) return -1;
          return pa.compareTo(pb);
        });

    // With no potency to show, say what it is instead: "Hyland's · Mother
    // tincture · 30 ml", or how many kinds when they differ.
    final details = {
      for (final p in group.products)
        if (p.detailLine.isNotEmpty) p.detailLine,
    };
    final summary = details.length == 1
        ? details.first
        : '${group.products.length} kinds';

    return FlatCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  group.name,
                  style: PasTypography.bodyLarge.copyWith(
                    color: colors.evidenceText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              // None of its own (only in combinations): no count.
              if (group.quantity > 0)
                Text(
                  '${group.quantity}',
                  semanticsLabel: productsLabel(group.quantity),
                  style: PasTypography.bodySmall.copyWith(
                    color: colors.conclusionText,
                  ),
                ),
              Icon(Icons.chevron_right, color: colors.conclusionText),
            ],
          ),
          if (pills.isNotEmpty) ...[
            const SizedBox(height: PasSpacing.compact),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (potency, count, inCombination) in pills)
                  PotencyPill(
                    potency: potency,
                    count: count,
                    inCombination: inCombination,
                  ),
              ],
            ),
          ] else if (details.isNotEmpty) ...[
            const SizedBox(height: PasSpacing.tight),
            Text(
              summary,
              style: PasTypography.bodySmall.copyWith(
                color: colors.conclusionText,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// "1 product", "6 products": every bottle counts, quantity included.
String productsLabel(int count) => count == 1 ? '1 product' : '$count products';

class PotencyPill extends StatelessWidget {
  const PotencyPill({
    required this.potency,
    required this.count,
    this.inCombination = false,
    super.key,
  });

  /// Every potency looks the same: the label says which. Null only for a
  /// combination that gives none.
  final Potency? potency;

  /// Held only inside a combination: outlined in gold, with a diamond.
  final bool inCombination;

  /// How many; 0 marks it out, with a dot.
  final int count;
  @override
  Widget build(BuildContext context) {
    final aurum = context.aurum;
    final out = count == 0 && !inCombination;
    // Mother tincture is written Ø, as in the materia medica.
    final label = potency?.label;
    final isTincture = potency?.scale == PotencyScale.motherTincture;
    final shown = isTincture ? 'Ø' : label;
    final ink = inCombination
        ? context.pasColors.primaryAction
        : aurum.potencyInk;
    final text = inCombination
        ? [?shown, '◆'].join(' ')
        : count > 1
        ? '$shown ×$count'
        : shown!;
    return Semantics(
      label: [
        if (isTincture) 'Mother tincture' else ?label,
        if (out) 'out',
        if (count > 1) '$count',
        if (inCombination) 'in a combination',
      ].join(', '),
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: inCombination ? 8.5 : 10,
          vertical: inCombination ? 3.5 : 5,
        ),
        decoration: BoxDecoration(
          color: inCombination ? null : aurum.potencyTint,
          border: inCombination ? Border.all(color: ink, width: 1.5) : null,
          borderRadius: PasRadius.pillRadius,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (out) ...[
              Container(
                key: const ValueKey('pill-dot-out'),
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: aurum.empty,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
            ],
            Text(
              text,
              style: PasTypography.label.copyWith(
                color: ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Combinations, or other products, after the remedies: a row for each,
/// with its badge, opening the product.
class _ProductSection extends ConsumerWidget {
  const _ProductSection({
    required this.title,
    required this.products,
    required this.indexed,
    super.key,
  });

  final String title;
  final List<Product> products;

  /// The letters run down the right: leave them room.
  final bool indexed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final tree = ref.watch(locationTreeProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(title),
        Padding(
          padding: EdgeInsets.fromLTRB(
            PasSpacing.page,
            0,
            indexed ? PasSpacing.page + 14 : PasSpacing.page,
            PasSpacing.compact,
          ),
          child: FlatCard(
            padding: EdgeInsets.zero,
            child: ClipRRect(
              // Inside the card's 1-point border, so a tint meets it at the corners.
              borderRadius: BorderRadius.circular(PasRadius.large - 1),
              child: Column(
                children: [
                  for (final (i, product) in products.indexed) ...[
                    if (i > 0) Divider(height: 1, color: colors.divider),
                    SplitSelected(
                      path: '/product/${product.id}',
                      row: true,
                      child: ProductRow(
                        key: ValueKey('product-${product.id}'),
                        product: product,
                        locations: tree,
                        onTap: () =>
                            openPage(context, '/product/${product.id}'),
                        onLongPress: () =>
                            showProductMenu(context, ref, product),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
