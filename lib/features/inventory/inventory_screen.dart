import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/inventory_filter.dart';
import '../../domain/inventory_rules.dart';
import '../../domain/location.dart';
import '../../domain/product.dart';
import '../../domain/product_draft.dart';
import '../capture/capture.dart';
import '../common/az_index.dart';
import '../common/split_layout.dart';
import '../common/widgets.dart';
import '../places/location_picker.dart';
import '../product/product_form_screen.dart';
import '../product/quick_actions.dart';
import 'filter_sheet.dart';
import 'remedy_list.dart';

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({this.initialQuery, super.key});

  /// Search text to start with, from a "find this remedy" link.
  final String? initialQuery;

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  final _search = TextEditingController();
  Set<String>? _selection;

  @override
  void initState() {
    super.initState();
    _search.text = ref.read(inventoryViewProvider).filter.query;
    _applyInitialQuery();
  }

  /// Another screen (a tag on a product page) can set the filter; the box
  /// shows its search.
  void _followQuery(InventoryViewState? _, InventoryViewState next) {
    if (_search.text != next.filter.query) _search.text = next.filter.query;
  }

  @override
  void didUpdateWidget(InventoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialQuery != oldWidget.initialQuery) _applyInitialQuery();
  }

  void _applyInitialQuery() {
    final query = widget.initialQuery;
    if (query == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(inventoryViewProvider.notifier)
        ..clear()
        ..setQuery(query);
      _search.text = query;
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool get _selecting => _selection != null;

  /// Selecting stays on until Done, even with nothing selected, so Select
  /// can start it empty.
  void _toggleSelect(Product product) => setState(() {
    final selection = {...?_selection};
    if (!selection.remove(product.id)) selection.add(product.id);
    _selection = selection;
  });

  /// Select: switch to the Products view, where products can be selected.
  void _startSelecting() {
    ref.read(inventoryViewProvider.notifier).setGrouped(false);
    setState(() => _selection = {});
  }

  Future<void> _whereIsIt() async {
    final code = await scanBarcode(context, ref);
    if (code == null || !mounted) return;
    final services = ref.read(appServicesProvider);
    final match = await lookUpBarcode(services, code);
    if (!mounted) return;
    await showFoundSheet(context, match);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    ref.listen(inventoryViewProvider, _followQuery);
    final view = ref.watch(inventoryViewProvider);
    final all = ref.watch(productsProvider);
    final viewOnly = ref.watch(viewOnlyProvider);
    final visible = ref.watch(visibleProductsProvider);
    final close = ref.watch(closeProductsProvider);
    final tree = ref.watch(locationTreeProvider);

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: _selecting
          ? AppBar(
              leading: IconButton(
                tooltip: 'Done',
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => _selection = null),
              ),
              title: Text('${_selection!.length} selected'),
              actions: [
                // Everything shown selected: the same place selects none.
                if (visible.isNotEmpty &&
                    visible.every((p) => _selection!.contains(p.id)))
                  TextButton(
                    key: const ValueKey('select-none'),
                    onPressed: () => setState(() => _selection = {}),
                    child: const Text('None'),
                  )
                else
                  TextButton(
                    key: const ValueKey('select-all'),
                    onPressed: () => setState(
                      () => _selection = visible.map((p) => p.id).toSet(),
                    ),
                    child: const Text('All'),
                  ),
              ],
            )
          : AppBar(
              bottom: largeTitle(
                context,
                'Inventory',
                below: switch (ref.watch(membershipProvider).value) {
                  final member? => _SharedLine(viewOnly: member.viewOnly),
                  null => null,
                },
              ),
              // Settings at the leading edge and Add at the trailing one,
              // as iOS apps do, in place of a floating button.
              // On iPad, Settings is in the sidebar: its button instead,
              // when it is folded away.
              leading: isSplit(context)
                  ? sidebarButton(context)
                  : IconButton(
                      key: const ValueKey('settings'),
                      tooltip: 'Settings',
                      icon: const Icon(Icons.settings_outlined),
                      onPressed: () => context.push('/settings'),
                    ),
              actions: [
                if (!viewOnly && (all.value?.isNotEmpty ?? false))
                  TextButton(
                    key: const ValueKey('select'),
                    onPressed: _startSelecting,
                    child: const Text('Select'),
                  ),
                // Labelled: an icon alone reads as "scan to add".
                TextButton.icon(
                  key: const ValueKey('where-is-it'),
                  onPressed: _whereIsIt,
                  icon: const Icon(Icons.qr_code_scanner, size: 20),
                  label: const Text('Find'),
                ),
                if (!viewOnly && (all.value?.isNotEmpty ?? false))
                  IconButton(
                    key: const ValueKey('add'),
                    tooltip: 'Add',
                    icon: const Icon(Icons.add),
                    onPressed: () => context.push('/add'),
                  ),
              ],
            ),
      bottomNavigationBar: _selecting
          ? _BulkBar(
              ids: _selection!,
              onDone: () => setState(() => _selection = null),
            )
          : null,
      body: switch (all) {
        AsyncData(value: final products) when products.isEmpty =>
          _EmptyInventory(viewOnly: viewOnly),
        AsyncData() => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                PasSpacing.page,
                PasSpacing.tight,
                PasSpacing.page,
                PasSpacing.compact,
              ),
              child: PasSearchField(
                controller: _search,
                hintText: 'Search remedy, potency, location…',
                onChanged: (text) =>
                    ref.read(inventoryViewProvider.notifier).setQuery(text),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                PasSpacing.page,
                0,
                PasSpacing.page,
                PasSpacing.compact,
              ),
              child: SizedBox(
                width: double.infinity,
                child: PasSegmentedControl<bool>(
                  key: const ValueKey('view-switch'),
                  groupValue: view.grouped,
                  children: const {
                    true: Text('Remedies', key: ValueKey('view-remedies')),
                    false: Text('Products', key: ValueKey('view-products')),
                  },
                  onValueChanged: ref
                      .read(inventoryViewProvider.notifier)
                      .setGrouped,
                ),
              ),
            ),
            if (!_selecting && !(ref.watch(viewsTipSeenProvider).value ?? true))
              const _ViewsTip(),
            _ViewBar(view: view),
            if (!_selecting) _ProtocolsTagged(filter: view.filter),
            Expanded(
              child: visible.isEmpty && close.isNotEmpty
                  ? ListView(
                      key: const ValueKey('inventory-close'),
                      children: [
                        const SectionLabel(
                          'Close matches',
                          key: ValueKey('close-matches'),
                        ),
                        CardList(
                          children: [
                            for (final product in close)
                              SplitSelected(
                                path: '/product/${product.id}',
                                row: true,
                                child: ProductRow(
                                  key: ValueKey('product-${product.id}'),
                                  product: product,
                                  locations: tree,
                                  onTap: () => openPage(
                                    context,
                                    '/product/${product.id}',
                                  ),
                                  onLongPress: () =>
                                      showProductMenu(context, ref, product),
                                ),
                              ),
                          ],
                        ),
                      ],
                    )
                  : visible.isEmpty
                  ? _NoMatches(
                      onClear: () {
                        _search.clear();
                        ref.read(inventoryViewProvider.notifier).clear();
                      },
                    )
                  : view.grouped
                  ? Builder(
                      builder: (context) {
                        final shown = filteredRemedyIndex(
                          visible,
                          filter: view.filter,
                          locations: tree,
                        );
                        return RemedyList(
                          index: shown,
                          header: _CountLine.remedies(
                            shown: shown,
                            total: remedyIndex(all.value),
                          ),
                        );
                      },
                    )
                  : _ProductCards(
                      products: visible,
                      byLetter: !view.newestFirst,
                      header: _CountLine(
                        shown: totalQuantity(visible),
                        total: totalQuantity(all.value),
                      ),
                      row: (product) => SplitSelected(
                        path: '/product/${product.id}',
                        row: true,
                        child: ProductRow(
                          key: ValueKey('product-${product.id}'),
                          product: product,
                          locations: tree,
                          selected: _selecting
                              ? _selection!.contains(product.id)
                              : null,
                          onTap: _selecting
                              ? () => _toggleSelect(product)
                              : () =>
                                    openPage(context, '/product/${product.id}'),
                          onLongPress: _selecting
                              ? () => _toggleSelect(product)
                              : () => showProductMenu(context, ref, product),
                        ),
                      ),
                    ),
            ),
          ],
        ),
        AsyncError() => const Center(child: Text("Can't open the inventory.")),
        _ => const Center(child: CircularProgressIndicator.adaptive()),
      },
    );
  }
}

