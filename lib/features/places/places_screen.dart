import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/inventory_rules.dart';
import '../../domain/location.dart';
import '../../domain/product.dart';
import '../common/form_rows.dart';
import '../common/split_layout.dart';
import '../common/widgets.dart';
import '../product/quick_actions.dart';
import 'case_grid.dart';
import 'fill_slot.dart';
import 'location_editor.dart';
import 'location_icon.dart';
import 'location_picker.dart';
import 'maker_kits_sheet.dart';

/// What is held directly in [location], counting every bottle.
int _heldIn(Location location, List<Product> products) => products
    .expand((p) => p.places)
    .where((s) => s.locationId == location.id)
    .fold(0, (sum, s) => sum + s.count);

/// A location's line in the outline: "38 of 50 slots free" for a case
/// (its icon says it is one), or "2 products · 1 inside".
String _summary(LocationTree tree, Location location, List<Product> products) {
  if (location.isCase) {
    final free = freeSlots(location, products).length;
    return '$free of ${location.slotCount} slots free';
  }
  final held = _heldIn(location, products);
  final inside = tree.childrenOf(location.id).length;
  final parts = [
    if (held > 0) held == 1 ? '1 product' : '$held products',
    if (inside > 0) '$inside inside',
  ];
  return parts.isEmpty ? 'Empty' : parts.join(' · ');
}

/// The Locations tab: every location as an outline, each level opened and
/// closed in place, each with its type's icon. Tap a row to open it. Edit
/// shows ⋯ on each row (as does a press and hold), for Add a location
/// inside, Edit, Move and Delete, and a handle to drag it up or down among
/// those beside it; + adds at the top level.
class PlacesScreen extends ConsumerStatefulWidget {
  const PlacesScreen({super.key});

  @override
  ConsumerState<PlacesScreen> createState() => _PlacesScreenState();
}

class _PlacesScreenState extends ConsumerState<PlacesScreen> {
  /// A location just added, highlighted for a moment where it appears.
  String? _added;
  Timer? _addedTimer;

  /// Edit mode: ⋯ on each row in place of ›.
  bool _editing = false;

  @override
  void dispose() {
    _addedTimer?.cancel();
    super.dispose();
  }

  Future<void> _setOpen(String id, {required bool open}) {
    final current = {...?ref.read(openLocationsProvider).value};
    if (open) {
      current.add(id);
    } else {
      current.remove(id);
    }
    return ref
        .read(repositoryProvider)
        .setSetting(
          openLocationsKey,
          current.isEmpty ? null : current.join(','),
        );
  }

