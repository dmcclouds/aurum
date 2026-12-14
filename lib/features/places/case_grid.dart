import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/inventory_rules.dart';
import '../../domain/location.dart';
import '../../domain/product.dart';

/// A case drawn as its numbered slots, each showing what is in it. Empty
/// slots are visible, so a gap in the case is a gap on screen.
class CaseGrid extends StatelessWidget {
  const CaseGrid({
    required this.location,
    required this.products,
    required this.onSlotTap,
    this.onSlotLongPress,
    this.highlight,
    this.shrinkWrap = false,
    super.key,
  });

  final Location location;
  final List<Product> products;
  final void Function(int slot, Product? occupant) onSlotTap;

  /// A press and hold on a filled slot, for the product's quick menu.
  final void Function(Product occupant)? onSlotLongPress;
  final int? highlight;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    final occupancy = slotOccupancy(location, products);
    // A slot can hold more than one (Keep both); the tile says so.
    final held = <int, int>{};
    for (final p in products) {
      if (p.locationId == location.id && p.slot != null) {
        held[p.slot!] = (held[p.slot!] ?? 0) + 1;
      }
    }
    final count = location.slotCount ?? 0;
    return GridView.builder(
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: const EdgeInsets.all(PasSpacing.page),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 116,
        mainAxisSpacing: PasSpacing.compact,
        crossAxisSpacing: PasSpacing.compact,
        childAspectRatio: 1.05,
      ),
      itemCount: count,
      itemBuilder: (context, index) {
        final slot = index + 1;
        return _SlotTile(
          slot: slot,
          product: occupancy[slot],
          others: (held[slot] ?? 1) - 1,
          highlighted: slot == highlight,
          onTap: () => onSlotTap(slot, occupancy[slot]),
          onLongPress: occupancy[slot] == null || onSlotLongPress == null
              ? null
              : () => onSlotLongPress!(occupancy[slot]!),
        );
      },
    );
  }
}

class _SlotTile extends StatelessWidget {
  const _SlotTile({
    required this.slot,
    required this.product,
    required this.highlighted,
    required this.onTap,
    this.others = 0,
    this.onLongPress,
  });

  final int slot;
  final Product? product;

  /// How many more products share this slot.
  final int others;
  final bool highlighted;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final aurum = context.aurum;
    final p = product;
    final border = highlighted
        ? Border.all(color: colors.primaryAction, width: 2)
        : p == null
        ? Border.all(color: colors.divider, width: 1.2)
        : Border.all(
            color: p.level == null
                ? colors.divider
                : aurum.level(p.level!).withValues(alpha: 0.35),
          );

    return Semantics(
      button: true,
      label: p == null
          ? 'Slot $slot, empty'
          : [
              'Slot $slot',
              p.title,
              if (others > 0) 'and $others more',
              if (p.level != null) levelLabel(p.level!),
            ].join(', '),
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('slot-$slot'),
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: PasRadius.mediumRadius,
        child: Container(
          padding: const EdgeInsets.all(PasSpacing.compact),
          decoration: BoxDecoration(
            color: p == null ? Colors.transparent : colors.elevatedSurface,
            borderRadius: PasRadius.mediumRadius,
            border: border,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '$slot',
                    style: PasTypography.caption.copyWith(
                      color: colors.conclusionText,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  if (p?.level != null)
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: aurum.level(p!.level!),
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
              const Spacer(),
              if (p == null)
                Icon(Icons.add, size: 18, color: colors.divider)
              else ...[
                Text(
                  p.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: PasTypography.bodySmall.copyWith(
                    color: colors.evidenceText,
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                  ),
                ),
                Text(
                  [
                    ?p.potency?.label,
                    if (others > 0) '+$others more',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PasTypography.caption.copyWith(
                    color: colors.primaryAction,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks which slot of the case [locationId] to use, starting on the first
/// free one. Returns null if dismissed.
Future<int?> askSlot(BuildContext context, WidgetRef ref, String locationId) {
  final location = ref.read(locationTreeProvider)[locationId];
  if (location == null || !location.isCase) return Future.value();
  final products = ref.read(productsProvider).value ?? const <Product>[];
  final suggested = nextFreeSlot(location, products);
  return showPasModalSheet<int>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          children: [
            PasSheetHeader(
              title: 'Which slot in ${location.name}?',
              leadingLabel: 'Cancel',
              onLeading: () => Navigator.pop(context),
              trailingLabel: suggested == null ? null : 'Slot $suggested',
              onTrailing: suggested == null
                  ? null
                  : () => Navigator.pop(context, suggested),
            ),
            Expanded(
              child: CaseGrid(
                location: location,
                products: products,
                highlight: suggested,
                onSlotTap: (slot, _) => Navigator.pop(context, slot),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// When [product] goes into a slot that already holds something, asks what
/// to do: keep both there, replace (the other leaves its slot but stays in
/// the case), or use the next free slot. Returns the product to save and
/// the one to move out of its slot, or null to go back. Used by saving and
/// by Move, so both ask the same way.
Future<(Product, Product?)?> resolveSlot(
  BuildContext context,
  WidgetRef ref,
  Product product,
) async {
  final location = ref.read(locationTreeProvider)[product.locationId];
  final slot = product.slot;
  if (location == null || !location.isCase || slot == null) {
    return (product, null);
  }
  final others = (ref.read(productsProvider).value ?? const <Product>[])
      .where((p) => p.id != product.id)
      .toList();
  final occupant = slotOccupancy(location, others)[slot];
  if (occupant == null) return (product, null);
  final free = nextFreeSlot(location, others);
  final choice = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog.adaptive(
      title: Text('Slot $slot holds ${occupant.title}'),
      content: Text(
        'Replace moves ${occupant.title} out of the slot; it stays in '
        '${location.name}.',
      ),
      actions: [
        TextButton(
          key: const ValueKey('slot-keep-both'),
          onPressed: () => Navigator.pop(context, 'both'),
          child: const Text('Keep both'),
        ),
        TextButton(
          key: const ValueKey('slot-replace'),
          onPressed: () => Navigator.pop(context, 'replace'),
          child: const Text('Replace'),
        ),
        if (free != null)
          TextButton(
            key: const ValueKey('slot-next-free'),
            onPressed: () => Navigator.pop(context, 'free'),
            child: Text('Use slot $free'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    ),
  );
  return switch (choice) {
    'both' => (product, null),
    'replace' => (product, occupant),
    'free' => (product.copyWith(slot: () => free), null),
    _ => null,
  };
}
