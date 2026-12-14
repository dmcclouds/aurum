import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/product.dart';
import '../../domain/product_draft.dart';
import '../common/widgets.dart';
import '../places/case_grid.dart';
import '../places/location_picker.dart';
import '../reorder/receive.dart';
import 'product_form_screen.dart';

class ProductDetailScreen extends ConsumerWidget {
  const ProductDetailScreen({required this.productId, super.key});

  final String productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final products = ref.watch(productsProvider);
    final product = products.value?.where((p) => p.id == productId).firstOrNull;
    final tree = ref.watch(locationTreeProvider);
    final service = ref.read(inventoryServiceProvider);
    final now = ref.watch(clockProvider)();

    if (product == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: products.isLoading
              ? const CircularProgressIndicator.adaptive()
              : const Text('This product was deleted.'),
        ),
      );
    }

    final where = tree.label(product.locationId, slot: product.slot);
    final expiry = product.expiryStatus(now);

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        actions: [
          TextButton(
            key: const ValueKey('edit'),
            onPressed: () => context.push('/product/${product.id}/edit'),
            child: const Text('Edit'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: PasSpacing.section),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PasSpacing.page,
              0,
              PasSpacing.page,
              PasSpacing.compact,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.title,
                  style: PasTypography.display.copyWith(
                    color: colors.evidenceText,
                  ),
                ),
                if (product.detailLine.isNotEmpty) ...[
                  const SizedBox(height: PasSpacing.tight),
                  Text(
                    product.detailLine,
                    style: PasTypography.bodyLarge.copyWith(
                      color: colors.conclusionText,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (product.kind == ProductKind.combination &&
              product.ingredients.isNotEmpty) ...[
            const SectionLabel('Remedies in it'),
            _padded(
              PasListSection(
                children: [
                  for (final ingredient in product.ingredients)
                    PasListRow(title: ingredient.label, showChevron: false),
                ],
              ),
            ),
          ],
          const SectionLabel('Quantity'),
          _padded(
            PasCard(
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'How many you have',
                      style: PasTypography.bodyStandard.copyWith(
                        color: colors.evidenceText,
                      ),
                    ),
                  ),
                  QuantityStepper(
                    value: product.quantity,
                    onChanged: (quantity) => service.updateProduct(
                      product.copyWith(quantity: quantity),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SectionLabel(
            product.quantity > 1 ? 'Level of the open one' : 'Level',
          ),
          _padded(
            LevelPicker(
              value: product.level,
              onChanged: (level) async {
                // With spares, Empty opens the next one (see withLevel).
                final opensNext =
                    level == StockLevel.empty && product.quantity > 1;
                await service.setLevel(product, level);
                if (opensNext && context.mounted) {
                  showMessage(
                    context,
                    'Opened the next one. ${product.quantity - 1} left.',
                    onUndo: () => service.updateProduct(product),
                  );
                }
              },
            ),
          ),
          const SectionLabel('Where it is'),
          _padded(
            PasListSection(
              children: [
                PasListRow(
                  key: const ValueKey('detail-location'),
                  title: where.isEmpty ? 'No place set' : where,
                  leading: Icon(
                    Icons.place_outlined,
                    color: colors.conclusionText,
                  ),
                  onTap: () async {
                    final choice = await pickLocation(
                      context,
                      current: product.locationId,
                    );
                    if (choice == null) return;
                    final location = tree[choice.locationId];
                    int? slot;
                    if (location != null && location.isCase) {
                      if (!context.mounted) return;
                      slot = await askSlot(context, ref, location.id);
                    }
                    await service.updateProduct(
                      product.copyWith(
                        locationId: () => choice.locationId,
                        slot: () => slot,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SectionLabel('Buying'),
          _padded(_ReorderCard(product: product)),
          if (_hasDetails(product)) ...[
            const SectionLabel('Details'),
            _padded(
              PasListSection(
                children: [
                  if (product.expiresOn != null)
                    PasListRow(
                      title: 'Expires',
                      trailing: Text(
                        monthYear(product.expiresOn!),
                        style: PasTypography.bodyStandard.copyWith(
                          color: switch (expiry) {
                            ExpiryStatus.expired => context.aurum.empty,
                            ExpiryStatus.soon => context.aurum.low,
                            _ => colors.conclusionText,
                          },
                        ),
                      ),
                      showChevron: false,
                    ),
                  if (product.openedOn != null)
                    _detail('Opened', monthYear(product.openedOn!)),
                  if (product.lot != null) _detail('Lot', product.lot!),
                  if (product.pelletSize != null)
                    _detail('Pellet size', product.pelletSize!),
                  if (product.price != null)
                    _detail('Price', product.price!.toStringAsFixed(2)),
                  if (product.barcode != null)
                    _detail('Barcode', product.barcode!),
                  if (product.tags.isNotEmpty)
                    _detail('Tags', product.tags.join(', ')),
                ],
              ),
            ),
          ],
          if (product.notes != null) ...[
            const SectionLabel('Notes'),
            _padded(
              PasCard(
                child: Text(
                  product.notes!,
                  style: PasTypography.bodyStandard.copyWith(
                    color: colors.evidenceText,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: PasSpacing.generous),
          _padded(
            PasOutlinedButton.icon(
              key: const ValueKey('add-like-this'),
              onPressed: () => context.push(
                '/add',
                extra: AddRequest(
                  draft: ProductDraft.copyOf(product),
                  locationId: product.locationId,
                ),
              ),
              icon: Icons.copy_outlined,
              label: 'Add another like this',
            ),
          ),
          const SizedBox(height: PasSpacing.compact),
          Center(
            child: TextButton(
              key: const ValueKey('delete'),
              style: TextButton.styleFrom(
                foregroundColor: colors.destructiveAction,
              ),
              onPressed: () async {
                final ok = await confirm(
                  context,
                  title: 'Delete ${product.title}?',
                  message: 'It is removed from all your devices.',
                  action: 'Delete',
                  destructive: true,
                );
                if (!ok || !context.mounted) return;
                final messenger = ScaffoldMessenger.of(context);
                await service.deleteProducts([product.id]);
                if (context.mounted) context.pop();
                messenger.showSnackBar(
                  SnackBar(
                    content: Text('Deleted ${product.title}.'),
                    behavior: SnackBarBehavior.floating,
                    action: SnackBarAction(
                      label: 'Undo',
                      onPressed: () => service.restoreProducts([product]),
                    ),
                  ),
                );
              },
              child: const Text('Delete'),
            ),
          ),
        ],
      ),
    );
  }

  bool _hasDetails(Product p) =>
      p.expiresOn != null ||
      p.openedOn != null ||
      p.lot != null ||
      p.pelletSize != null ||
      p.price != null ||
      p.barcode != null ||
      p.tags.isNotEmpty;

  Widget _detail(String title, String value) => Builder(
    builder: (context) => PasListRow(
      title: title,
      trailing: Text(
        value,
        style: PasTypography.bodyStandard.copyWith(
          color: context.pasColors.conclusionText,
        ),
      ),
      showChevron: false,
    ),
  );

  static Widget _padded(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
    child: child,
  );
}

class _ReorderCard extends ConsumerWidget {
  const _ReorderCard({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final service = ref.read(inventoryServiceProvider);
    final status = switch (product.reorder) {
      ReorderState.none => 'Not on the shopping list',
      ReorderState.needed => 'On the shopping list',
      ReorderState.ordered => 'Ordered',
    };
    final url = Uri.tryParse(product.vendorUrl ?? '');

    return PasCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            status,
            style: PasTypography.bodyLarge.copyWith(color: colors.evidenceText),
          ),
          if (product.vendor != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'From ${product.vendor}',
                style: PasTypography.bodySmall.copyWith(
                  color: colors.conclusionText,
                ),
              ),
            ),
          const SizedBox(height: PasSpacing.standard),
          Wrap(
            spacing: PasSpacing.compact,
            runSpacing: PasSpacing.compact,
            children: [
              switch (product.reorder) {
                ReorderState.none => PasOutlinedButton.icon(
                  key: const ValueKey('to-buy'),
                  dense: true,
                  onPressed: () =>
                      service.setReorder([product], ReorderState.needed),
                  icon: Icons.add_shopping_cart,
                  label: 'Add to shopping list',
                ),
                ReorderState.needed => PasOutlinedButton.icon(
                  key: const ValueKey('mark-ordered'),
                  dense: true,
                  onPressed: () =>
                      service.setReorder([product], ReorderState.ordered),
                  icon: Icons.local_shipping_outlined,
                  label: 'Mark ordered',
                ),
                ReorderState.ordered => PasOutlinedButton.icon(
                  key: const ValueKey('mark-received'),
                  dense: true,
                  onPressed: () => receiveProducts(context, ref, [product]),
                  icon: Icons.inventory_outlined,
                  label: 'Received',
                ),
              },
              if (product.reorder != ReorderState.none)
                TextButton(
                  onPressed: () =>
                      service.setReorder([product], ReorderState.none),
                  child: const Text('Remove'),
                ),
              if (url != null && url.hasScheme)
                TextButton.icon(
                  onPressed: () =>
                      launchUrl(url, mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text('Buy again'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
