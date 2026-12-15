import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/location.dart';
import '../../domain/product.dart';
import '../common/widgets.dart';
import 'case_grid.dart';
import 'location_picker.dart';

/// Where one place is, in words: "Kitchen", "Travel kit › Slot 3", or "No
/// location".
String placeLabel(LocationTree locations, Stock stock) {
  final label = locations.label(stock.locationId, slot: stock.slot);
  return label.isEmpty ? 'No location' : label;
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

/// A product's places as rows, each with − and + for its count.
class PlaceRows extends ConsumerWidget {
  const PlaceRows({
    required this.places,
    required this.onCount,
    this.onTap,
    this.tapHint,
    this.min = 0,
    this.hint,
    this.placeholder,
    super.key,
  });

  final List<Stock> places;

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
    final colors = context.pasColors;
    return CardList(
      children: [
        for (final (index, stock) in places.indexed)
          Padding(
            key: ValueKey('place-$index'),
            padding: const EdgeInsets.only(left: PasSpacing.page),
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
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              placeholder?.call(index) ??
                                  placeLabel(tree, stock),
                              style: PasTypography.bodyLarge.copyWith(
                                color: onTap == null
                                    ? colors.evidenceText
                                    : colors.primaryAction,
                              ),
                            ),
                            if (hint?.call(index) case final text?)
                              Text(
                                text,
                                style: PasTypography.caption.copyWith(
                                  color: colors.conclusionText,
                                ),
                              ),
                          ],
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
          ),
      ],
    );
  }
}
