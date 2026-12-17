import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/location.dart';
import '../../domain/product.dart';
import '../common/widgets.dart';
import 'location_icon.dart';

/// Creates a location inside [parentId] (at the top level when null), or
/// edits [existing]: its name and type (a place, a container, or a case
/// with slots). Where a
/// location sits is changed with Move to…, not here. Returns the saved
/// location.
Future<Location?> showLocationEditor(
  BuildContext context, {
  Location? existing,
  String? parentId,
}) => showPasModalSheet<Location>(
  context: context,
  isScrollControlled: true,
  builder: (context) => _LocationEditor(existing: existing, parentId: parentId),
);

class _LocationEditor extends ConsumerStatefulWidget {
  const _LocationEditor({this.existing, this.parentId});

  final Location? existing;
  final String? parentId;

  @override
  ConsumerState<_LocationEditor> createState() => _LocationEditorState();
}

class _LocationEditorState extends ConsumerState<_LocationEditor> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _slots = TextEditingController(
    text: widget.existing?.slotCount?.toString() ?? '',
  );
  late final String? _parentId = widget.existing?.parentId ?? widget.parentId;

  /// As shown: what it is, or for a new one the default where it goes.
  late LocationType _type = () {
    final tree = ref.read(locationTreeProvider);
    if (widget.existing case final existing?) return tree.typeOf(existing);
    return tree[_parentId] == null
        ? LocationType.place
        : LocationType.container;
  }();
  bool get _isCase => _type == LocationType.slotCase;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _slots.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final slots = int.tryParse(_slots.text.trim());
    if (name.isEmpty) {
      setState(() => _error = 'Enter a name.');
      return;
    }
    if (_isCase && (slots == null || slots < 1 || slots > maxCaseSlots)) {
      setState(() => _error = 'Slots: 1 to $maxCaseSlots.');
      return;
    }
    final service = ref.read(inventoryServiceProvider);
    final existing = widget.existing;
    // A case holds slots, not locations.
    if (_isCase &&
        existing != null &&
        ref.read(locationTreeProvider).childrenOf(existing.id).isNotEmpty) {
      setState(
        () => _error =
            'It holds other locations, and a case cannot. Move them first.',
      );
      return;
    }
    Location saved;
    if (existing == null) {
      saved = await service.createLocation(
        name: name,
        parentId: _parentId,
        slotCount: _isCase ? slots : null,
        type: _isCase ? null : _type,
      );
    } else {
      if (!_isCase || (slots ?? 0) < (existing.slotCount ?? 0)) {
        final products = ref.read(productsProvider).value ?? const [];
        final stranded = products.where(
          (p) => p.places.any(
            (s) =>
                s.locationId == existing.id &&
                s.slot != null &&
                (!_isCase || s.slot! > slots!),
          ),
        );
        if (stranded.isNotEmpty) {
          setState(
            () => _error =
                '${stranded.length} products are in slots'
                '${_isCase ? ' above $slots' : ''}. Move them first.',
          );
          return;
        }
      }
      saved = existing.copyWith(
        name: name,
        slotCount: () => _isCase ? slots : null,
        type: () => _isCase ? null : _type,
      );
      await service.updateLocation(saved);
      // A place that becomes a case: what is in it takes the free slots.
      if (saved.isCase && !existing.isCase) await service.slotLoose(saved);
    }
    if (mounted) Navigator.pop(context, saved);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final tree = ref.watch(locationTreeProvider);
    final parentLabel = _parentId == null ? null : tree.label(_parentId);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PasSheetHeader(
              title: widget.existing == null ? 'New location' : 'Edit location',
              leadingLabel: 'Cancel',
              onLeading: () => Navigator.pop(context),
              trailingLabel: 'Save',
              onTrailing: _save,
            ),
            Padding(
              padding: const EdgeInsets.all(PasSpacing.page),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (parentLabel != null && parentLabel.isNotEmpty) ...[
                    Text.rich(
                      key: const ValueKey('place-inside'),
                      TextSpan(
                        text: 'Inside ',
                        children: [
                          TextSpan(
                            text: parentLabel,
                            style: TextStyle(
                              color: colors.evidenceText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      style: PasTypography.bodySmall.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                    const SizedBox(height: PasSpacing.comfortable),
                  ],
                  PasTextField(
                    key: const ValueKey('place-name'),
                    controller: _name,
                    label: 'Name',
                    hintText: 'e.g. Office, Case B, Top shelf',
                    autofocus: widget.existing == null,
                    textCapitalization: TextCapitalization.sentences,
                  ),
                  const SizedBox(height: PasSpacing.comfortable),
                  Text(
                    'Type',
                    style: PasTypography.bodySmall.copyWith(
                      color: colors.conclusionText,
                    ),
                  ),
                  const SizedBox(height: PasSpacing.compact),
                  CupertinoSlidingSegmentedControl<LocationType>(
                    key: const ValueKey('place-type'),
                    groupValue: _type,
                    children: {
                      for (final type in LocationType.values)
                        type: Padding(
                          key: ValueKey(
                            type == LocationType.slotCase
                                ? 'place-is-case'
                                : 'place-type-${type.name}',
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(locationTypeLabel(type)),
                        ),
                    },
                    onValueChanged: (type) {
                      if (type != null) setState(() => _type = type);
                    },
                  ),
                  const SizedBox(height: PasSpacing.standard),
                  Row(
                    children: [
                      LocationTypeTile(_type, size: 28),
                      const SizedBox(width: PasSpacing.standard),
                      Expanded(
                        child: Text(
                          switch (_type) {
                            LocationType.place => 'A room or a building.',
                            LocationType.container =>
                              'A cabinet, shelf, bag or box.',
                            LocationType.slotCase =>
                              'Numbered slots, one bottle each.',
                          },
                          key: const ValueKey('place-type-hint'),
                          style: PasTypography.bodySmall.copyWith(
                            color: colors.conclusionText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_isCase) ...[
                    const SizedBox(height: PasSpacing.comfortable),
                    PasTextField(
                      key: const ValueKey('place-slots'),
                      controller: _slots,
                      label: 'How many slots',
                      hintText: 'e.g. 50',
                      keyboardType: TextInputType.number,
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: PasSpacing.compact),
                    Text(
                      _error!,
                      style: PasTypography.bodySmall.copyWith(
                        color: colors.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _DeleteChoice { everything, placeOnly }

/// Confirms and deletes a place. If anything is in it, the user chooses
/// between deleting it all and keeping the contents, which move up one
/// level. Returns whether it was deleted, so the caller acts on what
/// happened rather than on a re-read that may not have caught up yet.
Future<bool> deleteLocationWithConfirm(
  BuildContext context,
  WidgetRef ref,
  Location location,
) async {
  final tree = ref.read(locationTreeProvider);
  final service = ref.read(inventoryServiceProvider);
  final inside = tree.subtreeIds(location.id);
  final products = (ref.read(productsProvider).value ?? const <Product>[])
      .where((p) => p.locationIds.any(inside.contains))
      .length;
  final places = inside.length - 1;

  if (products == 0 && places == 0) {
    final ok = await confirm(
      context,
      title: 'Delete ${location.name}?',
      action: 'Delete',
      destructive: true,
    );
    if (!ok) return false;
    await service.deleteLocation(location);
    return true;
  }

  final holds = [
    if (products > 0) products == 1 ? '1 product' : '$products products',
    if (places > 0) places == 1 ? '1 location' : '$places locations',
  ].join(' and ');
  final colors = context.pasColors;
  final choice = await showDialog<_DeleteChoice>(
    context: context,
    builder: (context) => AlertDialog.adaptive(
      title: Text('Delete ${location.name}?'),
      content: Text('It holds $holds.'),
      actions: [
        TextButton(
          key: const ValueKey('delete-everything'),
          onPressed: () => Navigator.pop(context, _DeleteChoice.everything),
          style: TextButton.styleFrom(
            foregroundColor: colors.destructiveAction,
          ),
          child: const Text('Delete all'),
        ),
        TextButton(
          key: const ValueKey('delete-place-only'),
          onPressed: () => Navigator.pop(context, _DeleteChoice.placeOnly),
          child: Text(places == 0 ? 'Keep products' : 'Keep contents'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    ),
  );
  switch (choice) {
    case null:
      return false;
    case _DeleteChoice.everything:
      await service.deleteLocationWithContents(location);
    case _DeleteChoice.placeOnly:
      await service.deleteLocation(location);
  }
  return true;
}
