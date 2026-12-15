import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/inventory_rules.dart';
import '../../domain/location.dart';
import '../../domain/product.dart';
import '../common/widgets.dart';
import '../product/product_form_screen.dart';
import '../product/quick_actions.dart';
import 'case_grid.dart';
import 'fill_slot.dart';
import 'location_editor.dart';
import 'location_picker.dart';
import 'maker_kits_sheet.dart';

/// Counts what is in [location] and everything inside it.
int _countIn(LocationTree tree, Location location, List<Product> products) {
  final scope = tree.subtreeIds(location.id);
  return products
      .expand((p) => p.places)
      .where((s) => scope.contains(s.locationId))
      .fold(0, (sum, s) => sum + s.count);
}

class PlacesScreen extends ConsumerWidget {
  const PlacesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final tree = ref.watch(locationTreeProvider);
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final viewOnly = ref.watch(viewOnlyProvider);
    final unplaced = products
        .where(
          (p) => p.places.any(
            (s) => s.locationId == null || tree[s.locationId] == null,
          ),
        )
        .length;

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        title: const Text('Locations'),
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
              onPressed: () => showLocationEditor(context),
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
              child: PasEmptyState(
                icon: Icons.place_outlined,
                title: 'No locations yet',
                message:
                    "Cabinets, shelves and cases. For a maker's kit, tap "
                    'Kits.',
                primaryActionLabel: 'Add a location',
                onPrimaryAction: () => showLocationEditor(context),
              ),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: PasSpacing.section),
              children: [
                const SizedBox(height: PasSpacing.compact),
                CardList(
                  children: [
                    for (final location in tree.roots)
                      _placeRow(context, ref, tree, location, products),
                  ],
                ),
                if (unplaced > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      PasSpacing.page,
                      PasSpacing.standard,
                      PasSpacing.page,
                      0,
                    ),
                    child: Text(
                      unplaced == 1
                          ? '1 product without a location'
                          : '$unplaced products without a location',
                      style: PasTypography.bodySmall.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

Widget _placeRow(
  BuildContext context,
  WidgetRef ref,
  LocationTree tree,
  Location location,
  List<Product> products,
) {
  final count = _countIn(tree, location, products);
  final children = tree.childrenOf(location.id).length;
  final parts = [
    if (location.isCase) '${location.slotCount} slots',
    if (children > 0)
      children == 1 ? '1 location inside' : '$children locations inside',
    count == 1 ? '1 product' : '$count products',
  ];
  return CardRow(
    key: ValueKey('place-${location.id}'),
    title: location.name,
    subtitle: parts.join(' · '),
    icon: location.isCase ? Icons.grid_view_rounded : Icons.place_outlined,
    onTap: () => context.push('/places/${location.id}'),
    onLongPress: () => showLocationMenu(context, ref, location),
  );
}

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
        appBar: AppBar(),
        body: const Center(child: Text('This location was deleted.')),
      );
    }

    final here =
        products.where((p) => p.locationIds.contains(location.id)).toList()
          ..sort(
            (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
          );
    // In a case everything has a slot; something left without one (from
    // an older version, or a place deleted around it) still shows.
    final unslotted = [
      for (final p in here)
        if (!location.isCase ||
            p.places.any((s) => s.locationId == location.id && s.slot == null))
          p,
    ];
    final heldHere = here
        .expand((p) => p.places)
        .where((s) => s.locationId == location.id)
        .fold(0, (sum, s) => sum + s.count);
    final children = tree.childrenOf(location.id);
    final path = tree.pathTo(location.id);
    final parentLabel = path.length > 1
        ? path.sublist(0, path.length - 1).map((l) => l.name).join(' › ')
        : null;
    final free = location.isCase
        ? (location.slotCount! - slotOccupancy(location, products).length)
        : 0;

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        title: Text(location.name),
        actions: [
          if (!viewOnly)
            PopupMenuButton<String>(
              key: const ValueKey('place-menu'),
              onSelected: (choice) async {
                final deleted = await locationAction(
                  context,
                  ref,
                  location,
                  choice,
                );
                if (deleted && context.mounted) context.pop();
              },
              itemBuilder: (_) => [
                for (final (value, label) in _locationActions(location))
                  PopupMenuItem(
                    key: ValueKey(value),
                    value: value,
                    child: Text(label),
                  ),
              ],
            ),
        ],
      ),
      floatingActionButton: viewOnly
          ? null
          : GoldFab(
              key: const ValueKey('add-here'),
              tooltip: 'Add here',
              onPressed: () => context.push(
                '/add',
                extra: AddRequest(locationId: location.id),
              ),
            ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                PasSpacing.page,
                0,
                PasSpacing.page,
                PasSpacing.compact,
              ),
              child: Text(
                [
                  ?parentLabel,
                  if (location.isCase)
                    '$free of ${location.slotCount} slots free',
                  heldHere == 1 ? '1 product' : '$heldHere products',
                ].join(' · '),
                style: PasTypography.bodySmall.copyWith(
                  color: colors.conclusionText,
                ),
              ),
            ),
          ),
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
          ],
          if (unslotted.isNotEmpty)
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (location.isCase)
                    const SectionLabel('Not in a slot')
                  else if (children.isNotEmpty)
                    const SectionLabel('Products')
                  else
                    const SizedBox(height: PasSpacing.compact),
                  CardList(
                    children: [
                      for (final product in unslotted)
                        ProductRow(
                          key: ValueKey('product-${product.id}'),
                          product: product,
                          locations: tree,
                          showLocation: false,
                          onTap: () => context.push('/product/${product.id}'),
                          onLongPress: () =>
                              showProductMenu(context, ref, product),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          if (here.isEmpty && children.isEmpty && !location.isCase)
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
          const SliverToBoxAdapter(
            child: SizedBox(height: PasSpacing.fabClearance),
          ),
        ],
      ),
    );
  }
}

