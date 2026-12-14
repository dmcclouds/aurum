import 'package:flutter/material.dart';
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
    final unplaced = products
        .where((p) => p.locationId == null || tree[p.locationId] == null)
        .length;

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        title: const Text('Locations'),
        actions: [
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
      ),
      body: tree.roots.isEmpty
          ? Center(
              child: PasEmptyState(
                icon: Icons.place_outlined,
                title: 'No locations yet',
                message:
                    'Cabinets, shelves, and cases with numbered slots. Have a '
                    "maker's kit? Tap Kits to add it, filled.",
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
                      _placeRow(context, tree, location, products),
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
                          ? '1 product has no location.'
                          : '$unplaced products have no location.',
                      style: PasTypography.bodySmall.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                  ),
                if (templates.isNotEmpty) ...[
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
                      'Save a filled case as a template, then use it to fill '
                      'another case.',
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
          PopupMenuButton<String>(
            key: const ValueKey('place-menu'),
            onSelected: (choice) => _onMenu(context, ref, location, choice),
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'edit', child: Text('Edit location')),
              const PopupMenuItem(
                value: 'inside',
                child: Text('Add a location inside'),
              ),
              const PopupMenuItem(
                key: ValueKey('kit-here'),
                value: 'kit-here',
                child: Text('Add a kit here'),
              ),
              const PopupMenuItem(
                key: ValueKey('move-contents'),
                value: 'move-contents',
                child: Text('Move contents'),
              ),
              if (location.isCase) ...[
                const PopupMenuItem(
                  value: 'save-template',
                  child: Text('Save as template'),
                ),
                const PopupMenuItem(
                  value: 'fill',
                  child: Text('Fill from a template'),
                ),
              ],
              const PopupMenuItem(
                value: 'delete',
                child: Text('Delete location'),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: GoldFab(
        key: const ValueKey('add-here'),
        tooltip: 'Add here',
        onPressed: () =>
            context.push('/add', extra: AddRequest(locationId: location.id)),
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
                    _placeRow(context, tree, child, products),
                ],
              ),
            ),
          if (location.isCase)
            SliverToBoxAdapter(
              child: CaseGrid(
                location: location,
                products: products,
                shrinkWrap: true,
                onSlotTap: (slot, occupant) => occupant == null
                    ? context.push(
                        '/add',
                        extra: AddRequest(locationId: location.id, slot: slot),
                      )
                    : context.push('/product/${occupant.id}'),
              ),
            ),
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
                        ProductRow(
                          key: ValueKey('product-${product.id}'),
                          product: product,
                          locations: tree,
                          now: now,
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

  Future<void> _onMenu(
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
        if (await deleteLocationWithConfirm(context, ref, location) &&
            context.mounted) {
          context.pop();
        }
      case 'save-template':
        final name = await askText(
          context,
          title: 'Name this template',
          initial: location.name,
          hint: 'e.g. Travel case',
        );
        if (name == null) return;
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
        if (template == null || !context.mounted) return;
        final added = await addWithPaywall(
          context,
          ({partial = false}) => service.fillCaseFromTemplate(
            template,
            location,
            partial: partial,
          ),
        );
        if (added != null && context.mounted) {
          showMessage(
            context,
            added.isEmpty
                ? 'Those slots are already filled.'
                : 'Added ${added.length} remedies.',
          );
        }
    }
  }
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
    message: 'It is empty now.',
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
