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
    final alsoIn = [
      for (final p in all)
        if (p.kind == ProductKind.combination &&
            p.name != name &&
            p.ingredients.any((i) => i.name == name))
          p,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final group = RemedyGroup(name, products);
    final isRemedy = products.any((p) => p.kind == ProductKind.single);

    // Lowest potency first; products with none last, under no heading when
    // nothing here has a potency.
    final byPotency = <Potency?, List<Product>>{};
    for (final product in products) {
      byPotency.putIfAbsent(product.potency, () => []).add(product);
    }
    final keys = byPotency.keys.toList()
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
    final empty = loaded.hasValue && products.isEmpty && alsoIn.isEmpty;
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
      body: products.isEmpty && alsoIn.isEmpty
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
                  if (headed)
                    SectionLabel(
                      _heading(potency, byPotency[potency]!),
                      key: ValueKey('potency-${potency?.label ?? 'none'}'),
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
                              in byPotency[potency]!.indexed) ...[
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
              ],
            ),
    );
  }

  /// "30C · 3", or "No potency".
  static String _heading(Potency? potency, List<Product> products) {
    final count = products.fold(0, (sum, p) => sum + p.quantity);
    final label = potency?.label ?? 'No potency';
    return count > 1 ? '$label · $count' : label;
  }
}