  Future<void> _add({Location? inside}) async {
    final created = await showLocationEditor(context, parentId: inside?.id);
    if (created == null || !mounted) return;
    if (inside != null) await _setOpen(inside.id, open: true);
    if (!mounted) return;
    setState(() => _added = created.id);
    _addedTimer?.cancel();
    _addedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _added = null);
    });
  }

  Future<void> _menu(Location location) async {
    final choice = await askLocationAction(context, ref, location);
    if (choice == null || !mounted) return;
    if (choice == 'add-inside') {
      await _add(inside: location);
    } else {
      await locationAction(context, ref, location, choice);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final tree = ref.watch(locationTreeProvider);
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final open = ref.watch(openLocationsProvider).value ?? const <String>{};
    final viewOnly = ref.watch(viewOnlyProvider);
    final unplaced = products
        .where(
          (p) => p.places.any(
            (s) => s.locationId == null || tree[s.locationId] == null,
          ),
        )
        .length;

    final editing = _editing && !viewOnly;
    Widget row(Location location, int depth, {Widget? handle}) {
      final isOpen = open.contains(location.id);
      return SplitSelected(
        path: '/${location.id}',
        row: true,
        child: _OutlineRow(
          key: ValueKey('place-${location.id}'),
          location: location,
          type: tree.typeOf(location),
          depth: depth,
          summary: _summary(tree, location, products),
          hasChildren: tree.childrenOf(location.id).isNotEmpty,
          isOpen: isOpen,
          highlighted: _added == location.id,
          onToggle: () => _setOpen(location.id, open: !isOpen),
          onOpen: () => openPage(context, '/places/${location.id}'),
          onMore: viewOnly ? null : () => _menu(location),
          editing: editing,
          handle: handle,
        ),
      );
    }

    final rows = <Widget>[];
    void walk(Location location, int depth) {
      rows.add(row(location, depth));
      if (open.contains(location.id)) {
        for (final child in tree.childrenOf(location.id)) {
          walk(child, depth + 1);
        }
      }
    }

    for (final root in tree.roots) {
      walk(root, 0);
    }

    // Editing: each level is a list of its own, so a location is dragged
    // only among those beside it, taking what is open inside it along.
    Widget level(List<Location> siblings, int depth) => ReorderableListView(
      key: ValueKey('reorder-${siblings.first.parentId ?? 'top'}'),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      proxyDecorator: (child, _, _) =>
          Material(color: colors.elevatedSurface, elevation: 4, child: child),
      onReorderItem: (from, to) {
        final ids = [for (final l in siblings) l.id];
        ids.insert(to, ids.removeAt(from));
        unawaited(HapticFeedback.selectionClick());
        unawaited(ref.read(inventoryServiceProvider).reorderLocations(ids));
      },
      children: [
        for (final (i, location) in siblings.indexed)
          Column(
            key: ValueKey('reorder-item-${location.id}'),
            mainAxisSize: MainAxisSize.min,
            children: [
              if (depth > 0 || i > 0) Divider(height: 1, color: colors.divider),
              row(
                location,
                depth,
                handle: ReorderableDragStartListener(
                  key: ValueKey('place-handle-${location.id}'),
                  index: i,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: PasSpacing.standard,
                      vertical: PasSpacing.comfortable,
                    ),
                    child: Icon(
                      Icons.drag_handle,
                      semanticLabel: 'Reorder ${location.name}',
                      color: colors.conclusionText,
                    ),
                  ),
                ),
              ),
              if (open.contains(location.id) &&
                  tree.childrenOf(location.id).isNotEmpty)
                level(tree.childrenOf(location.id), depth + 1),
            ],
          ),
      ],
    );

    final editButton = viewOnly || tree.roots.isEmpty
        ? null
        : TextButton(
            key: const ValueKey('places-edit'),
            onPressed: () => setState(() => _editing = !_editing),
            child: Text(_editing ? 'Done' : 'Edit'),
          );
    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        bottom: largeTitle(context, 'Locations'),
        // On iPad, with the sidebar folded, its button comes first.
        leadingWidth: sidebarButton(context) == null ? 76 : 124,
        leading: switch ((sidebarButton(context), editButton)) {
          (null, final edit) => edit,
          (final side?, null) => side,
          (final side?, final edit?) => Row(
            children: [
              side,
              Expanded(child: edit),
            ],
          ),
        },
        actions: [
          if (!viewOnly) ...[
            TextButton(
              key: const ValueKey('add-kit'),
              onPressed: () => addMakerKit(context, ref),
              child: const Text('Kits'),
            ),
            IconButton(
              key: const ValueKey('new-place'),
              tooltip: 'New location',
              icon: const Icon(Icons.add),
              onPressed: _add,
            ),
          ],
        ],
      ),
      body: tree.roots.isEmpty && viewOnly
          ? const Center(
              child: PasEmptyState(
                icon: Icons.place_outlined,
                title: 'No locations yet',
                message: 'The shared inventory has none.',
              ),
            )
          : tree.roots.isEmpty
          ? Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PasEmptyState(
                      icon: Icons.place_outlined,
                      title: 'No locations yet',
                      message:
                          "Start with a room or a bag. Then add what's "
                          'inside it: a shelf, a box, a case with slots.',
                      primaryActionLabel: 'Add a location',
                      onPrimaryAction: _add,
                    ),
                    TextButton(
                      key: const ValueKey('empty-add-kit'),
                      onPressed: () => addMakerKit(context, ref),
                      child: const Text("Or add a manufacturer's kit"),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: PasSpacing.section),
              children: [
                const SizedBox(height: PasSpacing.compact),
                if (editing)
                  CardList(children: [level(tree.roots, 0)])
                else
                  CardList(children: rows),
                if (unplaced > 0)
                  _note(
                    context,
                    unplaced == 1
                        ? '1 product without a location'
                        : '$unplaced products without a location',
                  ),
              ],
            ),
    );
  }

  Widget _note(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(
      PasSpacing.page,
      PasSpacing.standard,
      PasSpacing.page,
      0,
    ),
    child: Text(
      text,
      style: PasTypography.bodySmall.copyWith(
        color: context.pasColors.conclusionText,
      ),
    ),
  );
}

