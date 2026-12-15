import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/case_template.dart';
import '../../domain/inventory_rules.dart';
import '../../domain/location.dart';
import '../../domain/product.dart';
import '../common/widgets.dart';
import '../paywall/paywall.dart';
import '../product/product_form_screen.dart';
import '../product/quick_actions.dart';
import 'case_grid.dart';
import 'location_editor.dart';
import 'location_picker.dart';
import 'maker_kits_sheet.dart';

/// Counts what is in [location] and everything inside it.
int _countIn(LocationTree tree, Location location, List<Product> products) {
  final scope = tree.subtreeIds(location.id);
  return products.where((p) => scope.contains(p.locationId)).length;
}

class PlacesScreen extends ConsumerWidget {
  const PlacesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final tree = ref.watch(locationTreeProvider);
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final templates =
        ref.watch(templatesProvider).value ?? const <CaseTemplate>[];
    final viewOnly = ref.watch(viewOnlyProvider);
    final unplaced = products
        .where((p) => p.locationId == null || tree[p.locationId] == null)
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
                // Templates exist to fill cases: nothing to do with them
                // View only.
                if (templates.isNotEmpty && !viewOnly) ...[
                  const SectionLabel('Case templates'),
                  CardList(
                    children: [
                      for (final template in templates)
                        CardRow(
                          title: template.name,
                          subtitle:
                              '${template.slots.length} remedies · ${template.slotCount} slots',
                          icon: Icons.content_copy_outlined,
                          onTap: () => _templateActions(context, ref, template),
                        ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      PasSpacing.page,
                      PasSpacing.compact,
                      PasSpacing.page,
                      0,
                    ),
                    child: Text(
                      'Save a filled case as a template to fill others.',
                      style: PasTypography.bodySmall.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  Future<void> _templateActions(
    BuildContext context,
    WidgetRef ref,
    CaseTemplate template,
  ) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(template.name, style: PasTypography.title)),
            for (final slot in template.slots.take(6))
              ListTile(dense: true, title: Text('${slot.slot}. ${slot.title}')),
            if (template.slots.length > 6)
              ListTile(
                dense: true,
                title: Text('and ${template.slots.length - 6} more'),
              ),
            ListTile(
              leading: Icon(
                Icons.delete_outline,
                color: context.pasColors.destructiveAction,
              ),
              title: Text(
                'Delete template',
                style: TextStyle(color: context.pasColors.destructiveAction),
              ),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (choice == 'delete') {
      await ref.read(repositoryProvider).deleteTemplate(template.id);
    }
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
    final now = ref.watch(clockProvider)();
    final asList = ref.watch(caseAsListProvider).value ?? false;
    final viewOnly = ref.watch(viewOnlyProvider);

    if (location == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This location was deleted.')),
      );
    }

    final here = products.where((p) => p.locationId == location.id).toList()
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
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
                  here.length == 1 ? '1 product' : '${here.length} products',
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
                  ? _CaseList(location: location, products: products, now: now)
                  : CaseGrid(
                      location: location,
                      products: products,
                      shrinkWrap: true,
                      onSlotLongPress: (occupant) =>
                          showProductMenu(context, ref, occupant),
                      onSlotTap: (slot, occupant) {
                        if (occupant != null) {
                          context.push('/product/${occupant.id}');
                        } else if (!viewOnly) {
                          _addToSlot(context, location, slot);
                        }
                      },
                    ),
            ),
          ],
          if (here.any((p) => !location.isCase || p.slot == null))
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
                      for (final product in here.where(
                        (p) => !location.isCase || p.slot == null,
                      ))
                        SwipeToDelete(
                          product: product,
                          child: ProductRow(
                            key: ValueKey('product-${product.id}'),
                            product: product,
                            locations: tree,
                            now: now,
                            showLocation: false,
                            onTap: () => context.push('/product/${product.id}'),
                            onLongPress: () =>
                                showProductMenu(context, ref, product),
                          ),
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
  ('inside', 'Add a location inside'),
  ('kit-here', 'Add a kit here'),
  ('move-contents', 'Move contents'),
  if (location.isCase) ...[
    ('save-template', 'Save as template'),
    ('fill', 'Fill from a template'),
  ],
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
  final service = ref.read(inventoryServiceProvider);
  switch (choice) {
    case 'edit':
      await showLocationEditor(context, existing: location);
    case 'inside':
      await showLocationEditor(context, parentId: location.id);
    case 'kit-here':
      await addMakerKit(context, ref, parentId: location.id);
    case 'move-contents':
      await _moveContents(context, ref, location);
    case 'delete':
      return deleteLocationWithConfirm(context, ref, location);
    case 'save-template':
      final name = await askText(
        context,
        title: 'Name this template',
        initial: location.name,
        hint: 'e.g. Travel case',
      );
      if (name == null) return false;
      final template = await service.saveCaseAsTemplate(location, name);
      if (context.mounted) {
        showMessage(
          context,
          'Saved ${template.name} with ${template.slots.length} remedies.',
        );
      }
    case 'fill':
      final templates =
          ref.read(templatesProvider).value ?? const <CaseTemplate>[];
      final template = await showModalBottomSheet<CaseTemplate>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.8,
            ),
            child: ListView(
              shrinkWrap: true,
              children: [
                const ListTile(title: Text('Fill empty slots from')),
                for (final t in templates)
                  ListTile(
                    title: Text(t.name),
                    subtitle: Text('${t.slots.length} remedies'),
                    onTap: () => Navigator.pop(context, t),
                  ),
                ListTile(
                  key: const ValueKey('fill-from-kit'),
                  leading: const Icon(Icons.medical_services_outlined),
                  title: const Text("A maker's kit"),
                  onTap: () async {
                    final kit = await pickMakerKit(
                      context,
                      title: 'Fill from a kit',
                    );
                    if (kit != null && context.mounted) {
                      Navigator.pop(context, kit.template);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      );
      if (template == null || !context.mounted) return false;
      final added = await addWithPaywall(
        context,
        ({partial = false}) =>
            service.fillCaseFromTemplate(template, location, partial: partial),
      );
      if (added != null && context.mounted) {
        showMessage(
          context,
          added.isEmpty
              ? 'No empty slots to fill.'
              : 'Added ${added.length} remedies.',
        );
      }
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
      products.any((p) => p.locationId == location.id) ||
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
  final count = await service.moveContents(location, target);
  if (!context.mounted) return;
  final delete = await confirm(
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
      count == 1
          ? 'Moved 1 product to ${target.name}'
          : 'Moved $count products to ${target.name}',
    );
  }
}

void _addToSlot(BuildContext context, Location location, int slot) =>
    context.push(
      '/add',
      extra: AddRequest(locationId: location.id, slot: slot),
    );

/// A case as a list: one row per slot in order, with full names, so a big
/// case reads easily on a phone. A slot holding more than one shows each;
/// an empty slot is a row that adds to it.
class _CaseList extends ConsumerWidget {
  const _CaseList({
    required this.location,
    required this.products,
    required this.now,
  });

  final Location location;
  final List<Product> products;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final viewOnly = ref.watch(viewOnlyProvider);
    final tree = ref.watch(locationTreeProvider);
    final bySlot = <int, List<Product>>{};
    for (final p in products) {
      if (p.locationId == location.id && p.slot != null) {
        bySlot.putIfAbsent(p.slot!, () => []).add(p);
      }
    }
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
                SwipeToDelete(
                  product: product,
                  child: Row(
                    children: [
                      number(slot),
                      Expanded(
                        child: ProductRow(
                          key: ValueKey('product-${product.id}'),
                          product: product,
                          locations: tree,
                          now: now,
                          showLocation: false,
                          onTap: () => context.push('/product/${product.id}'),
                          onLongPress: () =>
                              showProductMenu(context, ref, product),
                        ),
                      ),
                    ],
                  ),
                )
            else
              InkWell(
                key: ValueKey('slot-row-$slot'),
                onTap: viewOnly
                    ? null
                    : () => _addToSlot(context, location, slot),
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