/// What can be done to a location: its ••• menu, and the sheet a press and
/// hold on its row opens.
List<(String, String)> _locationActions(Location location) => [
  ('edit', 'Edit location'),
  ('move-contents', 'Move contents'),
  ('delete', 'Delete location'),
];

/// The actions of [location] as a sheet, for a press and hold on its row.
Future<void> showLocationMenu(
  BuildContext context,
  WidgetRef ref,
  Location location,
) async {
  // View only: a location's actions all change it.
  if (ref.read(viewOnlyProvider)) return;
  unawaited(HapticFeedback.mediumImpact());
  final choice = await showPasModalSheet<String>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(title: Text(location.name, style: PasTypography.title)),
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
    case 'edit':
      await showLocationEditor(context, existing: location);
    case 'move-contents':
      await _moveContents(context, ref, location);
    case 'delete':
      return deleteLocationWithConfirm(context, ref, location);
  }
  return false;
}

/// Moves everything in [location] to another place, then offers to delete
/// the now-empty place.
Future<void> _moveContents(
  BuildContext context,
  WidgetRef ref,
  Location location,
) async {
  final tree = ref.read(locationTreeProvider);
  final products = ref.read(productsProvider).value ?? const <Product>[];
  final hasContents =
      products.any((p) => p.locationIds.contains(location.id)) ||
      tree.childrenOf(location.id).isNotEmpty;
  if (!hasContents) {
    showMessage(context, '${location.name} is empty.');
    return;
  }
  // The place itself, and everything inside it, cannot be the target.
  final choice = await pickLocation(
    context,
    title: 'Move contents to',
    allowNone: false,
    exclude: {location.id},
  );
  if (choice == null || !context.mounted) return;
  final target = tree[choice.locationId];
  if (target == null) return;

  final service = ref.read(inventoryServiceProvider);
  final (:moved, :left) = await service.moveContents(location, target);
  if (!context.mounted) return;
  // Into a full case, some may have stayed: the place is not empty then.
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
      [
        moved == 1
            ? 'Moved 1 product to ${target.name}'
            : 'Moved $moved products to ${target.name}',
        if (left > 0) '$left stayed: no free slot',
      ].join(' · '),
    );
  }
}

/// Which of the products sharing a slot: asks only when there is more than
/// one.
Future<Product?> _whichOne(BuildContext context, List<Product> held) async {
  if (held.length < 2) return held.firstOrNull;
  return showPasModalSheet<Product>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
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
