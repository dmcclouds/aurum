import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/inventory_rules.dart';
import '../../domain/product.dart';
import '../common/widgets.dart';
import '../product/quick_actions.dart';
import 'receive.dart';

/// What to buy, A to Z, each with Received for when it arrives.
class ReorderScreen extends ConsumerWidget {
  const ReorderScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final list = shoppingList(products);

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        title: const Text('Reorder'),
        actions: [
          if (list.isNotEmpty)
            IconButton(
              key: const ValueKey('share-list'),
              tooltip: 'Share list',
              icon: const Icon(Icons.ios_share),
              onPressed: () => SharePlus.instance.share(
                ShareParams(
                  text: shoppingListText(list),
                  subject: 'Reorder list',
                ),
              ),
            ),
        ],
      ),
      body: list.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(PasSpacing.section),
              child: Text(
                'Nothing to buy.',
                textAlign: TextAlign.center,
                style: PasTypography.bodyStandard.copyWith(
                  color: colors.conclusionText,
                ),
              ),
            )
          : ListView.separated(
              key: const ValueKey('reorder-list'),
              padding: const EdgeInsets.only(bottom: PasSpacing.section),
              itemCount: list.length,
              separatorBuilder: (_, _) => Divider(
                height: 1,
                indent: PasSpacing.page,
                color: colors.divider,
              ),
              itemBuilder: (context, index) => _ListItem(product: list[index]),
            ),
    );
  }
}

class _ListItem extends ConsumerWidget {
  const _ListItem({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final service = ref.read(inventoryServiceProvider);
    final viewOnly = ref.watch(viewOnlyProvider);

    return SwipeAction(
      actionKey: ValueKey('swipe-off-list-${product.id}'),
      label: 'Off list',
      enabled: !viewOnly,
      onAction: () async {
        await service.setReorder([product], ReorderState.none);
        if (context.mounted) {
          showMessage(
            context,
            'Off the Reorder list',
            onUndo: () => service.updateProduct(product),
          );
        }
      },
      child: InkWell(
        onTap: () => context.push('/product/${product.id}'),
        onLongPress: () => showProductMenu(context, ref, product),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            PasSpacing.page,
            PasSpacing.compact,
            PasSpacing.compact,
            PasSpacing.compact,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.title,
                      style: PasTypography.bodyLarge.copyWith(
                        color: colors.evidenceText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (product.detailLine.isNotEmpty || product.isOut)
                      Text(
                        [
                          if (product.detailLine.isNotEmpty) product.detailLine,
                          if (product.isOut) 'Out',
                        ].join(' · '),
                        style: PasTypography.bodySmall.copyWith(
                          color: colors.conclusionText,
                        ),
                      ),
                  ],
                ),
              ),
              if (!viewOnly)
                TextButton(
                  key: ValueKey('received-${product.id}'),
                  onPressed: () => receiveProduct(context, ref, product),
                  child: const Text('Received'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
