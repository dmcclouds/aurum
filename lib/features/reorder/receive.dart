import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/product.dart';
import '../common/widgets.dart';
import '../places/case_grid.dart';
import '../places/location_picker.dart';

/// Marks [products] as arrived: full, off the list, and put away. Asks
/// where they go, defaulting to where each one was.
Future<void> receiveProducts(
  BuildContext context,
  WidgetRef ref,
  List<Product> products,
) async {
  if (products.isEmpty) return;
  final tree = ref.read(locationTreeProvider);
  final service = ref.read(inventoryServiceProvider);
  final places = products.map((p) => p.locationId).toSet();
  final oldPlace = places.length == 1 && places.single != null
      ? tree.label(
          places.single,
          slot: products.length == 1 ? products.single.slot : null,
        )
      : null;

  final choice = await showPasModalSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PasSheetHeader(
            title: products.length == 1
                ? 'Where is it going?'
                : 'Where are they going?',
            leadingLabel: 'Cancel',
            onLeading: () => Navigator.pop(context),
          ),
          Padding(
            padding: const EdgeInsets.all(PasSpacing.page),
            child: PasListSection(
              children: [
                PasListRow(
                  key: const ValueKey('receive-same-place'),
                  title: oldPlace == null
                      ? 'Back where each one was'
                      : 'Back in $oldPlace',
                  onTap: () => Navigator.pop(context, 'same'),
                ),
                PasListRow(
                  title: 'Somewhere else',
                  onTap: () => Navigator.pop(context, 'other'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;

  if (choice == 'same') {
    await service.receive(products);
  } else {
    final picked = await pickLocation(
      context,
      title: 'Put it in',
      allowNone: false,
    );
    if (picked == null || !context.mounted) return;
    int? slot;
    final location = tree[picked.locationId];
    if (location != null && location.isCase && products.length == 1) {
      slot = await askSlot(context, ref, location.id);
    }
    await service.receive(products, locationId: picked.locationId, slot: slot);
  }
  if (context.mounted) {
    showMessage(
      context,
      products.length == 1
          ? 'Received ${products.single.title}.'
          : 'Received ${products.length}.',
    );
  }
}
