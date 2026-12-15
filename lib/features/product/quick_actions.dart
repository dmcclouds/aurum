import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../application/inventory_service.dart';
import '../../domain/product.dart';
import '../common/widgets.dart';
import '../places/case_grid.dart';
import '../places/location_picker.dart';

/// Says what just happened, optionally with Undo. By default a message at
/// the bottom of the screen; a sheet passes its own, because messages are
/// drawn behind it.
typedef Tell = void Function(String text, {VoidCallback? onUndo});

Tell _tellFor(BuildContext context, Tell? tell) =>
    tell ??
    (text, {onUndo}) {
      if (context.mounted) showMessage(context, text, onUndo: onUndo);
    };

/// Sets [level] and says what happened when Empty opened a spare or put the
/// product on the list, with Undo. Used wherever a level is set on one
/// product.
Future<void> setLevelAndTell(
  BuildContext context,
  InventoryService service,
  Product product,
  StockLevel? level, {
  Tell? tell,
}) async {
  final say = _tellFor(context, tell);
  // With spares, Empty opens the next one (see withLevel).
  final opensNext = level == StockLevel.empty && product.quantity > 1;
  final addsToList =
      (level == StockLevel.empty || level == StockLevel.low) &&
      product.quantity <= 1 &&
      product.reorder == ReorderState.none;
  await service.setLevel(product, level);
  if (opensNext) {
    say(
      'Next one opened · ${product.quantity - 1} left',
      onUndo: () => service.updateProduct(product),
    );
  } else if (addsToList) {
    say(
      '${level == StockLevel.empty ? 'Empty' : 'Low'} · added to Reorder list',
      onUndo: () => service.updateProduct(product),
    );
  }
}

/// The few things done to a product in hand, one tap each: used one up,
/// running low, or put it on the Reorder list.
class QuickActions extends ConsumerWidget {
  const QuickActions({super.key, required this.product, this.tell});

  final Product product;
  final Tell? tell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(viewOnlyProvider)) return const SizedBox.shrink();
    final service = ref.read(inventoryServiceProvider);
    final onList = product.reorder != ReorderState.none;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PasSpacing.page,
        0,
        PasSpacing.page,
        PasSpacing.compact,
      ),
      child: Wrap(
        spacing: PasSpacing.compact,
        runSpacing: PasSpacing.compact,
        children: [
          _QuickButton(
            key: ValueKey('quick-empty-${product.id}'),
            icon: Icons.check_circle_outline,
            // With spares this finishes one and opens the next.
            label: product.quantity > 1 ? 'Used one' : 'Empty',
            onPressed: product.level == StockLevel.empty
                ? null
                : () => setLevelAndTell(
                    context,
                    service,
                    product,
                    StockLevel.empty,
                    tell: tell,
                  ),
          ),
          _QuickButton(
            key: ValueKey('quick-low-${product.id}'),
            icon: Icons.battery_2_bar,
            label: 'Low',
            onPressed: product.level == StockLevel.low
                ? null
                : () => setLevelAndTell(
                    context,
                    service,
                    product,
                    StockLevel.low,
                    tell: tell,
                  ),
          ),
          _QuickButton(
            key: ValueKey('quick-list-${product.id}'),
            icon: onList
                ? Icons.shopping_basket
                : Icons.shopping_basket_outlined,
            label: onList ? 'On Reorder list' : 'Add to Reorder list',
            onPressed: onList
                ? null
                : () async {
                    final say = _tellFor(context, tell);
                    await service.setReorder([product], ReorderState.needed);
                    say(
                      'Added to Reorder list',
                      onUndo: () => service.updateProduct(product),
                    );
                  },
          ),
        ],
      ),
    );
  }
}

