import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/inventory_filter.dart';
import '../../domain/inventory_rules.dart';
import '../../domain/product.dart';
import '../../domain/product_draft.dart';
import '../../domain/saved_view.dart';
import '../capture/capture.dart';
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
    final view = ref.watch(inventoryViewProvider);
    final all = ref.watch(productsProvider);
    final viewOnly = ref.watch(viewOnlyProvider);
    final visible = ref.watch(visibleProductsProvider);
    final tree = ref.watch(locationTreeProvider);
    final now = ref.watch(clockProvider)();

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
                TextButton(
                  onPressed: () => setState(
                    () => _selection = visible.map((p) => p.id).toSet(),
                  ),
                  child: const Text('All'),
                ),
              ],
            )
          : AppBar(
              title: const Text('Inventory'),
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
                IconButton(
                  key: const ValueKey('settings'),
                  tooltip: 'Settings',
                  icon: const Icon(Icons.settings_outlined),
                  onPressed: () => context.push('/settings'),
                ),
              ],
            ),
      floatingActionButton:
          viewOnly || _selecting || (all.value?.isEmpty ?? true)
          ? null
          : GoldFab(
              key: const ValueKey('add'),
              tooltip: 'Add',
              onPressed: () => context.push('/add'),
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
            _ViewBar(view: view),
            Expanded(
              child: visible.isEmpty
                  ? _NoMatches(
                      onClear: () {
                        _search.clear();
                        ref.read(inventoryViewProvider.notifier).clear();
                      },
                    )
                  : view.grouped
                  ? RemedyList(
                      products: visible,
                      header: _CountLine(
                        shown: totalQuantity(visible),
                        total: totalQuantity(all.value),
                      ),
                    )
                  : ListView.separated(
                      key: const ValueKey('inventory-list'),
                      padding: const EdgeInsets.only(
                        bottom: PasSpacing.fabClearance,
                      ),
                      itemCount: visible.length + 1,
                      separatorBuilder: (_, index) => index == 0
                          ? const SizedBox.shrink()
                          : Divider(
                              height: 1,
                              indent: PasSpacing.page,
                              color: colors.divider,
                            ),
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return _CountLine(
                            shown: totalQuantity(visible),
                            total: totalQuantity(all.value),
                          );
                        }
                        final product = visible[index - 1];
                        final row = ProductRow(
                          key: ValueKey('product-${product.id}'),
                          product: product,
                          locations: tree,
                          now: now,
                          selected: _selecting
                              ? _selection!.contains(product.id)
                              : null,
                          onTap: _selecting
                              ? () => _toggleSelect(product)
                              : () => context.push('/product/${product.id}'),
                          onLongPress: viewOnly
                              ? null
                              : () => _toggleSelect(product),
                        );
                        return SwipeToDelete(
                          product: product,
                          enabled: !_selecting,
                          child: row,
                        );
                      },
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

/// How many products there are, every bottle counted: three entries of
/// five make 15.
class _CountLine extends StatelessWidget {
  const _CountLine({required this.shown, required this.total});

  final int shown;
  final int total;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      PasSpacing.page,
      PasSpacing.tight,
      PasSpacing.page,
      PasSpacing.tight,
    ),
    child: Text(
      key: const ValueKey('count-line'),
      shown == total
          ? productsLabel(total)
          : '$shown of ${productsLabel(total)}',
      style: PasTypography.caption.copyWith(
        color: context.pasColors.conclusionText,
      ),
    ),
  );
}

/// Filters, sort (Products only) and saved views, in one scrolling row.
class _ViewBar extends ConsumerWidget {
  const _ViewBar({required this.view});

