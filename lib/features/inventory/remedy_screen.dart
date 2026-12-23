import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/inventory_filter.dart';
import '../../domain/potency.dart';
import '../../domain/product.dart';
import '../../domain/product_draft.dart';
import '../../domain/protocol_check.dart';
import '../common/split_layout.dart';
import '../common/widgets.dart';
import '../product/product_form_screen.dart';
import '../product/quick_actions.dart';
import '../protocols/in_protocols.dart';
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
      appBar: AppBar(
        automaticallyImplyLeading: showsBack(context),
        actions: [
          // Add another of it, its name filled in: + as on the Inventory
          // tab.
          if (!ref.watch(viewOnlyProvider) && !empty)
            IconButton(
              key: const ValueKey('add-to-remedy'),
              tooltip: 'Add $name',
              icon: const Icon(Icons.add),
              onPressed: () => context.push(
                '/add',
                extra: AddRequest(
                  draft: isRemedy || products.isEmpty
                      ? ProductDraft(name: name)
                      : ProductDraft.copyOf(products.first),
                ),
              ),
            ),
        ],
      ),
      body: products.isEmpty && combinations.isEmpty
          ? const Center(child: Text('No products'))
          : ListView(
              key: const ValueKey('remedy-screen'),
              padding: const EdgeInsets.only(bottom: PasSpacing.section),
              children: [
                PageHeaderCard(
                  key: const ValueKey('remedy-header'),
                  tile: const PageTile(
                    key: ValueKey('remedy-tile'),
                    tinted: true,
                  ),
                  title: name,
                  subtitle: switch (products.firstOrNull?.kind) {
                    ProductKind.single => 'Remedy',
                    ProductKind.combination => 'Combination',
                    ProductKind.other => null,
                    null => 'In combinations only',
                  },
                  stats: [
                    if (products.isNotEmpty)
                      (
                        '${group.quantity}',
                        group.quantity == 1 ? 'product' : 'products',
                      ),
                    if (byPotency.keys.nonNulls.length case final n when n > 0)
                      ('$n', n == 1 ? 'potency' : 'potencies'),
                    if (places > 0)
                      ('$places', places == 1 ? 'location' : 'locations'),
                    if (combinations.isNotEmpty)
                      (
                        '${combinations.length}',
                        combinations.length == 1
                            ? 'combination'
                            : 'combinations',
                      ),
                  ],
                ),
                // Each potency its own card: the potency on a gold band,
                // its bottles under it, then combinations holding it.
                for (final potency in keys) ...[
                  const SizedBox(height: PasSpacing.standard),
                  BandedCard(
                    outlined: potency != null && byPotency[potency] == null,
                    band: headed && potency != null
                        ? _PotencyHeading(
                            key: ValueKey('potency-${potency.label}'),
                            potency: potency,
                            count: _count(byPotency[potency] ?? const []),
                            held: byPotency[potency]?.isNotEmpty ?? false,
                            combinations: comboBy[potency]?.length ?? 0,
                          )
                        : _BandText(
                            headed
                                ? 'No potency'
                                : productsLabel(group.quantity),
                            key: headed ? const ValueKey('potency-none') : null,
                          ),
                    children: [
                      for (final product
                          in byPotency[potency] ?? const <Product>[])
                        ProductRow(
                          key: ValueKey('product-${product.id}'),
                          product: product,
                          locations: tree,
                          underRemedy: true,
                          onTap: () => context.push('/product/${product.id}'),
                          onLongPress: () =>
                              showProductMenu(context, ref, product),
                        ),
                      // Combinations holding it at this potency, after its
                      // own bottles, with their COMBO badge.
                      for (final product
                          in comboBy[potency] ?? const <Product>[])
                        ProductRow(
                          key: ValueKey('also-in-${product.id}'),
                          product: product,
                          locations: tree,
                          onTap: () => context.push('/product/${product.id}'),
                          onLongPress: () =>
                              showProductMenu(context, ref, product),
                        ),
                    ],
                  ),
                ],
                if (alsoIn.isNotEmpty) ...[
                  const SizedBox(height: PasSpacing.standard),
                  BandedCard(
                    outlined: true,
                    band: const _BandText('Also in', key: ValueKey('also-in')),
                    children: [
                      for (final product in alsoIn)
                        ProductRow(
                          key: ValueKey('also-in-${product.id}'),
                          product: product,
                          locations: tree,
                          onTap: () => context.push('/product/${product.id}'),
                          onLongPress: () =>
                              showProductMenu(context, ref, product),
                        ),
                    ],
                  ),
                ],
                // Every protocol with this remedy, at any potency, each
                // showing the potencies it gives. Single remedies only.
                if (isRemedy && (ref.watch(protocolsOnProvider).value ?? false))
                  if (protocolsWithRemedy(
                        name,
                        ref.watch(protocolsProvider).value ?? const [],
                      )
                      case final uses when uses.isNotEmpty)
                    InProtocols(
                      key: const ValueKey('remedy-in-protocols'),
                      rows: [
                        for (final use in uses)
                          (protocol: use.protocol, subtitle: use.potencies),
                      ],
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
    this.held = false,
    this.combinations = 0,
    super.key,
  });

  final Potency potency;

  /// Bottles of the remedy itself at this potency.
  final int count;

  /// Whether the user has products of it at this potency, even all out.
  final bool held;

  /// Combinations holding it at this potency.
  final int combinations;

  /// Its own products, every one out.
  bool get _out => held && count == 0;

  /// "in a combination", "in 2 combinations"; none when 0.
  String? get _inCombinations => switch (combinations) {
    0 => null,
    1 => 'in a combination',
    final n => 'in $n combinations',
  };

  /// "2 products", "Out", "Out · in a combination", "in 2 combinations".
  String get _text => count > 0
      ? productsLabel(count)
      : _out
      ? ['Out', ?_inCombinations].join(' · ')
      : _inCombinations ?? '';

  @override
  Widget build(BuildContext context) {
    final ink = context.pasColors.primaryAction;
    final style = PasTypography.bodyLarge.copyWith(
      color: ink,
      fontWeight: FontWeight.w700,
    );
    return Semantics(
      header: true,
      container: true,
      label: [potency.label, _text].where((t) => t.isNotEmpty).join(', '),
      excludeSemantics: true,
      child: Row(
        children: [
          KindBadge(
            kind: ProductKind.single,
            potency: potency,
            large: true,
            solid: true,
            inCombination: count == 0 && !_out,
          ),
          const SizedBox(width: PasSpacing.compact),
          // Out as the Remedies list marks it: a red dot.
          if (_out) ...[
            Container(
              key: const ValueKey('potency-out-dot'),
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: context.aurum.empty,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Expanded(child: Text(_text, style: style)),
        ],
      ),
    );
  }
}

/// A band's heading in words: "No potency", "Also in".
class _BandText extends StatelessWidget {
  const _BandText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 32),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          style: PasTypography.bodyLarge.copyWith(
            color: context.pasColors.primaryAction,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
  );
}
