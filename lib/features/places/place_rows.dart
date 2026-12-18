import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/location.dart';
import '../../domain/product.dart';
import '../common/widgets.dart';
import 'case_grid.dart';
import 'location_icon.dart';
import 'location_picker.dart';

/// Where one place is, in words: "Kitchen", "Travel kit › Slot 3", or "No
/// location".
String placeLabel(LocationTree locations, Stock stock) {
  final label = locations.label(stock.locationId, slot: stock.slot);
  return label.isEmpty ? 'No location' : label;
}

/// A place in two lines: where the bottle sits ("Container A · Slot 14"),
/// then what that location is in ("Kitchen › Desk"), null at the top level.
(String, String?) placeLines(LocationTree locations, Stock stock) {
  final path = stock.locationId == null
      ? const <Location>[]
      : locations.pathTo(stock.locationId!);
  if (path.isEmpty) return ('No location', null);
  final main = stock.slot == null
      ? path.last.name
      : '${path.last.name} · Slot ${stock.slot}';
  final within = path.length < 2
      ? null
      : path.sublist(0, path.length - 1).map((l) => l.name).join(' › ');
  return (main, within);
}

/// Asks for a place: a location, then, in a case, a slot (a case with
/// numbered slots always uses one). Returns null if dismissed.
Future<Stock?> pickPlace(
  BuildContext context,
  WidgetRef ref, {
  String? current,
  String title = 'Location',
  Set<String> exclude = const {},
}) async {
  final choice = await pickLocation(
    context,
    current: current,
    title: title,
    exclude: exclude,
  );
  if (choice == null || !context.mounted) return null;
  final location = ref.read(locationTreeProvider)[choice.locationId];
  if (location == null || !location.isCase) {
    return Stock(locationId: choice.locationId);
  }
  final slot = await askSlot(context, ref, location.id);
  if (slot == null) return null;
  return Stock(locationId: location.id, slot: slot);
}

/// A product's places as rows, each with − and + for its count, always at
/// hand. Each row names where the bottle sits, in bold, over what that
/// location is in, so rows stay one shape however deep the outline goes.
class PlaceRows extends ConsumerWidget {
  const PlaceRows({
    required this.places,
    required this.onCount,
    this.onTap,
    this.tapHint,
    this.min = 0,
    this.hint,
    this.placeholder,
    this.lastRow,
    super.key,
  });

  final List<Stock> places;

  /// A row after the places, in the same card: "Another location".
  final Widget? lastRow;

  /// The count of [places] at an index changed.
  final void Function(int index, int count) onCount;

  /// A tap on a place's name: to change the place, or to move what is
  /// there.
  final void Function(int index)? onTap;

  /// What a tap on a place's name does, for VoiceOver: "Move".
  final String? tapHint;
  final int min;

  /// Under a place's name: "next free" for a suggested slot.
  final String? Function(int index)? hint;

  /// In place of a place's name, for one not chosen yet: "Choose a
  /// location".
  final String? Function(int index)? placeholder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tree = ref.watch(locationTreeProvider);
    return CardList(
      children: [
        for (final (index, stock) in places.indexed)
          if (placeholder?.call(index) case final text?)
            _row(context, index, stock, text, null, tree)
          else if (placeLines(tree, stock) case (final main, final within))
            _row(context, index, stock, main, within, tree),
        ?lastRow,
      ],
    );
  }

  Widget _row(
    BuildContext context,
    int index,
    Stock stock,
    String main,
    String? within,
    LocationTree tree,
  ) {
    final colors = context.pasColors;
    final full = within == null ? main : '$within › $main';
    final note = hint?.call(index);
    return Padding(
      key: ValueKey('place-$index'),
      padding: const EdgeInsets.only(left: PasSpacing.comfortable),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              hint: tapHint,
              child: InkWell(
                key: ValueKey('place-name-$index'),
                onTap: onTap == null ? null : () => onTap!(index),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: PasSpacing.standard,
                  ),
                  child: Semantics(
                    label: note == null ? full : '$full, $note',
                    excludeSemantics: true,
                    child: Row(
                      children: [
                        // The location's type, or a pin while none is
                        // chosen.
                        if (tree[stock.locationId] case final location?)
                          LocationTypeTile(tree.typeOf(location), size: 34)
                        else
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: context.aurum.places.withValues(
                                alpha: 0.14,
                              ),
                            ),
                            child: Icon(
                              Icons.place_outlined,
                              size: 18,
                              color: context.aurum.places,
                            ),
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                main,
                                style: PasTypography.bodyLarge.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: onTap == null
                                      ? colors.evidenceText
                                      : colors.primaryAction,
                                ),
                              ),
                              if (within != null)
                                Text(
                                  within,
                                  key: ValueKey('place-within-$index'),
                                  style: PasTypography.bodySmall.copyWith(
                                    color: colors.conclusionText,
                                  ),
                                ),
                              if (note != null)
                                Text(
                                  note,
                                  style: PasTypography.caption.copyWith(
                                    color: colors.conclusionText,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          QuantityStepper(
            id: '-$index',
            value: stock.count,
            min: min,
            label: placeLabel(tree, stock),
            onChanged: (count) => onCount(index, count),
          ),
          const SizedBox(width: PasSpacing.compact),
        ],
      ),
    );
  }
}