/// One location in the outline: its type's icon, its name and summary
/// (tap to open it, press and hold for its actions), then a control to
/// open or close its level and ›; in edit mode, ⋯ in place of ›.
class _OutlineRow extends StatelessWidget {
  const _OutlineRow({
    required this.location,
    required this.type,
    required this.depth,
    required this.summary,
    required this.hasChildren,
    required this.isOpen,
    required this.highlighted,
    required this.onToggle,
    required this.onOpen,
    required this.onMore,
    required this.editing,
    this.handle,
    super.key,
  });

  final Location location;
  final LocationType type;
  final int depth;
  final String summary;
  final bool hasChildren;
  final bool isOpen;
  final bool highlighted;
  final VoidCallback onToggle;
  final VoidCallback onOpen;
  final VoidCallback? onMore;
  final bool editing;

  /// In edit mode, the handle to drag it by.
  final Widget? handle;

  /// Each level steps in less after the fourth, so deep outlines still fit.
  double get _indent {
    var indent = 0.0;
    for (var level = 1; level <= depth; level++) {
      indent += level <= 4 ? 24 : 8;
    }
    return indent;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      color: highlighted
          ? colors.primaryAction.withValues(alpha: 0.12)
          : Colors.transparent,
      child: InkWell(
        key: ValueKey('place-name-${location.id}'),
        onTap: onOpen,
        onLongPress: onMore,
        child: Padding(
          padding: EdgeInsets.only(left: PasSpacing.standard + _indent),
          child: Row(
            children: [
              LocationTypeTile(type),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: PasSpacing.standard,
                    vertical: PasSpacing.standard,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        location.name,
                        style: PasTypography.bodyLarge.copyWith(
                          color: colors.evidenceText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        summary,
                        style: PasTypography.bodySmall.copyWith(
                          color: colors.conclusionText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (hasChildren)
                IconButton(
                  key: ValueKey('open-${location.id}'),
                  tooltip: isOpen
                      ? 'Close ${location.name}'
                      : 'Open ${location.name}',
                  icon: AnimatedRotation(
                    turns: isOpen ? .5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(Icons.expand_more, color: context.aurum.places),
                  ),
                  onPressed: onToggle,
                ),
              if (editing && onMore != null)
                IconButton(
                  key: ValueKey('place-more-${location.id}'),
                  tooltip: '${location.name} options',
                  icon: Icon(Icons.more_horiz, color: colors.primaryAction),
                  onPressed: onMore,
                )
              else
                Padding(
                  padding: const EdgeInsets.only(right: PasSpacing.standard),
                  child: Icon(
                    Icons.chevron_right,
                    color: colors.conclusionText,
                  ),
                ),
              ?handle,
            ],
          ),
        ),
      ),
    );
  }
}

/// A location inside another, as a row on that location's page.
Widget _placeRow(
  BuildContext context,
  WidgetRef ref,
  LocationTree tree,
  Location location,
  List<Product> products,
) => InkWell(
  key: ValueKey('place-${location.id}'),
  onTap: () => context.push('/places/${location.id}'),
  onLongPress: () => showLocationMenu(context, ref, location),
  child: Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: PasSpacing.standard,
      vertical: PasSpacing.standard,
    ),
    child: Row(
      children: [
        LocationTypeTile(tree.typeOf(location)),
        const SizedBox(width: PasSpacing.standard),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                location.name,
                style: PasTypography.bodyLarge.copyWith(
                  color: context.pasColors.evidenceText,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                _summary(tree, location, products),
                style: PasTypography.bodySmall.copyWith(
                  color: context.pasColors.conclusionText,
                ),
              ),
            ],
          ),
        ),
        Icon(Icons.chevron_right, color: context.pasColors.conclusionText),
      ],
    ),
  ),
);

