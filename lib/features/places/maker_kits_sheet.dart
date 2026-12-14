import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/maker_kits.dart';
import '../common/widgets.dart';
import '../paywall/paywall.dart';

/// Lets the user choose a maker's kit, grouped by maker. Returns null if
/// dismissed.
Future<MakerKit?> pickMakerKit(
  BuildContext context, {
  String title = "Add a maker's kit",
}) => showPasModalSheet<MakerKit>(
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
/// filled with its remedies, then opens it.
Future<void> addMakerKit(BuildContext context, WidgetRef ref) async {
  final kit = await pickMakerKit(context);
  if (kit == null || !context.mounted) return;
  final name = await askText(
    context,
    title: 'Name this case',
    initial: kit.title,
    action: 'Add',
  );
  if (name == null || !context.mounted) return;

  final service = ref.read(inventoryServiceProvider);
  final location = await service.createLocation(
    name: name,
    slotCount: kit.remedies.length,
  );
  if (!context.mounted) return;
  final added = await addWithPaywall(
    context,
    ({partial = false}) =>
        service.fillCaseFromTemplate(kit.template, location, partial: partial),
  );
  if (added == null || added.isEmpty) {
    // Declined: leave nothing behind, not even the empty case.
    await service.deleteLocation(location);
    return;
  }
  if (!context.mounted) return;
  showMessage(context, 'Added ${location.name} · ${added.length} remedies');
  await context.push('/places/${location.id}');
}