/// The Products view: rows in cards, a card per first letter when sorted
/// A to Z (each under its letter), else one card in the order given. A to
/// Z, from [azIndexFrom] products, an A–Z index down the right edge jumps
/// to a letter, as on Remedies.
class _ProductCards extends StatefulWidget {
  const _ProductCards({
    required this.products,
    required this.byLetter,
    required this.header,
    required this.row,
  });

  final List<Product> products;
  final bool byLetter;
  final Widget header;
  final Widget Function(Product) row;

  @override
  State<_ProductCards> createState() => _ProductCardsState();
}

class _ProductCardsState extends State<_ProductCards> {
  final _scroll = ScrollController();
  late final _jumper = AzJumper(_scroll);
  final _keys = <String, GlobalKey>{};

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final products = widget.products;
    final sections = <(String?, List<Product>)>[];
    for (final p in products) {
      final letter = widget.byLetter ? indexLetter(p.name) : null;
      if (sections.isEmpty || sections.last.$1 != letter) {
        sections.add((letter, [p]));
      } else {
        sections.last.$2.add(p);
      }
    }
    final letters = widget.byLetter
        ? azLetters(products.map((p) => p.name), count: products.length)
        : const <String>[];
    final list = ListView.builder(
      key: const ValueKey('inventory-list'),
      controller: _scroll,
      padding: EdgeInsets.only(
        bottom: PasSpacing.section,
        right: letters.isEmpty ? 0 : azIndexRoom,
      ),
      itemCount: sections.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return widget.header;
        final (letter, list) = sections[index - 1];
        return Padding(
          key: letter == null ? null : _keys.putIfAbsent(letter, GlobalKey.new),
          padding: const EdgeInsets.only(bottom: PasSpacing.standard),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (letter != null) LetterHeading(letter),
              CardList(children: [for (final p in list) widget.row(p)]),
            ],
          ),
        );
      },
    );
    if (letters.isEmpty) return list;
    void jumpTo(String letter) {
      // How far down: the products before the letter's first.
      final before = products.indexWhere((p) => indexLetter(p.name) == letter);
      if (before < 0) return;
      unawaited(
        _jumper.jump(
          letter,
          key: _keys.putIfAbsent(letter, GlobalKey.new),
          fraction: before / products.length,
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

/// How many there are. In the Products view every bottle counts: three
/// entries of five make 15.
class _CountLine extends StatelessWidget {
  _CountLine({required int shown, required int total})
    : text = shown == total
          ? productsLabel(total)
          : '$shown of ${productsLabel(total)}';

  /// The Remedies view: each remedy once, however many products hold it;
  /// then the combinations and other products, when any are shown.
  _CountLine.remedies({required RemedyIndex shown, required RemedyIndex total})
    : text = [
        _of(shown.remedies.length, total.remedies.length, 'remedy', 'remedies'),
        if (shown.combinations.isNotEmpty)
          _of(
            shown.combinations.length,
            total.combinations.length,
            'combination',
            'combinations',
          ),
        if (shown.others.isNotEmpty)
          _of(
            shown.others.length,
            total.others.length,
            'other product',
            'other products',
          ),
      ].join(' · ');

  static String _of(int shown, int total, String one, String many) =>
      countOf(shown, total, one, many);

  final String text;

  @override
  Widget build(BuildContext context) => CountLine(text);
}

/// Says once what the two views are, until closed.
class _ViewsTip extends ConsumerWidget {
  const _ViewsTip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    return Padding(
      key: const ValueKey('views-tip'),
      padding: const EdgeInsets.fromLTRB(
        PasSpacing.page,
        0,
        PasSpacing.tight,
        PasSpacing.tight,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: PasSpacing.tight),
              child: Text(
                'Remedies: one entry per remedy, which includes every '
                'potency you have. Products: one entry per product.',
                style: PasTypography.bodySmall.copyWith(
                  color: colors.conclusionText,
                ),
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('close-views-tip'),
            tooltip: 'Close tip',
            icon: Icon(Icons.close, size: 18, color: colors.conclusionText),
            onPressed: () =>
                ref.read(repositoryProvider).setSetting(viewsTipKey, 'true'),
          ),
        ],
      ),
    );
  }
}