/// One place: what is inside it, and, for a case, its slots.
class LocationScreen extends ConsumerWidget {
  const LocationScreen({required this.locationId, super.key});

  final String locationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final tree = ref.watch(locationTreeProvider);
    final location = tree[locationId];
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final asList = ref.watch(caseAsListProvider).value ?? false;
    final viewOnly = ref.watch(viewOnlyProvider);

    if (location == null) {
      return Scaffold(
        appBar: AppBar(automaticallyImplyLeading: showsBack(context)),
        body: const Center(child: Text('This location was deleted.')),
      );
    }

    // With the out ones whose place is kept here, shown as Out.
    final here =
        products.where((p) => p.shownLocationIds.contains(location.id)).toList()
          ..sort(
            (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
          );
    // In a case everything has a slot; something without one the grid
    // shows still shows (see outsideSlots).
    final unslotted = [
      for (final p in here)
        if (!location.isCase ||
            [...p.places, ?p.keptPlace].any((s) => outsideSlots(location, s)))
          p,
    ];
    final children = tree.childrenOf(location.id);
    // Counted with everything inside it: "6 products in all".
    final within = tree.subtreeIds(location.id);
    final heldWithin = products
        .expand((p) => p.places)
        .where((s) => within.contains(s.locationId))
        .fold(0, (sum, s) => sum + s.count);
    final path = tree.pathTo(location.id);
    final parentLabel = path.length > 1
        ? path.sublist(0, path.length - 1).map((l) => l.name).join(' › ')
        : null;
    final free = location.isCase ? freeSlots(location, products).length : 0;

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        automaticallyImplyLeading: showsBack(context),
        actions: [
          if (!viewOnly && !location.isCase)
            IconButton(
              key: const ValueKey('place-add-inside'),
              tooltip: 'Add a location inside ${location.name}',
              icon: const Icon(Icons.add),
              onPressed: () =>
                  showLocationEditor(context, parentId: location.id),
            ),
          if (!viewOnly)
            IconButton(
              key: const ValueKey('place-menu'),
              tooltip: '${location.name} options',
              icon: const Icon(Icons.more_horiz),
              onPressed: () async {
                // The same sheet as ⋯ in the outline.
                final choice = await askLocationAction(context, ref, location);
                if (choice == null || !context.mounted) return;
                final deleted = await locationAction(
                  context,
                  ref,
                  location,
                  choice,
                );
                if (deleted && context.mounted) context.pop();
              },
            ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: PageHeaderCard(
              key: const ValueKey('place-header'),
              band: context.aurum.placesTint,
              tile: LocationTypeTile(
                tree.typeOf(location),
                size: 64,
                solid: true,
              ),
              title: location.name,
              subtitle: parentLabel == null ? null : 'In $parentLabel',
              stats: [
                if (children.isNotEmpty)
                  (
                    '${children.length}',
                    children.length == 1
                        ? 'location inside'
                        : 'locations inside',
                  ),
                (
                  '$heldWithin',
                  [
                    if (heldWithin == 1) 'product' else 'products',
                    if (children.isNotEmpty) 'in all',
                  ].join(' '),
                ),
                if (location.isCase) ('$free', 'slots free'),
              ],
            ),
          ),
          if (children.isNotEmpty)
            const SliverToBoxAdapter(child: SectionLabel('Inside')),
          if (children.isNotEmpty)
            SliverToBoxAdapter(
              child: CardList(
                children: [
                  for (final child in children)
                    _placeRow(context, ref, tree, child, products),
                ],
              ),
            ),
          if (location.isCase) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  PasSpacing.page,
                  PasSpacing.compact,
                  PasSpacing.page,
                  0,
                ),
                child: PasSegmentedControl<bool>(
                  key: const ValueKey('case-view'),
                  groupValue: asList,
                  children: const {
                    true: Text('List', key: ValueKey('case-as-list')),
                    false: Text('Grid', key: ValueKey('case-as-grid')),
                  },
                  onValueChanged: (list) => ref
                      .read(repositoryProvider)
                      .setSetting(caseAsListKey, list ? 'true' : null),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: asList
                  ? _CaseList(location: location, products: products)
                  : CaseGrid(
                      location: location,
                      products: products,
                      shrinkWrap: true,
                      onSlotLongPress: (slot, held) async {
                        final product = await _whichOne(context, held);
                        if (product == null || !context.mounted) return;
                        await showSlotMenu(
                          context,
                          ref,
                          product,
                          _stockIn(product, location, slot),
                        );
                      },
                      onSlotTap: (slot, held) async {
                        if (held.isEmpty) {
                          if (!viewOnly) {
                            await fillSlot(context, ref, location, slot);
                          }
                          return;
                        }
                        final product = await _whichOne(context, held);
                        if (product != null && context.mounted) {
                          await context.push('/product/${product.id}');
                        }
                      },
                    ),
            ),
            if (!viewOnly)
              SliverToBoxAdapter(
                child: Padding(
                  key: const ValueKey('slot-hint'),
                  padding: const EdgeInsets.fromLTRB(
                    PasSpacing.section,
                    PasSpacing.standard,
                    PasSpacing.section,
                    0,
                  ),
                  child: Text(
                    'Tap an empty slot to put a product there: one you have, '
                    'or a new one.',
                    textAlign: TextAlign.center,
                    style: PasTypography.bodySmall.copyWith(
                      color: colors.conclusionText,
                    ),
                  ),
                ),
              ),
          ],
          // A location without slots takes products straight from here,
          // as a case's empty slot does.
          if (unslotted.isNotEmpty || (!location.isCase && !viewOnly))
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (location.isCase)
                    const SectionLabel('Not in a slot')
                  else
                    const SectionLabel('Products'),
                  CardList(
                    children: [
                      for (final product in unslotted)
                        ProductRow(
                          key: ValueKey('product-${product.id}'),
                          product: product,
                          locations: tree,
                          showLocation: false,
                          count: [
                            for (final s in product.places)
                              if (location.isCase
                                  ? outsideSlots(location, s)
                                  : s.locationId == location.id)
                                s.count,
                          ].sum,
                          onTap: () => context.push('/product/${product.id}'),
                          onLongPress: () =>
                              showProductMenu(context, ref, product),
                        ),
                      if (!location.isCase && !viewOnly)
                        AddRow(
                          key: const ValueKey('place-add-product'),
                          label: 'Add a product',
                          onTap: () => fillSlot(context, ref, location, null),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          if (here.isEmpty && children.isEmpty && !location.isCase && viewOnly)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(
                  'Nothing here yet.',
                  style: PasTypography.bodyStandard.copyWith(
                    color: colors.conclusionText,
                  ),
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: PasSpacing.section)),
        ],
      ),
    );
  }
}

