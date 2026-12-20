import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/location.dart';
import '../../domain/product.dart';
import '../common/widgets.dart';
import '../places/fill_slot.dart';
import '../places/place_rows.dart';

/// Says what just happened, optionally with Undo and one more action. By
/// default a message at the bottom of the screen; a sheet passes its own,
/// because messages are drawn behind it.
typedef Tell =
    void Function(
      String text, {
      VoidCallback? onUndo,
      String? actionLabel,
      VoidCallback? onAction,
    });

Tell _tellFor(BuildContext context, Tell? tell) =>
    tell ??
    (text, {onUndo, actionLabel, onAction}) {
      if (context.mounted) {
        showMessage(
          context,
          text,
          onUndo: onUndo,
          actionLabel: actionLabel,
          onAction: onAction,
        );
      }
    };

/// Where [at] is, for a message: "slot 3", or "Kitchen".
String _whereFor(LocationTree tree, Stock at) =>
    at.slot != null ? 'slot ${at.slot}' : placeLabel(tree, at);

/// One fewer at [at]: − on a place, or Remove on a slot. When that was the
/// last one, says so, with Undo and Reorder (offered, never automatic).
/// [always] says what happened even when some are left (Remove).
Future<void> removeOneAndTell(
  BuildContext context,
  WidgetRef ref,
  Product product,
  Stock at, {
  Tell? tell,
  bool always = false,
}) async {
  final say = _tellFor(context, tell);
  final tree = ref.read(locationTreeProvider);
  final service = ref.read(inventoryServiceProvider);
  final after = await service.removeOne(product, at);
  void undo() => service.updateProduct(product);
  if (after.isOut) {
    unawaited(HapticFeedback.mediumImpact());
    final onList = product.reorder == ReorderState.needed;
    say(
      // Its place stays, marked Out, for the next bottle.
      after.keptPlace == null
          ? '${product.title}: out · Removed from ${_whereFor(tree, at)}'
          : '${product.title}: out · Kept in ${_whereFor(tree, at)}',
      onUndo: undo,
      actionLabel: onList ? null : 'To Buy',
      onAction: onList
          ? null
          : () => service.setReorder([after], ReorderState.needed),
    );
  } else if (always) {
    say('Removed from ${_whereFor(tree, at)}', onUndo: undo);
  }
}

/// One back in the place kept for an out product: + on its Out place.
Future<void> putOneBackAndTell(
  BuildContext context,
  WidgetRef ref,
  Product product, {
  Tell? tell,
}) async {
  final kept = product.keptPlace;
  if (kept == null) return;
  final say = _tellFor(context, tell);
  final tree = ref.read(locationTreeProvider);
  final service = ref.read(inventoryServiceProvider);
  await service.addOne(product, kept.withCount(1));
  say(
    'Back in ${_whereFor(tree, kept)}',
    onUndo: () => service.updateProduct(product),
  );
}

/// Lets go of the place kept for an out product, for one not being
/// replaced: it is no longer shown there, and a slot is free.
Future<void> releaseKeptPlaceAndTell(
  BuildContext context,
  WidgetRef ref,
  Product product, {
  Tell? tell,
}) async {
  final kept = product.keptPlace;
  if (kept == null) return;
  final say = _tellFor(context, tell);
  final tree = ref.read(locationTreeProvider);
  final service = ref.read(inventoryServiceProvider);
  await service.removeFromKeptPlace(product);
  say(
    'Removed from ${_whereFor(tree, kept)}',
    onUndo: () => service.updateProduct(product),
  );
}

/// Moves what is at [from] to a place the user picks. With more than one
/// there, asks how many first.
Future<void> moveAndTell(
  BuildContext context,
  WidgetRef ref,
  Product product,
  Stock from, {
  Tell? tell,
}) async {
  final say = _tellFor(context, tell);
  var count = from.count;
  if (count > 1) {
    final chosen = await askHowMany(context, max: count);
    if (chosen == null || !context.mounted) return;
    count = chosen;
  }
  final to = await pickPlace(
    context,
    ref,
    current: from.locationId,
    title: 'Move to',
  );
  if (to == null || !context.mounted || to.sameSpot(from)) return;
  final service = ref.read(inventoryServiceProvider);
  await service.move(
    product,
    from: from,
    count: count,
    toLocationId: to.locationId,
    toSlot: to.slot,
  );
  say(
    'Moved to ${placeLabel(ref.read(locationTreeProvider), to)}',
    onUndo: () => service.updateProduct(product),
  );
}