/// Filter, with how many are on and a one-tap clear.
class _ViewBar extends ConsumerWidget {
  const _ViewBar({required this.view});

  final InventoryViewState view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(inventoryViewProvider.notifier);
    final facets = view.filter.activeFacetCount;

    final colors = context.pasColors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: PasSpacing.tight),
      child: Row(
        children: [
          Flexible(
            child: TextButton.icon(
              key: const ValueKey('filters'),
              onPressed: () => showFilterSheet(context),
              icon: Icon(facets == 0 ? Icons.tune : Icons.filter_alt, size: 20),
              label: Text(
                facets == 0 ? 'Filter' : 'Filter · $facets',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: facets == 0 ? FontWeight.w500 : FontWeight.w700,
                ),
              ),
            ),
          ),
          // Only while filtering: one tap clears every filter, and the
          // search text stays.
          if (facets > 0)
            TextButton(
              key: const ValueKey('clear-filters'),
              onPressed: () => controller.applyFilter(
                InventoryFilter(query: view.filter.query),
              ),
              child: Text(
                'Clear',
                style: TextStyle(color: colors.conclusionText),
              ),
            ),
          // The Products view only: Remedies is always A to Z, with its
          // index. It gives way to Filter on a narrow screen or large text.
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: view.grouped
                  ? null
                  : TextButton.icon(
                      key: const ValueKey('sort'),
                      onPressed: () => _chooseSort(context, ref),
                      icon: const Icon(Icons.swap_vert, size: 20),
                      label: Text(
                        view.newestFirst ? 'Recently added' : 'A to Z',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _chooseSort(BuildContext context, WidgetRef ref) async {
    final newest = ref.read(inventoryViewProvider).newestFirst;
    final colors = context.pasColors;
    final choice = await showSheet<bool>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text('Sort products', style: PasTypography.title)),
            for (final (value, label) in [
              (false, 'A to Z'),
              (true, 'Recently added'),
            ])
              ListTile(
                key: ValueKey('sort-${value ? 'newest' : 'name'}'),
                title: Text(label),
                trailing: value == newest
                    ? Icon(Icons.check, color: colors.primaryAction)
                    : null,
                onTap: () => Navigator.pop(context, value),
              ),
          ],
        ),
      ),
    );
    if (choice != null) {
      ref.read(inventoryViewProvider.notifier).setNewestFirst(choice);
    }
  }
}