class _QuickButton extends StatelessWidget {
  const _QuickButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: colors.primarySurface,
        shape: StadiumBorder(side: BorderSide(color: colors.divider)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPressed == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onPressed!();
                },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: enabled
                        ? colors.primaryAction
                        : colors.conclusionText,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: PasTypography.bodyStandard.copyWith(
                      color: enabled
                          ? colors.evidenceText
                          : colors.conclusionText,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The long-press menu for one product: every everyday change without
/// opening it. [onOpen] replaces the default of opening its page.
Future<void> showProductMenu(
  BuildContext context,
  WidgetRef ref,
  Product product, {
  VoidCallback? onOpen,
  Tell? tell,
}) async {
  // View only: nothing in the menu applies but Open, so press and hold
  // simply opens the product.
  if (ref.read(viewOnlyProvider)) {
    if (onOpen != null) {
      onOpen();
    } else {
      unawaited(context.push('/product/${product.id}'));
    }
    return;
  }
  final say = _tellFor(context, tell);
  unawaited(HapticFeedback.mediumImpact());
  final action = await showPasModalSheet<_MenuAction>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _ProductMenu(product: product),
  );
  if (action == null || !context.mounted) return;
  final service = ref.read(inventoryServiceProvider);
  switch (action) {
    case _SetLevel(:final level):
      await setLevelAndTell(context, service, product, level, tell: say);
    case _AddOne():
      await service.updateProduct(
        product.copyWith(quantity: product.quantity + 1),
      );
    case _RemoveOne():
      await service.updateProduct(
        product.copyWith(quantity: product.quantity - 1),
      );
    case _Move():
      final choice = await pickLocation(
        context,
        current: product.locationId,
        title: 'Move to',
      );
      if (choice == null || !context.mounted) return;
      final location = ref.read(locationTreeProvider)[choice.locationId];
      int? slot;
      if (location != null && location.isCase) {
        slot = await askSlot(context, ref, location.id);
      }
      if (!context.mounted) return;
      final resolved = await resolveSlot(
        context,
        ref,
        product.copyWith(locationId: () => choice.locationId, slot: () => slot),
      );
      if (resolved == null) return;
      final (moved, displaced) = resolved;
      await service.updateProduct(moved);
      if (displaced != null) {
        await service.updateProduct(displaced.copyWith(slot: () => null));
      }
      say(
        'Moved',
        onUndo: () async {
          await service.updateProduct(product);
          if (displaced != null) await service.updateProduct(displaced);
        },
      );
    case _SetList(:final state):
      await service.setReorder([product], state);
      say(
        state == ReorderState.none
            ? 'Off the Reorder list'
            : 'Added to Reorder list',
        onUndo: () => service.updateProduct(product),
      );
    case _Delete():
      // The menu is also on a case's slot, where Delete could read as
      // "empty this slot": say that it is the product that goes.
      final ok = await confirm(
        context,
        title: 'Delete ${product.title}?',
        message: 'Deletes the product itself, on all your devices.',
        action: 'Delete',
        destructive: true,
      );
      if (!ok || !context.mounted) return;
      await deleteWithUndo(context, ref, product, tell: say);
    case _Open():
      if (onOpen != null) {
        onOpen();
      } else {
        await context.push('/product/${product.id}');
      }
  }
}

sealed class _MenuAction {
  const _MenuAction();
}

class _SetLevel extends _MenuAction {
  const _SetLevel(this.level);
  final StockLevel? level;
}

class _AddOne extends _MenuAction {
  const _AddOne();
}

class _RemoveOne extends _MenuAction {
  const _RemoveOne();
}

class _Move extends _MenuAction {
  const _Move();
}

class _SetList extends _MenuAction {
  const _SetList(this.state);
  final ReorderState state;
}

class _Open extends _MenuAction {
  const _Open();
}

class _Delete extends _MenuAction {
  const _Delete();
}

class _ProductMenu extends StatelessWidget {
  const _ProductMenu({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    void pick(_MenuAction action) => Navigator.pop(context, action);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            PasSheetHeader(
              title: product.title,
              trailingLabel: 'Done',
              onTrailing: () => Navigator.pop(context),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                PasSpacing.page,
                0,
                PasSpacing.page,
                PasSpacing.comfortable,
              ),
              child: LevelPicker(
                value: product.level,
                onChanged: (level) => pick(_SetLevel(level)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Quantity',
                      style: PasTypography.bodyStandard.copyWith(
                        color: colors.evidenceText,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('menu-minus'),
                    tooltip: 'One fewer',
                    onPressed: product.quantity > 1
                        ? () => pick(const _RemoveOne())
                        : null,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text(
                    '${product.quantity}',
                    style: PasTypography.bodyStandard.copyWith(
                      color: colors.evidenceText,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('menu-plus'),
                    tooltip: 'One more',
                    onPressed: () => pick(const _AddOne()),
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            ),
            ListTile(
              key: const ValueKey('menu-move'),
              leading: const Icon(Icons.drive_file_move_outline),
              title: const Text('Move'),
              onTap: () => pick(const _Move()),
            ),
            if (product.reorder == ReorderState.none)
              ListTile(
                key: const ValueKey('menu-list'),
                leading: const Icon(Icons.shopping_basket_outlined),
                title: const Text('Add to Reorder list'),
                onTap: () => pick(const _SetList(ReorderState.needed)),
              )
            else
              ListTile(
                key: const ValueKey('menu-list'),
                leading: const Icon(Icons.remove_shopping_cart_outlined),
                title: const Text('Take off Reorder list'),
                onTap: () => pick(const _SetList(ReorderState.none)),
              ),
            ListTile(
              key: const ValueKey('menu-open'),
              leading: const Icon(Icons.open_in_new),
              title: const Text('Open'),
              onTap: () => pick(const _Open()),
            ),
            ListTile(
              key: const ValueKey('menu-delete'),
              leading: Icon(
                Icons.delete_outline,
                color: colors.destructiveAction,
              ),
              title: Text(
                'Delete',
                style: TextStyle(color: colors.destructiveAction),
              ),
              onTap: () => pick(const _Delete()),
            ),
          ],
        ),
      ),
    );
  }
}

/// Deletes [product] and offers Undo: from the quick menu and from a swipe.
Future<void> deleteWithUndo(
  BuildContext context,
  WidgetRef ref,
  Product product, {
  Tell? tell,
}) async {
  final say = _tellFor(context, tell);
  final service = ref.read(inventoryServiceProvider);
  unawaited(HapticFeedback.mediumImpact());
  await service.deleteProducts([product.id]);
  say(
    'Deleted ${product.title}',
    onUndo: () => service.restoreProducts([product]),
  );
}

/// A product row that slides left to Delete, with Undo.
class SwipeToDelete extends ConsumerWidget {
  const SwipeToDelete({
    required this.product,
    required this.child,
    this.enabled = true,
    super.key,
  });

  final Product product;
  final Widget child;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SwipeAction(
    actionKey: ValueKey('swipe-delete-${product.id}'),
    label: 'Delete',
    enabled: enabled && !ref.watch(viewOnlyProvider),
    onAction: () => deleteWithUndo(context, ref, product),
    child: child,
  );
}
