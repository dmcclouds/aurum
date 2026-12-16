import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/inventory_filter.dart';
import '../../domain/inventory_rules.dart';
import '../../domain/potency.dart';
import '../../domain/product.dart';
import '../../domain/protocol_check.dart';
import '../common/widgets.dart';
import '../inventory/remedy_list.dart';
import '../places/place_rows.dart';
import 'quick_actions.dart';

class ProductDetailScreen extends ConsumerWidget {
  const ProductDetailScreen({required this.productId, super.key});

  final String productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final products = ref.watch(productsProvider);
    final product = products.value?.where((p) => p.id == productId).firstOrNull;
    final service = ref.read(inventoryServiceProvider);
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
            const SectionLabel('Remedies'),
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
                            PotencyPill(potency: potency, count: 1),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
          SectionLabel(
            'Where it is',
            trailing: product.places.isEmpty
                ? null
                : Text(
                    '${product.quantity} in all',
                    key: const ValueKey('in-all'),
                    style: PasTypography.caption.copyWith(
                      color: colors.conclusionText,
                    ),
                  ),
          ),
          if (product.isOut)
            _padded(
              Text(
                'Out',
                key: const ValueKey('detail-out'),
                style: PasTypography.bodyLarge.copyWith(
                  color: context.aurum.empty,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else if (viewOnly)
            _padded(PlacesText(product: product))
          else
            _padded(
              PlaceRows(
                places: product.places,
                onCount: (index, count) =>
                    changeCount(context, ref, product, index, count),
                onTap: (index) =>
                    moveAndTell(context, ref, product, product.places[index]),
                tapHint: 'Move',
              ),
            ),
          if (!viewOnly) ...[
            _padded(
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const ValueKey('add-place'),
                  onPressed: () async {
                    final at = await pickPlace(
                      context,
                      ref,
                      current: receivingPlace(product)?.locationId,
                    );
                    if (at == null) return;
                    await service.addToExisting(product, [at]);
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Add to another location'),
                ),
              ),
            ),
            const SizedBox(height: PasSpacing.compact),
            _padded(
              _Section(
                children: [
                  PasListRow(
                    key: const ValueKey('detail-list'),
                    title: product.reorder == ReorderState.needed
                        ? 'On To Buy'
                        : 'Add to To Buy',
                    leading: Icon(
                      Icons.shopping_basket_outlined,
                      color: colors.primaryAction,
                    ),
                    trailing: product.reorder == ReorderState.needed
                        ? TextButton(
                            key: const ValueKey('detail-list-remove'),
                            onPressed: () => service.setReorder([
                              product,
                            ], ReorderState.none),
                            child: const Text('Remove'),
                          )
                        : null,
                    showChevron: false,
                    onTap: product.reorder == ReorderState.needed
                        ? null
                        : () => service.setReorder([
                            product,
                          ], ReorderState.needed),
                  ),
                ],
              ),
            ),
          ],
          if (_hasDetails(product)) ...[
            const SectionLabel('Details'),
            _padded(
              _Section(
                children: [
                  if (product.pelletSize != null)
                    _detail('Pellet size', product.pelletSize!),
                  if (product.tags.isNotEmpty) _TagsRow(tags: product.tags),
                ],
              ),
            ),
          ],
          if (ref.watch(protocolsOnProvider).value ?? false)
            if (protocolsUsing(
                  product,
                  ref.watch(protocolsProvider).value ?? const [],
                )
                case final uses when uses.isNotEmpty) ...[
              const SectionLabel('In protocols'),
              _padded(
                PasCard(
                  padding: EdgeInsets.zero,
                  child: Material(
                    type: MaterialType.transparency,
                    child: Column(
                      children: [
                        for (final use in uses)
                          ListTile(
                            key: ValueKey('in-protocol-${use.protocol.id}'),
                            title: Text(
                              [
                                use.protocol.conditions.join(', '),
                                ?use.protocol.name,
                              ].join(' · '),
                            ),
                            subtitle: use.anyPotency
                                ? const Text('Any potency')
                                : null,
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () =>
                                context.push('/protocol/${use.protocol.id}'),
                          ),
                      ],
                    ),
                  ),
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
                    message: 'Removes it and where it is, on all devices.',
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
                child: const Text('Delete product'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  bool _hasDetails(Product p) => p.pelletSize != null || p.tags.isNotEmpty;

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

/// A product's tags. Tapping one opens Inventory showing everything with
/// that tag.
class _TagsRow extends ConsumerWidget {
  const _TagsRow({required this.tags});

  final List<String> tags;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    return Padding(
      padding: const EdgeInsets.all(PasSpacing.standard),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tags',
            style: PasTypography.bodyLarge.copyWith(color: colors.evidenceText),
          ),
          const SizedBox(height: PasSpacing.compact),
          Wrap(
            spacing: PasSpacing.compact,
            runSpacing: PasSpacing.compact,
            children: [
              for (final tag in tags)
                ActionChip(
                  key: ValueKey('tag-$tag'),
                  label: Text(tag),
                  tooltip: 'Everything tagged $tag',
                  onPressed: () {
                    ref
                        .read(inventoryViewProvider.notifier)
                        .applyFilter(InventoryFilter(tags: {tag}));
                    context.go('/inventory');
                  },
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
