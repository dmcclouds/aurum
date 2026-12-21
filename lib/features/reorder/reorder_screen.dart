import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/inventory_rules.dart';
import '../../domain/product.dart';
import '../../domain/product_draft.dart';
import '../../domain/to_buy_item.dart';
import '../common/split_layout.dart';
import '../common/widgets.dart';
import '../product/product_form_screen.dart';
import '../product/quick_actions.dart';
import 'add_to_buy.dart';
import 'receive.dart';

/// What to buy, A to Z, in a card: each row led by its potency badge, as
/// in Products, with Received for when it arrives. Swipe for Note and
/// Remove.
class ReorderScreen extends ConsumerWidget {
  const ReorderScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final list = shoppingList(products);
    final items = [...?ref.watch(toBuyItemsProvider).value]
      ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    final empty = list.isEmpty && items.isEmpty;
    final viewOnly = ref.watch(viewOnlyProvider);

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        leading: sidebarButton(context),
        bottom: largeTitle(context, 'To Buy'),
        actions: [
          if (!empty)
            IconButton(
              key: const ValueKey('share-list'),
              tooltip: 'Share list',
              icon: const Icon(Icons.ios_share),
              onPressed: () => SharePlus.instance.share(
                ShareParams(
                  text: shoppingListText(list, items),
                  subject: 'To Buy',
                ),
              ),
            ),
          if (!viewOnly)
            IconButton(
              key: const ValueKey('add-to-buy'),
              tooltip: 'Add to To Buy',
              icon: const Icon(Icons.add),
              onPressed: () => addRemedyToBuy(context, ref),
            ),
        ],
      ),
      body: empty
          // The list fills from products and protocols, or from +.
          ? const Center(
              child: SingleChildScrollView(
                child: PasEmptyState(
                  key: ValueKey('reorder-empty'),
                  icon: Icons.shopping_basket_outlined,
                  title: 'Nothing to buy',
                  message:
                      'Tap + to add any remedy, or Add to To Buy at the '
                      'bottom of a product.',
                ),
              ),
            )
          : ListView(
              key: const ValueKey('reorder-list'),
              padding: const EdgeInsets.only(bottom: PasSpacing.section),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    PasSpacing.page,
                    0,
                    PasSpacing.page,
                    PasSpacing.compact,
                  ),
                  child: Text(
                    '${list.length + items.length} to buy',
                    key: const ValueKey('to-buy-count'),
                    style: PasTypography.bodySmall.copyWith(
                      color: colors.conclusionText,
                    ),
                  ),
                ),
                CardList(
                  children: [
                    for (final product in list) _ListItem(product: product),
                    for (final item in items) _WantedItem(item: item),
                  ],
                ),
              ],
            ),
    );
  }
}

class _ListItem extends ConsumerWidget {
  const _ListItem({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.read(inventoryServiceProvider);
    final viewOnly = ref.watch(viewOnlyProvider);

    return SwipeAction(
      actionKey: ValueKey('swipe-off-list-${product.id}'),
      label: 'Remove',
      enabled: !viewOnly,
      extraLabel: 'Note',
      extraKey: ValueKey('swipe-note-${product.id}'),
      onExtra: () async {
        final note = await _askNote(context, product.title, product.toBuyNote);
        if (note == null) return;
        await service.setToBuyNote(product, note.isEmpty ? null : note);
      },
      onAction: () async {
        await service.setReorder([product], ReorderState.none);
        if (context.mounted) {
          showMessage(
            context,
            'Removed from To Buy',
            onUndo: () => service.updateProduct(product),
          );
        }
      },
      child: InkWell(
        onTap: () => context.push('/product/${product.id}'),
        onLongPress: () => showProductMenu(context, ref, product),
        child: _Row(
          badge: ProductBadge(product: product),
          // The badge carries the potency, as in Products.
          title: product.kind == ProductKind.single
              ? product.name
              : product.title,
          note: product.toBuyNote,
          detail: product.detailLine,
          out: product.isOut,
          received: viewOnly
              ? null
              : _Received(
                  key: ValueKey('received-${product.id}'),
                  onPressed: () => receiveProduct(context, ref, product),
                ),
        ),
      ),
    );
  }
}

/// A remedy not kept yet. Received opens Add filled in; saving it takes the
/// entry off the list.
class _WantedItem extends ConsumerWidget {
  const _WantedItem({required this.item});

