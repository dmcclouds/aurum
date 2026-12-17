import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/inventory_filter.dart';
import '../../domain/potency.dart';
import '../../domain/product.dart';
import '../../domain/product_draft.dart';
import '../common/widgets.dart';
import '../product/product_form_screen.dart';
import '../product/quick_actions.dart';
import 'remedy_list.dart';

/// Everything held of one remedy: its products grouped by potency, each
/// with where it is.
class RemedyScreen extends ConsumerWidget {
  const RemedyScreen({required this.name, super.key});

  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final loaded = ref.watch(productsProvider);
    final all = loaded.value ?? const <Product>[];
    final tree = ref.watch(locationTreeProvider);
    final products = all.where((p) => p.name == name).toList();
    // Combinations with this remedy among their ingredients.
    final combinations = [
      for (final p in all)
        if (p.kind == ProductKind.combination &&
            p.name != name &&
            p.ingredients.any((i) => sameRemedyName(i.name, name)))
          p,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final group = RemedyGroup(name, products, combinations: combinations);
    // Each under the potency it holds this remedy at; one that gives none,
    // under Also in.
    final comboBy = <Potency, List<Product>>{};
    final alsoIn = <Product>[];
    for (final combination in combinations) {
      final potencies = {
        for (final i in group.ingredientsOf(combination)) ?i.potency,
      };
      if (potencies.isEmpty) alsoIn.add(combination);
      for (final potency in potencies) {
        comboBy.putIfAbsent(potency, () => []).add(combination);
      }
    }
    final isRemedy = products.any((p) => p.kind == ProductKind.single);

    // Lowest potency first; products with none last, under no heading when
    // nothing here has a potency.
    final byPotency = <Potency?, List<Product>>{};
    for (final product in products) {
      byPotency.putIfAbsent(product.potency, () => []).add(product);
    }
    final keys = {...byPotency.keys, ...comboBy.keys}.toList()
      ..sort((a, b) {
        if (a == null) return b == null ? 0 : 1;
        if (b == null) return -1;
        return a.compareTo(b);
      });
    final headed = keys.any((k) => k != null);

    final places = products
        .expand((p) => p.locationIds)
        .nonNulls
        .toSet()
        .length;

    // Nothing left here (its last product was deleted from the page on top):
    // back to the list as soon as this page is in front again, rather than
    // an empty page.
    final empty = loaded.hasValue && products.isEmpty && combinations.isEmpty;
    if (empty && (ModalRoute.of(context)?.isCurrent ?? false)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted &&
            (ModalRoute.of(context)?.isCurrent ?? false) &&
            context.canPop()) {
          context.pop();
        }
      });
    }

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(),
      body: products.isEmpty && combinations.isEmpty
          ? const Center(child: Text('No products'))
          : ListView(
              key: const ValueKey('remedy-screen'),
              padding: const EdgeInsets.only(bottom: PasSpacing.section),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    PasSpacing.page,
                    0,
                    PasSpacing.page,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: PasTypography.display.copyWith(
                          color: colors.evidenceText,
                        ),
                      ),
                      const SizedBox(height: PasSpacing.tight),
                      Text(
                        [
                          productsLabel(group.quantity),
                          if (places > 1) '$places locations',
                        ].join(' · '),
                        style: PasTypography.bodyLarge.copyWith(
                          color: colors.conclusionText,
                        ),
                      ),
                    ],
                  ),
                ),
                for (final potency in keys) ...[
                  if (headed && potency != null)
                    _PotencyHeading(
                      key: ValueKey('potency-${potency.label}'),
                      potency: potency,
                      count: _count(byPotency[potency] ?? const []),
                      combinations: comboBy[potency]?.length ?? 0,
                    )
                  else if (headed)
                    const SectionLabel(
                      'No potency',
                      key: ValueKey('potency-none'),
                    )
                  else
                    const SizedBox(height: PasSpacing.comfortable),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: PasSpacing.page,
                    ),
                    child: PasCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final (i, product)
                              in (byPotency[potency] ?? const <Product>[])
                                  .indexed) ...[
                            if (i > 0)
                              Divider(height: 1, color: colors.divider),
                            ProductRow(
                              key: ValueKey('product-${product.id}'),
                              product: product,
                              locations: tree,
                              underRemedy: true,
                              onTap: () =>
                                  context.push('/product/${product.id}'),
                              onLongPress: () =>
                                  showProductMenu(context, ref, product),
                            ),
                          ],
                          // Combinations holding it at this potency, after
                          // its own bottles, with their COMBO badge.
                          for (final (i, product)
                              in (comboBy[potency] ?? const <Product>[])
                                  .indexed) ...[
                            if (i > 0 || byPotency[potency] != null)
                              Divider(height: 1, color: colors.divider),
                            ProductRow(
                              key: ValueKey('also-in-${product.id}'),
                              product: product,
                              locations: tree,
                              onTap: () =>
                                  context.push('/product/${product.id}'),
                              onLongPress: () =>
                                  showProductMenu(context, ref, product),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
                if (alsoIn.isNotEmpty) ...[
                  const SectionLabel('Also in', key: ValueKey('also-in')),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: PasSpacing.page,
                    ),
                    child: PasCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final (i, product) in alsoIn.indexed) ...[
                            if (i > 0)
                              Divider(height: 1, color: colors.divider),
                            ProductRow(
                              key: ValueKey('also-in-${product.id}'),
                              product: product,
                              locations: tree,
                              onTap: () =>
                                  context.push('/product/${product.id}'),
                              onLongPress: () =>
                                  showProductMenu(context, ref, product),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: PasSpacing.generous),
                if (!ref.watch(viewOnlyProvider))
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: PasSpacing.page,
                    ),
                    child: MainButton.icon(
                      key: const ValueKey('add-to-remedy'),
                      icon: Icons.add,
                      label: 'Add',
                      onPressed: () => context.push(
                        '/add',
                        extra: AddRequest(
                          draft: isRemedy || products.isEmpty
                              ? ProductDraft(name: name)
                              : ProductDraft.copyOf(products.first),
                        ),
                      ),
                    ),
                  ),
                // Gone from the inventory for good: every product of it.
                // Combinations that hold it stay.
                if (!ref.watch(viewOnlyProvider) && products.isNotEmpty) ...[
                  const SizedBox(height: PasSpacing.generous),
                  Center(
                    child: TextButton(
                      key: const ValueKey('delete-remedy'),
                      style: TextButton.styleFrom(
                        foregroundColor: colors.destructiveAction,
                      ),
                      onPressed: () => _delete(context, ref, products),
                      child: Text(
                        products.length == 1
                            ? 'Delete product'
                            : 'Delete remedy',
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  /// "30C · 3", or "No potency".
  /// Deletes every product of this remedy, after asking, with Undo.
  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    List<Product> products,
  ) async {
    final n = products.length;
    final ok = await confirm(
      context,
      title: 'Delete $name?',
      message: n == 1
          ? 'Removes it and where it is, on all devices.'
          : 'Removes all $n of its products and where they are, on all '
                'devices. Combinations that contain it stay.',
      action: n == 1 ? 'Delete' : 'Delete $n',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final service = ref.read(inventoryServiceProvider);
    final messenger = ScaffoldMessenger.of(context);
    await service.deleteProducts(products.map((p) => p.id));
    if (context.mounted) context.pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text('Deleted $name'),
        behavior: SnackBarBehavior.floating,
        duration: messageDuration,
        persist: false,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => service.restoreProducts(products),
        ),
      ),
    );
  }

  static int _count(List<Product> products) =>
      products.fold(0, (sum, p) => sum + p.quantity);
}

