import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/location.dart';
import 'location_editor.dart';

/// The user's answer from the picker: a place, or deliberately none.
class LocationChoice {
  const LocationChoice(this.locationId);
  final String? locationId;
}

/// Lets the user choose where something is kept. Returns null if
/// dismissed, so "no place" and "cancelled" are never confused.
Future<LocationChoice?> pickLocation(
  BuildContext context, {
  String? current,
  String title = 'Where is it kept?',
  bool allowNone = true,
  Set<String> exclude = const {},
}) => showPasModalSheet<LocationChoice>(
  context: context,
  isScrollControlled: true,
  builder: (context) => _LocationPicker(
    current: current,
    title: title,
    allowNone: allowNone,
    exclude: exclude,
  ),
);

class _LocationPicker extends ConsumerWidget {
  const _LocationPicker({
    required this.current,
    required this.title,
    required this.allowNone,
    required this.exclude,
  });

  final String? current;
  final String title;
  final bool allowNone;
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
                if (allowNone)
                  _row(
                    context,
                    label: 'No place',
                    icon: Icons.remove_circle_outline,
                    depth: 0,
                    selected: current == null,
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
                if (rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(PasSpacing.page),
                    child: Text(
                      'No places yet. Add one, such as a cabinet or a case.',
                      style: PasTypography.bodyStandard.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(PasSpacing.comfortable),
            child: PasOutlinedButton.icon(
              onPressed: () async {
                final created = await showLocationEditor(context);
                if (created != null && context.mounted) {
                  Navigator.pop(context, LocationChoice(created.id));
                }
              },
              icon: Icons.add,
              label: 'New place',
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