/// How many, from 1 to [max]; all of them to start with.
Future<int?> askHowMany(BuildContext context, {required int max}) {
  var count = max;
  return showDialog<int>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog.adaptive(
        title: const Text('How many?'),
        content: Material(
          type: MaterialType.transparency,
          child: Center(
            heightFactor: 1,
            child: QuantityStepper(
              id: '-how-many',
              value: count,
              onChanged: (value) => setState(() => count = value.clamp(1, max)),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const ValueKey('how-many-ok'),
            onPressed: () => Navigator.pop(context, count),
            child: const Text('Next'),
          ),
        ],
      ),
    ),
  );
}

/// Puts [product] on the Reorder list, or takes it off, and says so.
Future<void> toggleReorder(
  BuildContext context,
  WidgetRef ref,
  Product product, {
  Tell? tell,
}) async {
  final say = _tellFor(context, tell);
  final service = ref.read(inventoryServiceProvider);
  final adding = product.reorder != ReorderState.needed;
  await service.setReorder([
    product,
  ], adding ? ReorderState.needed : ReorderState.none);
  say(
    adding ? 'Added to To Buy' : 'Off To Buy',
    onUndo: () => service.updateProduct(product),
  );
}

/// − and + on [product]'s place at [index]: + adds one there, − removes one
/// (see [removeOneAndTell]).
void changeCount(
  BuildContext context,
  WidgetRef ref,
  Product product,
  int index,
  int count, {
  Tell? tell,
}) {
  final at = product.places[index];
  if (count > at.count) {
    ref.read(inventoryServiceProvider).addOne(product, at);
  } else if (count < at.count) {
    removeOneAndTell(context, ref, product, at, tell: tell);
  }
}

/// What a product is and where, with − and + beside each place (tap one to
/// move it),
/// and the To Buy list: the Find sheet and a row's press-and-hold menu.
class ProductPanel extends ConsumerWidget {
  const ProductPanel({required this.product, required this.tell, super.key});

  final Product product;
  final Tell tell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final viewOnly = ref.watch(viewOnlyProvider);
    final onList = product.reorder == ReorderState.needed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            PasSpacing.page,
            PasSpacing.compact,
            PasSpacing.page,
            PasSpacing.compact,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                product.title,
                style: PasTypography.title.copyWith(color: colors.evidenceText),
              ),
              if (product.detailLine.isNotEmpty)
                Text(
                  product.detailLine,
                  style: PasTypography.bodyStandard.copyWith(
                    color: colors.conclusionText,
                  ),
                ),
              if (product.isOut)
                Text(
                  'Out',
                  style: PasTypography.bodyStandard.copyWith(
                    color: context.aurum.empty,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ),
        if (product.keptPlace != null)
          KeptPlaceRows(product: product, tell: tell),
        if (product.places.isNotEmpty)
          // PlaceRows' card has the page margin already.
          viewOnly
              ? Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: PasSpacing.page,
                  ),
                  child: PlacesText(product: product),
                )
              : PlaceRows(
                  key: ValueKey('places-${product.id}'),
                  places: product.places,
                  onCount: (index, count) => changeCount(
                    context,
                    ref,
                    product,
                    index,
                    count,
                    tell: tell,
                  ),
                  onTap: (index) => moveAndTell(
                    context,
                    ref,
                    product,
                    product.places[index],
                    tell: tell,
                  ),
                  tapHint: 'Move',
                ),
        if (!viewOnly)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: ValueKey('list-${product.id}'),
                onPressed: () =>
                    toggleReorder(context, ref, product, tell: tell),
                icon: Icon(
                  onList
                      ? Icons.remove_shopping_cart_outlined
                      : Icons.shopping_basket_outlined,
                ),
                label: Text(onList ? 'Take off To Buy' : 'Add to To Buy'),
              ),
            ),
          ),
      ],
    );
  }
}

/// An out product's kept place ([Product.keptPlace]): its row at 0, with
/// + to restock it there, and Remove from there for one not being replaced.
/// View only, a line saying where.
class KeptPlaceRows extends ConsumerWidget {
  const KeptPlaceRows({required this.product, this.tell, super.key});