/// A potency's heading on its remedy's page: the potency in the same badge
/// as the Products view, and how many when more than one.
class _PotencyHeading extends StatelessWidget {
  const _PotencyHeading({
    required this.potency,
    required this.count,
    this.combinations = 0,
    super.key,
  });

  final Potency potency;

  /// Bottles of the remedy itself at this potency.
  final int count;

  /// Combinations holding it at this potency.
  final int combinations;

  /// Only in combinations: "in a combination", "in 2 combinations".
  String get _inCombinations =>
      combinations == 1 ? 'in a combination' : 'in $combinations combinations';

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      PasSpacing.page,
      PasSpacing.generous,
      PasSpacing.page,
      PasSpacing.compact,
    ),
    child: Semantics(
      header: true,
      container: true,
      label: [
        potency.label,
        if (count > 1) productsLabel(count),
        if (count == 0) _inCombinations,
      ].join(', '),
      excludeSemantics: true,
      child: Row(
        children: [
          KindBadge(
            kind: ProductKind.single,
            potency: potency,
            large: true,
            inCombination: count == 0,
          ),
          if (count == 0) ...[
            const SizedBox(width: PasSpacing.compact),
            Text(
              _inCombinations,
              style: PasTypography.bodyLarge.copyWith(
                color: context.pasColors.conclusionText,
              ),
            ),
          ] else if (count > 1) ...[
            const SizedBox(width: PasSpacing.compact),
            Text(
              productsLabel(count),
              style: PasTypography.bodyLarge.copyWith(
                color: context.pasColors.conclusionText,
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