class _EmptyInventory extends StatelessWidget {
  const _EmptyInventory({required this.viewOnly});

  /// A view-only member cannot add; the owner has not yet.
  final bool viewOnly;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(PasSpacing.page),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (viewOnly)
            const PasEmptyState(
              icon: Icons.inventory_2_outlined,
              title: 'Nothing here yet',
              message: 'The shared inventory is empty.',
            )
          else ...[
            PasEmptyState(
              icon: Icons.inventory_2_outlined,
              title: 'Nothing here yet',
              message: 'Type a name, scan a barcode or photograph a label.',
              primaryActionLabel: 'Add a remedy',
              onPrimaryAction: () => context.push('/add'),
            ),
            const SizedBox(height: PasSpacing.compact),
            TextButton(
              onPressed: () => context.push('/settings/import'),
              child: const Text('Import'),
            ),
          ],
        ],
      ),
    ),
  );
}

class _NoMatches extends StatelessWidget {
  const _NoMatches({required this.onClear});

  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(PasSpacing.page),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Nothing matches.',
            style: PasTypography.title.copyWith(
              color: context.pasColors.evidenceText,
            ),
          ),
          const SizedBox(height: PasSpacing.compact),
          TextButton(onPressed: onClear, child: const Text('Show everything')),
        ],
      ),
    ),
  );
}

/// Actions on several products at once.
class _BulkBar extends ConsumerWidget {
  const _BulkBar({required this.ids, required this.onDone});

  final Set<String> ids;
  final VoidCallback onDone;