  final ToBuyItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.read(inventoryServiceProvider);
    final repo = ref.read(repositoryProvider);
    final viewOnly = ref.watch(viewOnlyProvider);

    return SwipeAction(
      actionKey: ValueKey('swipe-off-list-${item.id}'),
      label: 'Remove',
      enabled: !viewOnly,
      extraLabel: 'Note',
      extraKey: ValueKey('swipe-note-${item.id}'),
      onExtra: () async {
        final note = await _askNote(context, item.label, item.note);
        if (note == null) return;
        await service.setToBuyItemNote(item, note.isEmpty ? null : note);
      },
      onAction: () async {
        await service.removeToBuy(item.id);
        if (context.mounted) {
          showMessage(
            context,
            'Removed from To Buy',
            onUndo: () => repo.saveToBuy(item),
          );
        }
      },
      child: _Row(
        badge: KindBadge(
          kind: ProductKind.single,
          potency: item.potency,
          anyPotency: true,
        ),
        title: item.name,
        note: item.note,
        detail: 'Not in your inventory yet',
        received: viewOnly
            ? null
            : _Received(
                key: ValueKey('received-${item.id}'),
                onPressed: () => context.push(
                  '/add',
                  extra: AddRequest(
                    draft: ProductDraft(
                      kind: ProductKind.single,
                      name: item.name,
                      potency: item.potency,
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

/// A To Buy row: the badge, the name, its note and details, and Received.
class _Row extends StatelessWidget {
  const _Row({
    required this.badge,
    required this.title,
    required this.received,
    this.note,
    this.detail = '',
    this.out = false,
  });

  final Widget badge;
  final String title;
  final String? note;
  final String detail;
  final bool out;
  final Widget? received;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final aurum = context.aurum;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: PasSpacing.page,
        vertical: PasSpacing.standard,
      ),
      child: Row(
        children: [
          badge,
          const SizedBox(width: PasSpacing.standard),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: PasTypography.bodyLarge.copyWith(
                    color: colors.evidenceText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (note case final note?) _NoteLine(note),
                if (detail.isNotEmpty)
                  Text(
                    detail,
                    style: PasTypography.bodySmall.copyWith(
                      color: colors.conclusionText,
                    ),
                  ),
                // Under the name, so a long name keeps the width.
                if (out)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      children: [
                        StatePill(
                          'Out',
                          key: const ValueKey('out-label'),
                          ink: aurum.empty,
                          tint: aurum.emptyTint,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (received case final button?) ...[
            const SizedBox(width: PasSpacing.compact),
            button,
          ],
        ],
      ),
    );
  }
}

/// Received, as a small capsule in the inventory's gold tint: the iOS look
/// for an action in a row.
class _Received extends StatelessWidget {
  const _Received({required this.onPressed, super.key});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final gold = context.pasColors.primaryAction;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        backgroundColor: context.aurum.inventoryTint,
        foregroundColor: gold,
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: const StadiumBorder(),
        textStyle: PasTypography.label.copyWith(fontWeight: FontWeight.w600),
      ),
      child: const Text('Received'),
    );
  }
}

/// Asks for a To Buy note; empty clears it. Null when cancelled.
Future<String?> _askNote(BuildContext context, String label, String? now) =>
    askText(
      context,
      title: 'Note for $label',
      initial: now ?? '',
      hint: 'e.g. for eczema, 2nd line',
      action: 'Save',
      allowEmpty: true,
    );

/// A To Buy note, under the name. It goes when the entry does.
class _NoteLine extends StatelessWidget {
  const _NoteLine(this.note);

  final String note;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 1),
    child: Row(
      children: [
        Icon(
          Icons.sticky_note_2_outlined,
          size: 14,
          color: context.aurum.toBuy,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            note,
            style: PasTypography.bodySmall.copyWith(
              color: context.aurum.toBuy,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}