/// What can be done to a location: its ⋯ menu, on its row and its page. A
/// case holds slots, not locations, so it has no Add a location inside.
List<(String, String)> _locationActions(Location location) => [
  if (!location.isCase) ('add-inside', 'Add a location inside'),
  ('edit', 'Edit'),
  ('move-to', 'Move to…'),
  ('move-contents', 'Move contents…'),
  ('delete', 'Delete location'),
];

/// Asks which action, as a sheet. Null when dismissed, or view only (a
/// location's actions all change it).
Future<String?> askLocationAction(
  BuildContext context,
  WidgetRef ref,
  Location location,
) async {
  if (ref.read(viewOnlyProvider)) return null;
  unawaited(HapticFeedback.mediumImpact());
  final path = ref.read(locationTreeProvider).label(location.id);
  return showSheet<String>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(location.name, style: PasTypography.title),
            subtitle: path == location.name ? null : Text(path),
          ),
          for (final (value, label) in _locationActions(location))
            ListTile(
              key: ValueKey('location-menu-$value'),
              title: Text(
                label,
                style: value == 'delete'
                    ? TextStyle(color: context.pasColors.destructiveAction)
                    : null,
              ),
              onTap: () => Navigator.pop(context, value),
            ),
        ],
      ),
    ),
  );
}

