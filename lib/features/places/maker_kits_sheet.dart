import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/location.dart';
import '../../domain/maker_kits.dart';
import '../common/widgets.dart';
import '../paywall/paywall.dart';
import 'location_picker.dart';

/// Lets the user choose a maker's kit, grouped by maker. Returns null if
/// dismissed.
Future<MakerKit?> pickMakerKit(
  BuildContext context, {
  String title = "Add a manufacturer's kit",
}) => showSheet<MakerKit>(
  context: context,
  isScrollControlled: true,
  builder: (context) {
    final colors = context.pasColors;
    final makers = <String>[
      for (final kit in makerKits)
        if (!makerKits
            .takeWhile((k) => k != kit)
            .any((k) => k.maker == kit.maker))
          kit.maker,
    ];
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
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
                padding: const EdgeInsets.symmetric(
                  horizontal: PasSpacing.page,
                ),
                children: [
                  for (final maker in makers) ...[
                    SectionLabel(maker),
                    PasListSection(
                      backgroundColor: context.pasColors.elevatedSurface,
                      children: [
                        for (final kit in makerKits.where(
                          (k) => k.maker == maker,
                        ))
                          PasListRow(
                            key: ValueKey('kit-${kit.id}'),
                            title: kit.name,
                            subtitle:
                                '${kit.remedies.length} remedies · ${kit.potencies}',
                            onTap: () => Navigator.pop(context, kit),
                          ),
                      ],
                    ),
                  ],
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: PasSpacing.comfortable,
                    ),
                    child: Text(
                      makerKitsSource,
                      style: PasTypography.caption.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  },
);

/// Adds a maker's kit in one step: a case with a slot for each bottle,
/// filled with its remedies, then opens it, unless [open] is false.
/// [parentId] presets where it is located: the location the user is
/// looking at. Returns the kit's case, or null when nothing was added.
Future<Location?> addMakerKit(
  BuildContext context,
  WidgetRef ref, {
  String? parentId,
  bool open = true,
}) async {
  final kit = await pickMakerKit(context);
  if (kit == null || !context.mounted) return null;
  final details = await showSheet<(String, String?)>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _KitDetails(name: kit.title, parentId: parentId),
  );
  if (details == null || !context.mounted) return null;
  final (name, locatedIn) = details;

  final service = ref.read(inventoryServiceProvider);
  final location = await service.createLocation(
    name: name,
    parentId: locatedIn,
    slotCount: kit.remedies.length,
  );
  if (!context.mounted) return null;
  final added = await addWithPaywall(
    context,
    ({partial = false}) => service.addKit(kit, location, partial: partial),
  );
  if (added == null || added.isEmpty) {
    // Declined: leave nothing behind, not even the empty case.
    await service.deleteLocation(location);
    return null;
  }
  if (!context.mounted) return location;
  showMessage(context, 'Added ${location.name} · ${added.length} remedies');
  if (open) unawaited(context.push('/places/${location.id}'));
  return location;
}

/// The kit's name and where it is located, in one step before it is added.
class _KitDetails extends ConsumerStatefulWidget {
  const _KitDetails({required this.name, required this.parentId});

  final String name;
  final String? parentId;

  @override
  ConsumerState<_KitDetails> createState() => _KitDetailsState();
}

class _KitDetailsState extends ConsumerState<_KitDetails> {
  late final _name = TextEditingController(text: widget.name);
  late String? _parentId = widget.parentId;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _add() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    Navigator.pop(context, (name, _parentId));
  }

  @override
  Widget build(BuildContext context) {
    final tree = ref.watch(locationTreeProvider);
    final parentId = _parentId;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PasSheetHeader(
              title: 'Add kit',
              leadingLabel: 'Cancel',
              onLeading: () => Navigator.pop(context),
              trailingLabel: 'Add',
              onTrailing: _add,
            ),
            Padding(
              padding: const EdgeInsets.all(PasSpacing.page),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PasTextField(
                    key: const ValueKey('kit-name'),
                    controller: _name,
                    label: 'Name',
                    textCapitalization: TextCapitalization.words,
                    onSubmitted: (_) => _add(),
                  ),
                  const SizedBox(height: PasSpacing.comfortable),
                  PasListSection(
                    backgroundColor: context.pasColors.elevatedSurface,
                    children: [
                      PasListRow(
                        key: const ValueKey('kit-located-in'),
                        title: 'Located in',
                        subtitle: parentId == null
                            ? 'Nowhere (top level)'
                            : tree.label(parentId),
                        onTap: () async {
                          final choice = await pickLocation(
                            context,
                            current: _parentId,
                            title: 'Located in',
                          );
                          if (choice != null) {
                            setState(() => _parentId = choice.locationId);
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
