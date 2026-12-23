import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/inventory_rules.dart';
import '../../domain/potency.dart';
import '../../domain/product.dart';
import '../../domain/protocol_check.dart';
import '../common/split_layout.dart';
import '../common/widgets.dart';
import '../places/place_rows.dart';
import '../tags/tag_screen.dart';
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
        appBar: AppBar(automaticallyImplyLeading: showsBack(context)),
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
        automaticallyImplyLeading: showsBack(context),
        actions: [
          if (!viewOnly)
            TextButton(
              key: const ValueKey('edit'),
              onPressed: () => openEditor(context, '/product/${product.id}'),
              child: const Text('Edit'),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: PasSpacing.section),
        children: [
          PageHeaderCard(
            key: const ValueKey('product-header'),
            tile: _tile(product),
            title: _potencyInTile(product) ? product.name : product.title,
            subtitle: product.detailLine.isEmpty ? null : product.detailLine,
            stats: [
              ('${product.quantity}', 'in all'),
              if (product.places.length > 1)
                ('${product.places.length}', 'locations'),
              if (product.kind == ProductKind.combination &&
                  product.ingredients.isNotEmpty)
                (
                  '${product.remedyNames.toSet().length}',
                  product.remedyNames.toSet().length == 1
                      ? 'remedy'
                      : 'remedies',
                ),
            ],
          ),
          if (product.kind == ProductKind.combination &&
              product.ingredients.isNotEmpty) ...[
            const SectionLabel('Remedies'),
            _padded(
              _Section(
                children: [
                  // One row per remedy, its potencies leading, as on a
                  // protocol; tap for the remedy.
                  for (final MapEntry(key: name, value: potencies) in _byRemedy(
                    product.ingredients,
                  ).entries)
                    InkWell(
                      key: ValueKey('ingredient-$name'),
                      onTap: () =>
                          context.push('/remedy/${Uri.encodeComponent(name)}'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: PasSpacing.standard,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (final (i, potency) in potencies.indexed)
                                  Padding(
                                    padding: EdgeInsets.only(
                                      top: i == 0 ? 0 : 4,
                                    ),
                                    child: KindBadge(
                                      kind: ProductKind.single,
                                      potency: potency,
                                    ),
                                  ),
                                if (potencies.isEmpty)
                                  const KindBadge(kind: ProductKind.single),
                              ],
                            ),
                            const SizedBox(width: PasSpacing.standard),
                            Expanded(
                              child: Text(
                                name,
                                style: PasTypography.bodyLarge.copyWith(
                                  color: colors.evidenceText,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.chevron_right,
                              color: colors.conclusionText,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          SectionLabel(product.places.length > 1 ? 'Locations' : 'Location'),
          if (product.isOut) ...[
            _padded(
              Text(
                'Out',
                key: const ValueKey('detail-out'),
                style: PasTypography.bodyLarge.copyWith(
                  color: context.aurum.empty,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            // Its place, kept for the next bottle: + puts one back.
            KeptPlaceRows(product: product),
          ] else if (viewOnly)
            _padded(PlacesText(product: product))
          else
            // Its card has the page margin already.
            PlaceRows(
              places: product.places,
              onCount: (index, count) =>
                  changeCount(context, ref, product, index, count),
              onTap: (index) =>
                  moveAndTell(context, ref, product, product.places[index]),
              tapHint: 'Move',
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
                FlatCard(
                  padding: EdgeInsets.zero,
                  child: Material(
                    type: MaterialType.transparency,
                    child: Column(
                      children: [
                        for (final (i, use) in uses.indexed) ...[
                          if (i > 0) Divider(height: 1, color: colors.divider),
                          Container(
                            decoration: BoxDecoration(
                              border: Border(
                                left: BorderSide(
                                  color: context.aurum.protocols,
                                  width: 5,
                                ),
                              ),
                            ),
                            child: ListTile(
                              key: ValueKey('in-protocol-${use.protocol.id}'),
                              title: Text(
                                [
                                  use.protocol.conditions.join(', '),
                                  ?use.protocol.source,
                                ].join(' · '),
                              ),
                              subtitle: use.anyPotency
                                  ? Text(
                                      'Any potency',
                                      style: TextStyle(
                                        color: context.aurum.protocols,
                                      ),
                                    )
                                  : null,
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () =>
                                  context.push('/protocol/${use.protocol.id}'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          if (product.notes != null) ...[
            const SectionLabel('Notes'),
            _padded(
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: context.aurum.inventoryTint,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.sticky_note_2_outlined,
                      size: 20,
                      color: colors.primaryAction,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        product.notes!,
                        style: PasTypography.bodyStandard.copyWith(
                          color: colors.evidenceText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          // A convenience, so quiet and last: after what matters here.
          if (!viewOnly) ...[
            const SizedBox(height: PasSpacing.comfortable),
            _padded(_ToBuyRow(product: product)),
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

  /// The potency stands in the tile, so the title is the name alone.
  static bool _potencyInTile(Product p) =>
      p.kind == ProductKind.single && p.potency != null;

  static Widget _tile(Product p) => switch (p.kind) {
    ProductKind.single when p.potency != null => PageTile(
      text: p.potency!.scale == PotencyScale.motherTincture
          ? 'Ø'
          : p.potency!.label,
    ),
    ProductKind.combination => const PageTile(text: 'COMBO', outlined: true),
    _ => const PageTile(),
  };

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

/// A product's tags. Tapping one shows everything with that tag.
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
                  onPressed: () => openTag(context, ref, tag),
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
  Widget build(BuildContext context) => FlatCard(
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

/// Add to To Buy, or On To Buy with Remove: a small row in the To Buy
/// colour.
class _ToBuyRow extends ConsumerWidget {
  const _ToBuyRow({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final ink = context.aurum.toBuy;
    final service = ref.read(inventoryServiceProvider);
    final listed = product.reorder == ReorderState.needed;
    if (!listed) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const ValueKey('detail-list'),
          style: TextButton.styleFrom(foregroundColor: ink),
          onPressed: () => service.setReorder([product], ReorderState.needed),
          icon: const Icon(Icons.shopping_basket_outlined, size: 20),
          label: const Text('Add to To Buy'),
        ),
      );
    }
    return Row(
      key: const ValueKey('detail-list'),
      children: [
        const SizedBox(width: 12),
        Icon(Icons.shopping_basket_outlined, size: 20, color: ink),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'On To Buy',
            style: PasTypography.bodyStandard.copyWith(
              color: colors.evidenceText,
            ),
          ),
        ),
        TextButton(
          key: const ValueKey('detail-list-remove'),
          style: TextButton.styleFrom(foregroundColor: ink),
          onPressed: () => service.setReorder([product], ReorderState.none),
          child: const Text('Remove'),
        ),
      ],
    );
  }
}
