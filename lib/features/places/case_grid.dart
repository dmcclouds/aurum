import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/inventory_rules.dart';
import '../../domain/location.dart';
import '../../domain/product.dart';
import '../../domain/remedy_catalog.dart';
import '../common/widgets.dart';

/// A case drawn as its numbered slots, each showing what is in it. Empty
/// slots are visible but quiet (an outline and a number), so a gap in the
/// case is a gap on screen. A single remedy shows its repertory
/// abbreviation ("Arn."), so a full case reads at a glance, and its
/// potency in the badge used everywhere; VoiceOver reads the full name.
/// Four across on a phone. A slot kept for a remedy that is out shows it
/// faded, marked Out in red: its place waits for the next bottle.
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

  /// A tap on a slot, with what is in it (empty for an empty slot).
  final void Function(int slot, List<Product> held) onSlotTap;

  /// A press and hold on a filled slot, for its menu.
  final void Function(int slot, List<Product> held)? onSlotLongPress;
  final int? highlight;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    final occupancy = slotOccupancy(location, products);
    final count = location.slotCount ?? 0;
    return GridView.builder(
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: const EdgeInsets.all(PasSpacing.page),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 92,
        mainAxisSpacing: PasSpacing.compact,
        crossAxisSpacing: PasSpacing.compact,
        childAspectRatio: 0.8,
      ),
      itemCount: count,
      itemBuilder: (context, index) {
        final slot = index + 1;
        final held = occupancy[slot] ?? const <Product>[];
        return _SlotTile(
          slot: slot,
          held: held,
          highlighted: slot == highlight,
          onTap: () => onSlotTap(slot, held),
          onLongPress: held.isEmpty || onSlotLongPress == null
              ? null
              : () => onSlotLongPress!(slot, held),
        );
      },
    );
  }
}

/// What a slot tile calls [product]: the repertory abbreviation for a
/// single remedy that has one, else its name.
String slotName(Product product) =>
    (product.kind == ProductKind.single
        ? remedyShortForm(product.name)
        : null) ??
    product.name;

class _SlotTile extends StatelessWidget {
  const _SlotTile({
    required this.slot,
    required this.held,
    required this.highlighted,
    required this.onTap,
    this.onLongPress,
  });

  final int slot;
  final List<Product> held;
  final bool highlighted;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final p = held.firstOrNull;
    final others = held.length - 1;
    // Kept for it while it is out: shown faded, marked Out.
    final out = p != null && p.isOut;
    final border = highlighted
        ? Border.all(color: colors.primaryAction, width: 2)
        : Border.all(
            color: p == null
                ? colors.divider.withValues(alpha: .7)
                : colors.divider,
          );

    return Semantics(
      button: true,
      label: p == null
          ? 'Slot $slot, empty'
          : [
              'Slot $slot',
              for (final product in held)
                product.isOut ? '${product.title}, out' : product.title,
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
            color: p == null || out
                ? Colors.transparent
                : colors.elevatedSurface,
            borderRadius: PasRadius.mediumRadius,
            border: border,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$slot',
                style: PasTypography.caption.copyWith(
                  color: colors.conclusionText,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (p != null) ...[
                const SizedBox(height: 2),
                Expanded(
                  child: Text(
                    slotName(p),
                    key: ValueKey('slot-name-$slot'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: PasTypography.bodySmall.copyWith(
                      color: out ? colors.conclusionText : colors.evidenceText,
                      fontWeight: FontWeight.w600,
                      height: 1.15,
                    ),
                  ),
                ),
                Row(
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: out
                            ? StatePill(
                                'Out',
                                key: ValueKey('slot-out-$slot'),
                                ink: context.aurum.empty,
                                tint: context.aurum.emptyTint,
                              )
                            : ProductBadge(product: p),
                      ),
                    ),
                    if (others > 0) ...[
                      const SizedBox(width: 4),
                      Text(
                        '+$others',
                        style: PasTypography.caption.copyWith(
                          color: colors.conclusionText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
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
  return showSheet<int>(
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
