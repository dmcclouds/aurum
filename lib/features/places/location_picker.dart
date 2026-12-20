import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/location.dart';
import '../common/widgets.dart';

/// The user's answer from the picker: a place, deliberately none, or
/// (where offered) any.
class LocationChoice {
  const LocationChoice(this.locationId, {this.any = false});
  final String? locationId;

  /// Anywhere: offered only when filtering.
  final bool any;
}

/// Lets the user choose where something is kept. Returns null if
/// dismissed, so "no place" and "cancelled" are never confused. It only
/// chooses: locations are created on the Locations tab. [exclude] leaves
/// out those locations and everything inside them; [noneLabel] names the
/// choice of none ("Top level" when moving a location). [anyLabel] adds
/// a first choice of any location, checked when [current] is null and
/// [noneChosen] is false.
Future<LocationChoice?> pickLocation(
  BuildContext context, {
  String? current,
  String? anyLabel,
  bool noneChosen = true,
  String title = 'Location',
  bool allowNone = true,
  String noneLabel = 'No location',
  Set<String> exclude = const {},
}) => showSheet<LocationChoice>(
  context: context,
  isScrollControlled: true,
  builder: (context) => _LocationPicker(
    current: current,
    anyLabel: anyLabel,
    noneChosen: noneChosen,
    title: title,
    allowNone: allowNone,
    noneLabel: noneLabel,
    exclude: exclude,
  ),
);

class _LocationPicker extends ConsumerWidget {
  const _LocationPicker({
    required this.current,
    required this.anyLabel,
    required this.noneChosen,
    required this.title,
    required this.allowNone,
    required this.noneLabel,
    required this.exclude,
  });

  final String? current;
  final String? anyLabel;
  final bool noneChosen;
  final String title;
  final bool allowNone;
  final String noneLabel;
  final Set<String> exclude;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tree = ref.watch(locationTreeProvider);
    final colors = context.pasColors;
    final rows = <(Location, int)>[];
    void walk(Location location, int depth) {
      if (exclude.contains(location.id)) return;
      rows.add((location, depth));
      for (final child in tree.childrenOf(location.id)) {
        walk(child, depth + 1);
      }
    }

    for (final root in tree.roots) {
      walk(root, 0);
    }

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PasSheetHeader(
            title: title,
            leadingLabel: 'Cancel',
            onLeading: () => Navigator.pop(context),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                if (anyLabel case final any?)
                  _row(
                    context,
                    label: any,
                    icon: Icons.all_inclusive,
                    depth: 0,
                    selected: current == null && !noneChosen,
                    onTap: () => Navigator.pop(
                      context,
                      const LocationChoice(null, any: true),
                    ),
                  ),
                if (allowNone)
                  _row(
                    context,
                    label: noneLabel,
                    icon: Icons.remove_circle_outline,
                    depth: 0,
                    selected: current == null && noneChosen,
                    onTap: () =>
                        Navigator.pop(context, const LocationChoice(null)),
                  ),
                for (final (location, depth) in rows)
                  _row(
                    context,
                    label: location.isCase
                        ? '${location.name}  ·  ${location.slotCount} slots'
                        : location.name,
                    icon: location.isCase
                        ? Icons.grid_view_rounded
                        : Icons.place_outlined,
                    depth: depth,
                    selected: current == location.id,
                    onTap: () =>
                        Navigator.pop(context, LocationChoice(location.id)),
                  ),
              ],
            ),
          ),
          Padding(
            key: const ValueKey('picker-note'),
            padding: const EdgeInsets.all(PasSpacing.page),
            child: Text(
              tree.roots.isEmpty
                  ? 'No locations yet. Add them on the Locations tab.'
                  : 'Locations are set up on the Locations tab.',
              style: PasTypography.bodySmall.copyWith(
                color: colors.conclusionText,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context, {
    required String label,
    required IconData icon,
    required int depth,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final colors = context.pasColors;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          PasSpacing.page + depth * 20.0,
          PasSpacing.standard,
          PasSpacing.page,
          PasSpacing.standard,
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: colors.conclusionText),
            const SizedBox(width: PasSpacing.standard),
            Expanded(
              child: Text(
                label,
                style: PasTypography.bodyLarge.copyWith(
                  color: colors.evidenceText,
                ),
              ),
            ),
            if (selected) Icon(Icons.check, color: colors.primaryAction),
          ],
        ),
      ),
    );
  }
}

/// Why a move into a case does not fit: one bottle to a slot.
String notEnoughRoom({
  required String what,
  required String into,
  required int needed,
  required int free,
  bool plural = false,
}) =>
    '$what ${plural ? 'need' : 'needs'} '
    '${needed == 1 ? '1 slot' : '$needed slots'}. '
    '$into has ${free == 0 ? 'none' : '$free'} free. Nothing was moved.';

/// Says a move cannot be made: nothing moved. True for Choose another.
Future<bool> showCannotMove(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final again = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog.adaptive(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          key: const ValueKey('choose-another'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Choose another'),
        ),
        TextButton(
          key: const ValueKey('cannot-move-ok'),
          onPressed: () => Navigator.pop(context, false),
          child: const Text('OK'),
        ),
      ],
    ),
  );
  return again ?? false;
}
