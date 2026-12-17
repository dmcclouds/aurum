import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../domain/location.dart';
import '../common/widgets.dart';

/// The icon of each type of location.
IconData locationTypeIcon(LocationType type) => switch (type) {
  LocationType.place => Icons.home_outlined,
  LocationType.container => Icons.inventory_2_outlined,
  LocationType.slotCase => Icons.grid_view_rounded,
};

/// The word for each type, as the editor offers it.
String locationTypeLabel(LocationType type) => switch (type) {
  LocationType.place => 'Place',
  LocationType.container => 'Container',
  LocationType.slotCase => 'Case',
};

/// A location's type at a glance: its icon in its colour, on a rounded
/// square of that colour's tint. Teal for a place, amber for a container,
/// indigo for a case.
class LocationTypeTile extends StatelessWidget {
  const LocationTypeTile(
    this.type, {
    this.size = 32,
    this.solid = false,
    super.key,
  });

  final LocationType type;
  final double size;

  /// Filled with the colour, the icon in white or charcoal: for a page's
  /// header, where the tint is the band behind it.
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final aurum = context.aurum;
    final (ink, tint) = switch (type) {
      LocationType.place => (aurum.places, aurum.placesTint),
      LocationType.container => (aurum.container, aurum.containerTint),
      LocationType.slotCase => (aurum.slotCase, aurum.slotCaseTint),
    };
    return Container(
      key: ValueKey('location-type-${type.name}'),
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: solid ? ink : tint,
        borderRadius: BorderRadius.circular(size * (solid ? .25 : .28)),
      ),
      child: Icon(
        locationTypeIcon(type),
        size: size * (solid ? .5 : .6),
        color: solid ? labelOn(ink) : ink,
      ),
    );
  }
}