  List<Product> _selected(WidgetRef ref) =>
      (ref.read(productsProvider).value ?? const [])
          .where((p) => ids.contains(p.id))
          .toList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.read(inventoryServiceProvider);
    Widget action(
      String label,
      IconData icon,
      Future<void> Function() run, {
      Key? key,
    }) => Expanded(
      child: InkWell(
        key: key,
        onTap: ids.isEmpty
            ? null
            : () async {
                await run();
                onDone();
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: PasSpacing.compact),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: ids.isEmpty
                    ? context.pasColors.conclusionText
                    : context.pasColors.primaryAction,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: PasTypography.caption.copyWith(
                  color: ids.isEmpty ? context.pasColors.conclusionText : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Material(
      key: const ValueKey('bulk-bar'),
      color: context.pasColors.elevatedSurface,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            action(
              'Move',
              Icons.drive_file_move_outline,
              key: const ValueKey('bulk-move'),
              () => _move(context, ref),
            ),
            action('To Buy', Icons.shopping_basket_outlined, () async {
              await service.setReorder(_selected(ref), ReorderState.needed);
              if (context.mounted) {
                showMessage(context, 'Added to To Buy');
              }
            }),
            action(
              'Delete',
              Icons.delete_outline,
              key: const ValueKey('bulk-delete'),
              () async {
                final selected = _selected(ref);
                final ok = await confirm(
                  context,
                  title: 'Delete ${selected.length} products?',
                  message: 'Removes them and where they are, on all devices.',
                  action: 'Delete',
                  destructive: true,
                );
                if (!ok) return;
                await service.deleteProducts(selected.map((p) => p.id));
                if (context.mounted) {
                  showMessage(
                    context,
                    'Deleted ${selected.length}.',
                    onUndo: () => service.restoreProducts(selected),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

extension on _BulkBar {
  /// Moves everything of each selected product to one place, after asking.
  /// Into a case, checked first: every bottle needs an empty slot, and if
  /// they do not all fit nothing moves.
  Future<void> _move(BuildContext context, WidgetRef ref) async {
    final selected = _selected(ref);
    final tree = ref.read(locationTreeProvider);
    final all = ref.read(productsProvider).value ?? const <Product>[];
    final count = selected.length;
    Location? to;
    while (true) {
      final choice = await pickLocation(context, title: 'Move to');
      if (choice == null || !context.mounted) return;
      to = tree[choice.locationId];
      if (to == null) break;
      final room = roomFor(to, [for (final p in selected) (p, p.places)], all);
      if (room.needed <= room.free) break;
      final again = await showCannotMove(
        context,
        title: 'Not enough room in ${to.name}',
        message: notEnoughRoom(
          what: count == 1 ? selected.single.title : 'These $count products',
          into: to.name,
          needed: room.needed,
          free: room.free,
          plural: count > 1,
        ),
      );
      if (!again || !context.mounted) return;
    }
    final name = to?.name ?? 'no location';
    final ok = await confirm(
      context,
      title: count == 1
          ? 'Move ${selected.single.title} to $name?'
          : 'Move $count products to $name?',
      message: 'Moves every one of each.',
      action: 'Move',
    );
    if (!ok || !context.mounted) return;
    final service = ref.read(inventoryServiceProvider);
    await service.moveProducts(selected, to);
    if (!context.mounted) return;
    showMessage(
      context,
      'Moved to $name',
      onUndo: () => service.updateProducts(selected),
    );
  }
}

/// After a "where is it" scan: the products this barcode is, with where
/// each one is, or an offer to add it.
Future<void> showFoundSheet(BuildContext context, BarcodeMatch match) =>
    showSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _FoundSheet(match: match),
    );

class _FoundSheet extends ConsumerStatefulWidget {
  const _FoundSheet({required this.match});

  final BarcodeMatch match;

  @override
  ConsumerState<_FoundSheet> createState() => _FoundSheetState();
}

class _FoundSheetState extends ConsumerState<_FoundSheet> with SheetNotes {
  void _open(Product product) {
    Navigator.pop(context);
    openPage(context, '/product/${product.id}');
  }

  @override
  Widget build(BuildContext context) {
    final match = widget.match;
    final products = ref.watch(productsProvider).value ?? const [];
    final colors = context.pasColors;

    final ProductDraft? draft;
    final List<Product> owned;
    switch (match) {
      case LearnedMatch(:final entry):
        draft = ProductDraft.fromBarcodeEntry(entry);
        owned = products.where(entry.describes).toList();
      case DirectoryMatch(draft: final found):
        draft = found;
        owned = products.where((p) => p.barcode == match.code).toList();
      case NoMatch():
        draft = null;
        owned = const [];
    }

    final title = switch ((owned.length, draft)) {
      (0, null) => 'Unknown barcode',
      (0, _) => 'Not in inventory',
      _ => '${totalQuantity(owned)} in inventory',
    };

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PasSheetHeader(
            title: title,
            trailingLabel: 'Done',
            onTrailing: () => Navigator.pop(context),
          ),
          // Known but not owned: say what it is, so adding it is a choice
          // made knowing.
          if (owned.isEmpty && draft != null && draft.name.isNotEmpty)
            Padding(
              key: const ValueKey('found-what'),
              padding: const EdgeInsets.fromLTRB(
                PasSpacing.page,
                PasSpacing.compact,
                PasSpacing.page,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    draft.kind == ProductKind.single && draft.potency != null
                        ? '${draft.name} ${draft.potency!.label}'
                        : draft.name,
                    style: PasTypography.bodyLarge.copyWith(
                      color: colors.evidenceText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if ([?draft.maker, ?draft.form].isNotEmpty)
                    Text(
                      [?draft.maker, ?draft.form].join(' · '),
                      style: PasTypography.bodyStandard.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                ],
              ),
            ),
          if (owned.isEmpty && draft == null)
            Padding(
              padding: const EdgeInsets.all(PasSpacing.page),
              child: Text(
                'Add it once to remember this barcode.',
                style: PasTypography.bodyStandard.copyWith(
                  color: colors.conclusionText,
                ),
              ),
            ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final product in owned) ...[
                  ProductPanel(
                    key: ValueKey('found-${product.id}'),
                    product: product,
                    tell: tell,
                  ),
                  if (owned.length > 1)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: PasSpacing.page,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () => _open(product),
                          child: const Text('Open product'),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
          ?noteView,
          if (owned.length == 1)
            Padding(
              padding: const EdgeInsets.all(PasSpacing.page),
              child: MainButton(
                key: const ValueKey('found-open'),
                onPressed: () => _open(owned.single),
                child: const Text('Open product'),
              ),
            )
          else if (owned.isEmpty && !ref.watch(viewOnlyProvider))
            if (!ref.watch(viewOnlyProvider))
              Padding(
                padding: const EdgeInsets.all(PasSpacing.page),
                child: MainButton(
                  onPressed: () {
                    Navigator.pop(context);
                    context.push(
                      '/add',
                      extra: AddRequest(
                        draft: draft ?? ProductDraft(barcode: match.code),
                      ),
                    );
                  },
                  child: const Text('Add it'),
                ),
              ),
        ],
      ),
    );
  }
}

/// When the search or filter is a tag that protocols have too: a quiet
/// link to the tag's page, with both. Only with Protocols on.
class _ProtocolsTagged extends ConsumerWidget {
  const _ProtocolsTagged({required this.filter});

  final InventoryFilter filter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!(ref.watch(protocolsOnProvider).value ?? false)) {
      return const SizedBox.shrink();
    }
    final protocols = ref.watch(protocolsProvider).value ?? const [];
    final typed = filter.query.trim().toLowerCase();
    String? tag;
    for (final p in protocols) {
      for (final t in p.tags) {
        if (t.toLowerCase() == typed || filter.tags.contains(t)) tag = t;
      }
    }
    if (tag == null) return const SizedBox.shrink();
    final count = protocols.where((p) => p.tags.contains(tag)).length;
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: PasSpacing.compact),
        child: TextButton.icon(
          key: const ValueKey('protocols-tagged'),
          onPressed: () =>
              openPage(context, '/tag/${Uri.encodeComponent(tag!)}'),
          icon: const Icon(Icons.chevron_right, size: 18),
          iconAlignment: IconAlignment.end,
          label: Text(
            count == 1
                ? '1 protocol tagged $tag'
                : '$count protocols tagged $tag',
          ),
        ),
      ),
    );
  }
}

/// Under the title of an inventory someone shares with you, as Reminders
/// marks a shared list: that it is shared, and what you can do. Opens
/// Settings, where you can leave it.
class _SharedLine extends StatelessWidget {
  const _SharedLine({required this.viewOnly});

  final bool viewOnly;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return InkWell(
      key: const ValueKey('shared-line'),
      onTap: () => context.push('/settings'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.people_outline, size: 18, color: context.aurum.places),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                viewOnly
                    ? 'Shared with you · View only'
                    : 'Shared with you · Can make changes',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: PasTypography.bodyStandard.copyWith(
                  color: colors.conclusionText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
