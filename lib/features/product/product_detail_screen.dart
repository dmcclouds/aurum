import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/potency.dart';
import '../../domain/product.dart';
import '../common/widgets.dart';
import '../inventory/remedy_list.dart';
import '../places/case_grid.dart';
import '../places/location_picker.dart';
import '../reorder/receive.dart';
import 'product_form_screen.dart';
import 'quick_actions.dart';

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
    // View only: the same page, with nothing that changes the product.
    final viewOnly = ref.watch(viewOnlyProvider);

    if (product == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: products.isLoading
              ? const CircularProgressIndicator.adaptive()
              : const Text('Deleted.'),
        ),
      );
    }

    final where = tree.label(product.locationId, slot: product.slot);
    final expiry = product.expiryStatus(now);

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        actions: [
          if (!viewOnly)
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
              _Section(
                children: [
                  // One row per remedy, with a chip for each potency.
                  for (final MapEntry(key: name, value: potencies) in _byRemedy(
                    product.ingredients,
                  ).entries)
                    PasListRow(
                      key: ValueKey('ingredient-$name'),
                      title: name,
                      showChevron: false,
                      trailing: Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          for (final potency in potencies)
                            PotencyPill(
                              potency: potency,
                              count: 1,
                              level: null,
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: PasSpacing.comfortable),
          _padded(
            PasCard(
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
                  if (viewOnly)
                    Text(
                      '${product.quantity}',
                      key: const ValueKey('quantity-shown'),
                      style: PasTypography.bodyLarge.copyWith(
                        color: colors.evidenceText,
                      ),
                    )
                  else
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
          const SectionLabel('Level'),
          _padded(
            // View only: shows the level, takes no taps.
            IgnorePointer(
              ignoring: viewOnly,
              child: LevelPicker(
                value: product.level,
                onChanged: (level) =>
                    setLevelAndTell(context, service, product, level),
              ),
            ),
          ),
          const SectionLabel('Location'),
          _padded(
            _Section(
              children: [
                PasListRow(
                  key: const ValueKey('detail-location'),
                  title: where.isEmpty ? 'None' : where,
                  leading: Icon(
                    Icons.place_outlined,
                    color: colors.conclusionText,
                  ),
                  showChevron: !viewOnly,
                  onTap: viewOnly
                      ? null
                      : () async {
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
          const SectionLabel('Reorder'),
          _padded(_ReorderCard(product: product)),
          if (_hasDetails(product)) ...[
            const SectionLabel('Details'),
            _padded(
              _Section(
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
          if (!viewOnly) ...[
            const SizedBox(height: PasSpacing.generous),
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
                    message: 'Removes it from all devices.',
                    action: 'Delete',
                    destructive: true,
                  );
                  if (!ok || !context.mounted) return;
                  final messenger = ScaffoldMessenger.of(context);
                  await service.deleteProducts([product.id]);
                  if (context.mounted) context.pop();
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text('Deleted ${product.title}'),
                      behavior: SnackBarBehavior.floating,
                      duration: messageDuration,
                      persist: false,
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
    final viewOnly = ref.watch(viewOnlyProvider);
    final status = switch (product.reorder) {
      ReorderState.none => 'Not on list',
      ReorderState.needed => 'To buy',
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
              if (!viewOnly) ...[
                switch (product.reorder) {
                  ReorderState.none => PasOutlinedButton.icon(
                    key: const ValueKey('to-buy'),
                    dense: true,
                    onPressed: () =>
                        service.setReorder([product], ReorderState.needed),
                    icon: Icons.add_shopping_cart,
                    label: 'Add to list',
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
              ],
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

Map<String, List<Potency>> _byRemedy(List<Ingredient> ingredients) {
  final out = <String, List<Potency>>{};
  for (final ingredient in ingredients) {
    out.putIfAbsent(ingredient.name, () => []).addAll([?ingredient.potency]);
  }
  return out;
}

/// Rows in a card as wide as the page's other cards. iOS's inset-grouped
/// list adds its own margin, which made these narrower than Quantity and
/// Reorder.
class _Section extends StatelessWidget {
  const _Section({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => PasCard(
    padding: EdgeInsets.zero,
    child: ClipRRect(
      borderRadius: PasRadius.largeRadius,
      child: Column(
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: PasSpacing.page,
                color: context.pasColors.divider,
              ),
            child,
          ],
        ],
      ),
    ),
  );
}
