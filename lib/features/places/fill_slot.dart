import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/inventory_filter.dart';
import '../../domain/location.dart';
import '../../domain/product.dart';
import '../common/widgets.dart';
import '../product/product_form_screen.dart';
import 'place_rows.dart';

/// A tap on an empty slot, Add to slot on a filled one, or Add a product
/// on a location's page: put one of the user's products there, or add a
/// new product. A product kept elsewhere asks whether this one moved from
/// there or is a new one. [slot] is null for a location without slots.
Future<void> fillSlot(
  BuildContext context,
  WidgetRef ref,
  Location caseLocation,
  int? slot,
) async {
  final picked = await showSheet<_Pick>(
    context: context,
    isScrollControlled: true,
    builder: (context) =>
        _FillSlotSheet(caseLocation: caseLocation, slot: slot),
  );
  if (picked == null || !context.mounted) return;
  final product = picked.product;
  if (product == null) {
    await context.push(
      '/add',
      extra: AddRequest(locationId: caseLocation.id, slot: slot),
    );
    return;
  }
  final service = ref.read(inventoryServiceProvider);
  final tree = ref.read(locationTreeProvider);
  final here = Stock(locationId: caseLocation.id, slot: slot);
  // The place it is kept most, which is where it most likely came from;
  // never here itself.
  final elsewhere = [
    for (final p in product.places)
      if (p.locationId != here.locationId || p.slot != here.slot) p,
  ]..sort((a, b) => b.count - a.count);
  final from = elsewhere.firstOrNull;
  var moved = false;
  if (from != null) {
    final name = placeLabel(tree, from);
    final choice = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog.adaptive(
        title: Text('Also in $name'),
        actions: [
          TextButton(
            key: const ValueKey('fill-moved'),
            onPressed: () => Navigator.pop(context, true),
            child: Text('Moved from $name'),
          ),
          TextButton(
            key: const ValueKey('fill-new'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Add another'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (choice == null || !context.mounted) return;
    moved = choice;
  }
  if (moved) {
    await service.move(
      product,
      from: from!,
      count: 1,
      toLocationId: caseLocation.id,
      toSlot: slot,
    );
  } else {
    await service.addToExisting(product, [here]);
  }
  if (context.mounted) {
    showMessage(
      context,
      '${product.title} · ${slot == null ? caseLocation.name : 'Slot $slot'}',
      onUndo: () => service.updateProduct(product),
    );
  }
}

/// The user's choice: a product, or none for a new one.
class _Pick {
  const _Pick(this.product);
  final Product? product;
}

class _FillSlotSheet extends ConsumerStatefulWidget {
  const _FillSlotSheet({required this.caseLocation, required this.slot});

  final Location caseLocation;
  final int? slot;

  @override
  ConsumerState<_FillSlotSheet> createState() => _FillSlotSheetState();
}

class _FillSlotSheetState extends ConsumerState<_FillSlotSheet> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final tree = ref.watch(locationTreeProvider);
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final shown = applyInventoryFilter(
      products,
      filter: InventoryFilter(query: _search.text),
      locations: tree,
    );
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PasSheetHeader(
              title: [
                widget.caseLocation.name,
                if (widget.slot case final slot?) 'Slot $slot',
              ].join(' · '),
              leadingLabel: 'Cancel',
              onLeading: () => Navigator.pop(context),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
              child: PasSearchField(
                key: const ValueKey('fill-search'),
                controller: _search,
                hintText: 'Your products',
                onChanged: (_) => setState(() {}),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  if (products.isNotEmpty) const SectionLabel('Your products'),
                  for (final product in shown)
                    ListTile(
                      key: ValueKey('fill-${product.id}'),
                      title: Text(product.title),
                      subtitle: Text(
                        [
                          if (product.detailLine.isNotEmpty) product.detailLine,
                          placesSummary(product, tree),
                        ].join(' · '),
                        style: PasTypography.bodySmall.copyWith(
                          color: colors.conclusionText,
                        ),
                      ),
                      onTap: () => Navigator.pop(context, _Pick(product)),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(PasSpacing.page),
              child: MainButton.icon(
                key: const ValueKey('fill-new-product'),
                icon: Icons.add,
                onPressed: () => Navigator.pop(context, const _Pick(null)),
                label: 'New product',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