  final InventoryViewState view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(inventoryViewProvider.notifier);
    final saved = ref.watch(savedViewsProvider).value ?? const <SavedView>[];
    final facets = view.filter.activeFacetCount;

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
        children: [
          FilterChip(
            key: const ValueKey('filters'),
            avatar: const Icon(Icons.tune, size: 18),
            label: Text(facets == 0 ? 'Filter' : 'Filter · $facets'),
            selected: facets > 0,
            showCheckmark: false,
            onSelected: (_) => showFilterSheet(context),
            // Only while filtering: one tap clears every filter, and the
            // search text stays.
            deleteIcon: facets == 0
                ? null
                : const Icon(
                    Icons.close,
                    size: 18,
                    key: ValueKey('clear-filters'),
                  ),
            deleteButtonTooltipMessage: 'Clear filters',
            onDeleted: facets == 0
                ? null
                : () => controller.applyFilter(
                    InventoryFilter(query: view.filter.query),
                  ),
          ),
          const SizedBox(width: PasSpacing.compact),
          // Remedies are always in name order; sorting is for products.
          if (!view.grouped) ...[
            const SizedBox(width: PasSpacing.compact),
            PopupMenuButton<InventorySort>(
              tooltip: 'Sort',
              initialValue: view.sort,
              onSelected: controller.setSort,
              itemBuilder: (_) => [
                for (final sort in InventorySort.values)
                  PopupMenuItem(value: sort, child: Text(sortLabel(sort))),
              ],
              child: Chip(
                avatar: const Icon(Icons.swap_vert, size: 18),
                label: Text(sortLabel(view.sort)),
              ),
            ),
          ],
          for (final (name, filter) in builtInViews) ...[
            const SizedBox(width: PasSpacing.compact),
            FilterChip(
              label: Text(name),
              selected:
                  view.activeViewId == null &&
                  view.filter == filter.copyWith(query: view.filter.query) &&
                  facets > 0,
              showCheckmark: false,
              // Keeps the search: the box still shows it.
              onSelected: (selected) => controller.applyFilter(
                selected
                    ? filter.copyWith(query: view.filter.query)
                    : InventoryFilter(query: view.filter.query),
              ),
            ),
          ],
          for (final saved in saved) ...[
            const SizedBox(width: PasSpacing.compact),
            GestureDetector(
              onLongPress: ref.watch(viewOnlyProvider)
                  ? null
                  : () => _manageView(context, ref, saved),
              child: FilterChip(
                label: Text(saved.name),
                selected: view.activeViewId == saved.id,
                showCheckmark: false,
                onSelected: (selected) =>
                    selected ? controller.applyView(saved) : controller.clear(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _manageView(
    BuildContext context,
    WidgetRef ref,
    SavedView view,
  ) async {
    final repo = ref.read(repositoryProvider);
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(view.name, style: PasTypography.title)),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Rename'),
              onTap: () => Navigator.pop(context, 'rename'),
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline,
                color: context.pasColors.destructiveAction,
              ),
              title: Text(
                'Delete view',
                style: TextStyle(color: context.pasColors.destructiveAction),
              ),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    if (choice == 'rename') {
      final name = await askText(
        context,
        title: 'Rename view',
        initial: view.name,
      );
      if (name != null) {
        await repo.saveView(
          SavedView(
            id: view.id,
            name: name,
            filter: view.filter,
            sort: view.sort,
            sortOrder: view.sortOrder,
            updatedAt: ref.read(clockProvider)(),
          ),
        );
      }
    } else if (choice == 'delete') {
      await repo.deleteView(view.id);
      ref.read(inventoryViewProvider.notifier).clear();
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
      color: context.pasColors.elevatedSurface,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            action(
              'Level',
              Icons.opacity,
              key: const ValueKey('bulk-level'),
              () async {
                final level = await showModalBottomSheet<StockLevel>(
                  context: context,
                  builder: (context) => SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(PasSpacing.page),
                      child: LevelPicker(
                        value: null,
                        onChanged: (level) => Navigator.pop(context, level),
                      ),
                    ),
                  ),
                );
                if (level == null) return;
                for (final product in _selected(ref)) {
                  await service.setLevel(product, level);
                }
              },
            ),
            action('Move', Icons.drive_file_move_outline, () async {
              final choice = await pickLocation(context, title: 'Move to');
              if (choice == null) return;
              await service.updateProducts(
                _selected(ref).map(
                  (p) => p.copyWith(
                    locationId: () => choice.locationId,
                    slot: () => null,
                  ),
                ),
              );
            }),
            action('To buy', Icons.shopping_basket_outlined, () async {
              await service.setReorder(_selected(ref), ReorderState.needed);
              if (context.mounted) {
                showMessage(context, 'Added to Reorder list');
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
                  message: 'Removes them from all devices.',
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

/// After a "where is it" scan: the products this barcode is, with where
/// each one is, or an offer to add it.
Future<void> showFoundSheet(BuildContext context, BarcodeMatch match) =>
    showPasModalSheet<void>(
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

class _FoundSheetState extends ConsumerState<_FoundSheet> {
  // What the last action did, shown in the sheet: a message at the bottom
  // of the screen would be drawn behind it.
  String? _note;
  VoidCallback? _undo;

  void _tell(String text, {VoidCallback? onUndo}) {
    if (!mounted) return;
    setState(() {
      _note = text;
      _undo = onUndo;
    });
  }

  @override
  Widget build(BuildContext context) {
    final match = widget.match;
    final products = ref.watch(productsProvider).value ?? const [];
    final tree = ref.watch(locationTreeProvider);
    final now = ref.watch(clockProvider)();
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
      (final n, _) => '$n in inventory',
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
                  ProductRow(
                    product: product,
                    locations: tree,
                    now: now,
                    onTap: () {
                      Navigator.pop(context);
                      context.push('/product/${product.id}');
                    },
                    key: ValueKey('found-${product.id}'),
                    onLongPress: () => showProductMenu(
                      context,
                      ref,
                      product,
                      tell: _tell,
                      onOpen: () {
                        Navigator.pop(context);
                        context.push('/product/${product.id}');
                      },
                    ),
                  ),
                  QuickActions(product: product, tell: _tell),
                ],
              ],
            ),
          ),
          if (_note != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
              child: Row(
                children: [
                  Icon(Icons.check, size: 18, color: colors.success),
                  const SizedBox(width: PasSpacing.compact),
                  Expanded(
                    child: Text(
                      _note!,
                      key: const ValueKey('found-note'),
                      style: PasTypography.bodyStandard.copyWith(
                        color: colors.evidenceText,
                      ),
                    ),
                  ),
                  if (_undo != null)
                    TextButton(
                      key: const ValueKey('found-undo'),
                      onPressed: () {
                        _undo!();
                        setState(() {
                          _note = 'Undone';
                          _undo = null;
                        });
                      },
                      child: const Text('Undo'),
                    ),
                ],
              ),
            ),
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
                child: Text(owned.isEmpty ? 'Add it' : 'Add another'),
              ),
            ),
        ],
      ),
    );
  }
}
