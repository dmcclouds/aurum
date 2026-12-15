import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/inventory_rules.dart';
import '../../domain/product.dart';
import '../common/widgets.dart';
import '../places/place_rows.dart';

/// An order of [product] arrived: how many, and where to put them, starting
/// where the last one was. Takes it off the Reorder list.
Future<void> receiveProduct(
  BuildContext context,
  WidgetRef ref,
  Product product,
) async {
  final result = await showPasModalSheet<Stock>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _ReceiveSheet(product: product),
  );
  if (result == null || !context.mounted) return;
  final service = ref.read(inventoryServiceProvider);
  await service.receive(
    product,
    locationId: result.locationId,
    slot: result.slot,
    count: result.count,
  );
  if (context.mounted) {
    showMessage(
      context,
      'Received ${product.title}',
      onUndo: () => service.updateProduct(product),
    );
  }
}

class _ReceiveSheet extends ConsumerStatefulWidget {
  const _ReceiveSheet({required this.product});

  final Product product;

  @override
  ConsumerState<_ReceiveSheet> createState() => _ReceiveSheetState();
}

class _ReceiveSheetState extends ConsumerState<_ReceiveSheet> {
  int _count = 1;
  late Stock _place = receivingPlace(widget.product) ?? const Stock();

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final tree = ref.watch(locationTreeProvider);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PasSheetHeader(
            title: 'Received',
            leadingLabel: 'Cancel',
            onLeading: () => Navigator.pop(context),
            trailingLabel: 'Done',
            onTrailing: () => Navigator.pop(
              context,
              Stock(
                locationId: _place.locationId,
                slot: _place.slot,
                count: _count,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(PasSpacing.page),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.product.title,
                  style: PasTypography.title.copyWith(
                    color: colors.evidenceText,
                  ),
                ),
                const SizedBox(height: PasSpacing.comfortable),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'How many',
                        style: PasTypography.bodyStandard.copyWith(
                          color: colors.evidenceText,
                        ),
                      ),
                    ),
                    QuantityStepper(
                      id: '-received',
                      value: _count,
                      onChanged: (count) => setState(() => _count = count),
                    ),
                  ],
                ),
                const SizedBox(height: PasSpacing.comfortable),
                PasListSection(
                  backgroundColor: colors.elevatedSurface,
                  children: [
                    PasListRow(
                      key: const ValueKey('receive-place'),
                      title: 'Put it in',
                      subtitle: placeLabel(tree, _place),
                      onTap: () async {
                        final picked = await pickPlace(
                          context,
                          ref,
                          current: _place.locationId,
                          title: 'Put it in',
                        );
                        if (picked != null) setState(() => _place = picked);
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