  final Product product;
  final Tell? tell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tree = ref.watch(locationTreeProvider);
    final kept = product.keptPlace;
    if (kept == null || tree[kept.locationId] == null) {
      return const SizedBox.shrink();
    }
    final where = placeLabel(tree, kept);
    if (ref.watch(viewOnlyProvider)) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
        child: Text(
          'Kept in $where',
          style: PasTypography.bodyStandard.copyWith(
            color: context.pasColors.evidenceText,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PlaceRows(
          key: ValueKey('kept-${product.id}'),
          places: [kept.withCount(0)],
          hint: (_) => 'Out · kept for the next one',
          onCount: (_, count) {
            if (count > 0) {
              putOneBackAndTell(context, ref, product, tell: tell);
            }
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: ValueKey('kept-remove-${product.id}'),
              onPressed: () =>
                  releaseKeptPlaceAndTell(context, ref, product, tell: tell),
              icon: const Icon(Icons.remove_circle_outline),
              label: Text('Remove from $where'),
            ),
          ),
        ),
      ],
    );
  }
}

/// A product's places as plain lines, for view only.
class PlacesText extends ConsumerWidget {
  const PlacesText({required this.product, super.key});

  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tree = ref.watch(locationTreeProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final stock in product.places)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              '${placeLabel(tree, stock)} · ${stock.count}',
              style: PasTypography.bodyStandard.copyWith(
                color: context.pasColors.evidenceText,
              ),
            ),
          ),
      ],
    );
  }
}

/// What the last action in a sheet did, with Undo and one more action.
class SheetNoteData {
  const SheetNoteData(
    this.text, {
    this.onUndo,
    this.actionLabel,
    this.onAction,
  });

  final String text;
  final VoidCallback? onUndo;
  final String? actionLabel;
  final VoidCallback? onAction;
}

/// The note at the foot of a sheet: a message at the bottom of the screen
/// would be drawn behind it.
class SheetNote extends StatelessWidget {
  const SheetNote({required this.note, required this.onDone, super.key});

  final SheetNoteData note;

  /// After Undo or the action: the note changes or goes.
  final ValueChanged<SheetNoteData?> onDone;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
      child: Row(
        children: [
          Icon(Icons.check, size: 18, color: colors.success),
          const SizedBox(width: PasSpacing.compact),
          Expanded(
            child: Text(
              note.text,
              key: const ValueKey('sheet-note'),
              style: PasTypography.bodyStandard.copyWith(
                color: colors.evidenceText,
              ),
            ),
          ),
          if (note.onAction != null)
            TextButton(
              key: ValueKey('sheet-${note.actionLabel}'),
              onPressed: () {
                note.onAction!();
                onDone(null);
              },
              child: Text(note.actionLabel!),
            ),
          if (note.onUndo != null)
            TextButton(
              key: const ValueKey('sheet-undo'),
              onPressed: () {
                note.onUndo!();
                onDone(const SheetNoteData('Undone'));
              },
              child: const Text('Undo'),
            ),
        ],
      ),
    );
  }
}

/// A state that shows a [SheetNote]: the Find sheet and the product menu.
mixin SheetNotes<T extends StatefulWidget> on State<T> {
  SheetNoteData? note;

  void tell(
    String text, {
    VoidCallback? onUndo,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    if (!mounted) return;
    setState(
      () => note = SheetNoteData(
        text,
        onUndo: onUndo,
        actionLabel: actionLabel,
        onAction: onAction,
      ),
    );
  }

  Widget? get noteView => note == null
      ? null
      : SheetNote(note: note!, onDone: (next) => setState(() => note = next));
}

/// A row's press and hold: the product's places with − and +, Move…, the
/// Reorder list and Open product. No Delete: that is on the product page.
Future<void> showProductMenu(
  BuildContext context,
  WidgetRef ref,
  Product product, {
  VoidCallback? onOpen,
}) async {
  void open() {
    if (onOpen != null) {
      onOpen();
    } else {
      unawaited(context.push('/product/${product.id}'));
    }
  }

  // View only: nothing in the menu changes anything, so press and hold
  // simply opens the product.
  if (ref.read(viewOnlyProvider)) {
    open();
    return;
  }
  unawaited(HapticFeedback.mediumImpact());
  final opening = await showSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _ProductSheet(productId: product.id),
  );
  if (opening == true && context.mounted) open();
}

class _ProductSheet extends ConsumerStatefulWidget {
  const _ProductSheet({required this.productId});

  final String productId;

  @override
  ConsumerState<_ProductSheet> createState() => _ProductSheetState();
}