/// The actions of [location] as a sheet, for a press and hold on its row.
Future<void> showLocationMenu(
  BuildContext context,
  WidgetRef ref,
  Location location,
) async {
  final choice = await askLocationAction(context, ref, location);
  if (choice == null || !context.mounted) return;
  await locationAction(context, ref, location, choice);
}

/// Does [choice] to [location]. True when the location was deleted.
Future<bool> locationAction(
  BuildContext context,
  WidgetRef ref,
  Location location,
  String choice,
) async {
  switch (choice) {
    case 'add-inside':
      await showLocationEditor(context, parentId: location.id);
    case 'edit':
      await showLocationEditor(context, existing: location);
    case 'move-to':
      await _moveLocation(context, ref, location);
    case 'move-contents':
      await _moveContents(context, ref, location);
    case 'delete':
      return deleteLocationWithConfirm(context, ref, location);
  }
  return false;
}

/// Move to…: [location], with everything inside it, goes inside another
/// location or to the top level. Not into itself, anything inside it, or a
/// case (a case holds slots, not locations).
Future<void> _moveLocation(
  BuildContext context,
  WidgetRef ref,
  Location location,
) async {
  final tree = ref.read(locationTreeProvider);
  final choice = await pickLocation(
    context,
    title: 'Move ${location.name} to',
    current: location.parentId,
    noneLabel: 'Top level',
    exclude: {
      location.id,
      for (final l in tree.all)
        if (l.isCase) l.id,
    },
  );
  if (choice == null || !context.mounted) return;
  if (choice.locationId == location.parentId) return;
  final service = ref.read(inventoryServiceProvider);
  final before = location.parentId;
  await service.updateLocation(
    location.copyWith(parentId: () => choice.locationId),
  );
  if (!context.mounted) return;
  final to = choice.locationId == null
      ? 'the top level'
      : tree[choice.locationId]!.name;
  showMessage(
    context,
    'Moved ${location.name} to $to',
    onUndo: () async {
      final now = ref.read(locationTreeProvider)[location.id];
      if (now != null) {
        await service.updateLocation(now.copyWith(parentId: () => before));
      }
    },
  );
}

/// Moves everything in [location] to another place, then offers to delete
/// the now-empty place. Checked first: into a case, every bottle needs an
/// empty slot, and a case cannot take the locations inside [location]. If
/// it does not all fit, nothing moves.
Future<void> _moveContents(
  BuildContext context,
  WidgetRef ref,
  Location location,
) async {
  final tree = ref.read(locationTreeProvider);
  final products = ref.read(productsProvider).value ?? const <Product>[];
  final inner = tree.childrenOf(location.id);
  final contents = contentsOf(location, products);
  if (contents.isEmpty && inner.isEmpty) {
    showMessage(context, '${location.name} is empty.');
    return;
  }
  Location? target;
  while (target == null) {
    // The place itself, and everything inside it, cannot be the target.
    final choice = await pickLocation(
      context,
      title: 'Move contents to',
      allowNone: false,
      exclude: {location.id},
    );
    if (choice == null || !context.mounted) return;
    final picked = tree[choice.locationId];
    if (picked == null) return;
    String? problem;
    String? title;
    if (picked.isCase && inner.isNotEmpty) {
      title = "${picked.name} can't hold locations";
      problem =
          'A case holds slots, not locations, and ${location.name} has '
          '${inner.length == 1 ? 'a location' : '${inner.length} locations'} '
          'inside it. Nothing was moved.';
    } else {
      final room = roomFor(picked, contents, products);
      if (room.needed > room.free) {
        title = 'Not enough room in ${picked.name}';
        problem = notEnoughRoom(
          what: location.name,
          into: picked.name,
          needed: room.needed,
          free: room.free,
        );
      }
    }
    if (problem == null) {
      target = picked;
    } else {
      final again = await showCannotMove(
        context,
        title: title!,
        message: problem,
      );
      if (!again || !context.mounted) return;
    }
  }

  final service = ref.read(inventoryServiceProvider);
  final (:moved, :left) = await service.moveContents(location, target);
  if (!context.mounted) return;
  final delete =
      left == 0 &&
      await confirm(
        context,
        title: 'Delete ${location.name}?',
        action: 'Delete',
        destructive: true,
      );
  if (delete) {
    await service.deleteLocation(location);
    if (context.mounted) context.pop();
  }
  if (context.mounted) {
    showMessage(
      context,
      moved == 1
          ? 'Moved 1 product to ${target.name}'
          : 'Moved $moved products to ${target.name}',
    );
  }
}

