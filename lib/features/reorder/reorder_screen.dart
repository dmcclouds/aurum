import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/inventory_rules.dart';
import '../../domain/product.dart';
import '../common/widgets.dart';
import '../product/quick_actions.dart';
import 'receive.dart';

class ReorderScreen extends ConsumerStatefulWidget {
  const ReorderScreen({super.key});

  @override
  ConsumerState<ReorderScreen> createState() => _ReorderScreenState();
}

class _ReorderScreenState extends ConsumerState<ReorderScreen> {
  ReorderState _tab = ReorderState.needed;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final now = ref.watch(clockProvider)();
    final viewOnly = ref.watch(viewOnlyProvider);
    final onList = products.where((p) => p.reorder == _tab).toList();
    final byVendor = shoppingListByVendor(onList);
    final neededCount = products
        .where((p) => p.reorder == ReorderState.needed)
        .length;
    final orderedCount = products
        .where((p) => p.reorder == ReorderState.ordered)
        .length;
    final expiring =
        products
            .where(
              (p) =>
                  p.reorder == ReorderState.none &&
                  {
                    ExpiryStatus.soon,
                    ExpiryStatus.expired,
                  }.contains(p.expiryStatus(now)),
            )
            .toList()
          ..sort((a, b) => a.expiresOn!.compareTo(b.expiresOn!));

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        title: const Text('Reorder'),
        actions: [
          if (byVendor.isNotEmpty)
            IconButton(
              key: const ValueKey('share-list'),
              tooltip: 'Share list',
              icon: const Icon(Icons.ios_share),
              onPressed: () => SharePlus.instance.share(
                ShareParams(
                  text: shoppingListText(byVendor),
                  subject: 'Reorder list',
                ),
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: PasSpacing.section),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: PasSpacing.page,
              vertical: PasSpacing.compact,
            ),
            child: PasSegmentedControl<ReorderState>(
              groupValue: _tab,
              children: {
                ReorderState.needed: Text('To buy · $neededCount'),
                ReorderState.ordered: Text('Ordered · $orderedCount'),
              },
              onValueChanged: (tab) => setState(() => _tab = tab),
            ),
          ),
          if (byVendor.isEmpty)
            Padding(
              padding: const EdgeInsets.all(PasSpacing.section),
              child: Text(
                _tab == ReorderState.needed
                    ? 'Nothing to buy. Low and Empty items appear here.'
                    : 'Nothing on order.',
                textAlign: TextAlign.center,
                style: PasTypography.bodyStandard.copyWith(
                  color: colors.conclusionText,
                ),
              ),
            ),
          for (final entry in byVendor.entries) ...[
            SectionLabel(
              entry.key ?? 'No shop set',
              trailing: viewOnly
                  ? null
                  : TextButton(
                      onPressed: () => _tab == ReorderState.needed
                          ? ref
                                .read(inventoryServiceProvider)
                                .setReorder(entry.value, ReorderState.ordered)
                          : receiveProducts(context, ref, entry.value),
                      child: Text(
                        _tab == ReorderState.needed
                            ? 'All ordered'
                            : 'All received',
                      ),
                    ),
            ),
            for (final product in entry.value) _ListItem(product: product),
          ],
          if (expiring.isNotEmpty && _tab == ReorderState.needed) ...[
            const SectionLabel('Expiring'),
            for (final product in expiring)
              Row(
                children: [
                  Expanded(
                    child: ProductRow(
                      product: product,
                      locations: ref.watch(locationTreeProvider),
                      now: now,
                      onTap: () => context.push('/product/${product.id}'),
                    ),
                  ),
                  if (!viewOnly)
                    IconButton(
                      tooltip: 'Add to list',
                      icon: Icon(
                        Icons.add_shopping_cart,
                        color: colors.primaryAction,
                      ),
                      onPressed: () => ref
                          .read(inventoryServiceProvider)
                          .setReorder([product], ReorderState.needed),
                    ),
                  const SizedBox(width: PasSpacing.compact),
                ],
              ),
          ],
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
    final colors = context.pasColors;
    final service = ref.read(inventoryServiceProvider);
    final url = Uri.tryParse(product.vendorUrl ?? '');
    final needed = product.reorder == ReorderState.needed;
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
                    if (product.detailLine.isNotEmpty)
                      Text(
                        product.detailLine,
                        style: PasTypography.bodySmall.copyWith(
                          color: colors.conclusionText,
                        ),
                      ),
                  ],
                ),
              ),
              if (url != null && url.hasScheme)
                IconButton(
                  tooltip: 'Buy again',
                  icon: const Icon(Icons.open_in_new),
                  onPressed: () =>
                      launchUrl(url, mode: LaunchMode.externalApplication),
                ),
              if (!viewOnly)
                TextButton(
                  key: ValueKey(
                    '${needed ? 'ordered' : 'received'}-${product.id}',
                  ),
                  onPressed: () => needed
                      ? service.setReorder([product], ReorderState.ordered)
                      : receiveProducts(context, ref, [product]),
                  child: Text(needed ? 'Ordered' : 'Received'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