class _ProductSheetState extends ConsumerState<_ProductSheet> with SheetNotes {
  @override
  Widget build(BuildContext context) {
    final product = (ref.watch(productsProvider).value ?? const <Product>[])
        .where((p) => p.id == widget.productId)
        .firstOrNull;
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PasSheetHeader(
              title: '',
              trailingLabel: 'Done',
              onTrailing: () => Navigator.pop(context),
            ),
            if (product != null) ProductPanel(product: product, tell: tell),
            ?noteView,
            Padding(
              padding: const EdgeInsets.all(PasSpacing.page),
              child: MainButton(
                key: const ValueKey('menu-open'),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Open product'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _SlotAction { remove, move, putBack, release, add, list, open }

/// A filled slot's press and hold: Remove (frees the slot), Move…, Add to
/// slot (another product shares it), Add to To Buy, Open product. A slot kept for an out product offers Put
/// one back and Remove from slot (it is not coming back) instead.
Future<void> showSlotMenu(
  BuildContext context,
  WidgetRef ref,
  Product product,
  Stock at,
) async {
  if (ref.read(viewOnlyProvider)) {
    unawaited(context.push('/product/${product.id}'));
    return;
  }
  unawaited(HapticFeedback.mediumImpact());
  final onList = product.reorder == ReorderState.needed;
  final kept = product.keptPlace != null;
  final action = await showSheet<_SlotAction>(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      final colors = context.pasColors;
      void pick(_SlotAction action) => Navigator.pop(context, action);
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PasSheetHeader(
              title: '${product.title} · Slot ${at.slot}',
              trailingLabel: 'Done',
              onTrailing: () => Navigator.pop(context),
            ),
            if (kept) ...[
              ListTile(
                key: const ValueKey('slot-put-back'),
                leading: const Icon(Icons.add_circle_outline),
                title: const Text('Restock'),
                trailing: Text(
                  'Out now',
                  style: PasTypography.bodySmall.copyWith(
                    color: context.aurum.empty,
                  ),
                ),
                onTap: () => pick(_SlotAction.putBack),
              ),
              ListTile(
                key: const ValueKey('slot-release'),
                leading: const Icon(Icons.remove_circle_outline),
                title: const Text('Remove from slot'),
                trailing: Text(
                  'frees slot',
                  style: PasTypography.bodySmall.copyWith(
                    color: colors.conclusionText,
                  ),
                ),
                onTap: () => pick(_SlotAction.release),
              ),
            ] else ...[
              ListTile(
                key: const ValueKey('slot-remove'),
                leading: const Icon(Icons.remove_circle_outline),
                title: const Text('Remove'),
                trailing: Text(
                  // The last one: the slot stays kept for the next, as Out.
                  at.count > 1 ? '${at.count - 1} left' : 'none left',
                  style: PasTypography.bodySmall.copyWith(
                    color: colors.conclusionText,
                  ),
                ),
                onTap: () => pick(_SlotAction.remove),
              ),
              ListTile(
                key: const ValueKey('slot-move'),
                leading: const Icon(Icons.drive_file_move_outline),
                title: const Text('Move…'),
                onTap: () => pick(_SlotAction.move),
              ),
            ],
            // Slots can be shared: another product in this one.
            ListTile(
              key: const ValueKey('slot-add'),
              leading: const Icon(Icons.add),
              title: const Text('Add to slot'),
              onTap: () => pick(_SlotAction.add),
            ),
            ListTile(
              key: const ValueKey('slot-list'),
              leading: Icon(
                onList
                    ? Icons.remove_shopping_cart_outlined
                    : Icons.shopping_basket_outlined,
              ),
              title: Text(onList ? 'Take off To Buy' : 'Add to To Buy'),
              onTap: () => pick(_SlotAction.list),
            ),
            ListTile(
              key: const ValueKey('slot-open'),
              leading: const Icon(Icons.open_in_new),
              title: const Text('Open product'),
              onTap: () => pick(_SlotAction.open),
            ),
          ],
        ),
      );
    },
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case _SlotAction.remove:
      await removeOneAndTell(context, ref, product, at, always: true);
    case _SlotAction.move:
      await moveAndTell(context, ref, product, at);
    case _SlotAction.putBack:
      await putOneBackAndTell(context, ref, product);
    case _SlotAction.release:
      await releaseKeptPlaceAndTell(context, ref, product);
    case _SlotAction.add:
      final location = ref.read(locationTreeProvider)[at.locationId];
      if (location != null) await fillSlot(context, ref, location, at.slot);
    case _SlotAction.list:
      await toggleReorder(context, ref, product);
    case _SlotAction.open:
      await context.push('/product/${product.id}');
  }
}