/// Which of the products sharing a slot: asks only when there is more than
/// one.
Future<Product?> _whichOne(BuildContext context, List<Product> held) async {
  if (held.length < 2) return held.firstOrNull;
  return showSheet<Product>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Products share this slot: the menu is for one of them.
          PasSheetHeader(
            title: 'Which product?',
            leadingLabel: 'Cancel',
            onLeading: () => Navigator.pop(context),
          ),
          for (final product in held)
            ListTile(
              title: Text(product.title),
              subtitle: product.detailLine.isEmpty
                  ? null
                  : Text(product.detailLine),
              onTap: () => Navigator.pop(context, product),
            ),
        ],
      ),
    ),
  );
}

/// [product]'s place in [slot] of [location].
Stock _stockIn(Product product, Location location, int slot) =>
    product.places.firstWhere(
      (s) => s.locationId == location.id && s.slot == slot,
      orElse: () => Stock(locationId: location.id, slot: slot),
    );

/// A case as a list: one row per slot in order, with full names, so a big
/// case reads easily on a phone. A slot holding more than one shows each;
/// an empty slot is a row that adds to it.
class _CaseList extends ConsumerWidget {
  const _CaseList({required this.location, required this.products});

  final Location location;
  final List<Product> products;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final viewOnly = ref.watch(viewOnlyProvider);
    final tree = ref.watch(locationTreeProvider);
    final bySlot = slotOccupancy(location, products);
    Widget number(int slot) => SizedBox(
      width: 44,
      child: Padding(
        padding: const EdgeInsets.only(left: PasSpacing.comfortable),
        child: Text(
          '$slot',
          style: PasTypography.bodySmall.copyWith(
            color: colors.conclusionText,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(top: PasSpacing.compact),
      child: CardList(
        children: [
          for (var slot = 1; slot <= (location.slotCount ?? 0); slot++)
            if (bySlot[slot] case final held?)
              for (final product in held)
                Row(
                  children: [
                    number(slot),
                    Expanded(
                      child: ProductRow(
                        key: ValueKey('product-${product.id}'),
                        product: product,
                        locations: tree,
                        showLocation: false,
                        count: _stockIn(product, location, slot).count,
                        onTap: () => context.push('/product/${product.id}'),
                        onLongPress: () => showSlotMenu(
                          context,
                          ref,
                          product,
                          _stockIn(product, location, slot),
                        ),
                      ),
                    ),
                  ],
                )
            else
              InkWell(
                key: ValueKey('slot-row-$slot'),
                onTap: viewOnly
                    ? null
                    : () => fillSlot(context, ref, location, slot),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: PasSpacing.standard,
                  ),
                  child: Row(
                    children: [
                      number(slot),
                      // Lined up with the names: a ProductRow's own inset.
                      const SizedBox(width: PasSpacing.page),
                      Expanded(
                        child: Text(
                          'Empty',
                          style: PasTypography.bodyStandard.copyWith(
                            color: colors.conclusionText,
                          ),
                        ),
                      ),
                      if (!viewOnly)
                        Padding(
                          padding: const EdgeInsets.only(
                            right: PasSpacing.comfortable,
                          ),
                          child: Icon(
                            Icons.add,
                            size: 20,
                            color: colors.primaryAction,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
