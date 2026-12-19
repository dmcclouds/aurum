import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/guide.dart';
import '../../domain/inventory_filter.dart';
import '../../domain/product.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_check.dart';
import '../common/form_rows.dart';
import '../common/widgets.dart';
import '../guides/guide_widgets.dart';
import '../inventory/remedy_list.dart' show productsLabel;
import '../protocols/protocols_screen.dart';

/// Everything with one tag: products, protocols and guides together. Opened by
/// tapping a tag, wherever it is shown.
class TagScreen extends ConsumerWidget {
  const TagScreen({required this.tag, super.key});

  final String tag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final all = ref.watch(productsProvider).value ?? const <Product>[];
    final tree = ref.watch(locationTreeProvider);
    final protocolsOn = ref.watch(protocolsOnProvider).value ?? false;
    final products = all.where((p) => p.tags.contains(tag)).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final protocols = protocolsOn
        ? ((ref.watch(protocolsProvider).value ?? const <Protocol>[])
              .where((p) => p.tags.contains(tag))
              .toList()
            ..sort((a, b) => a.condition.compareTo(b.condition)))
        : const <Protocol>[];
    final guides = protocolsOn
        ? ((ref.watch(guidesProvider).value ?? const <Guide>[])
              .where((g) => g.tags.contains(tag))
              .toList()
            ..sort((a, b) => a.title.compareTo(b.title)))
        : const <Guide>[];

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(),
      body: ListView(
        key: const ValueKey('tag-screen'),
        padding: const EdgeInsets.only(bottom: PasSpacing.section),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tag,
                  style: PasTypography.display.copyWith(
                    color: colors.evidenceText,
                  ),
                ),
                const SizedBox(height: PasSpacing.tight),
                // Only what the tag has: no "0 products".
                Text(
                  [
                    if (products.isNotEmpty) productsLabel(products.length),
                    if (protocols.isNotEmpty)
                      protocols.length == 1
                          ? '1 protocol'
                          : '${protocols.length} protocols',
                    if (guides.isNotEmpty)
                      guides.length == 1
                          ? '1 guide'
                          : '${guides.length} guides',
                  ].join(' · '),
                  style: PasTypography.bodyLarge.copyWith(
                    color: colors.conclusionText,
                  ),
                ),
              ],
            ),
          ),
          if (guides.isNotEmpty)
            FormSection(
              title: 'Guides',
              rows: [for (final g in guides) GuideRow(guide: g)],
            ),
          if (protocols.isNotEmpty)
            FormSection(
              title: 'Protocols',
              rows: [
                // Led by the condition, as on guide cards: "Chest cold ·
                // Banerji".
                for (final protocol in protocols)
                  KeyedSubtree(
                    key: ValueKey('protocol-${protocol.id}'),
                    child: ProtocolRow(
                      protocol: protocol,
                      check: checkProtocol(protocol, all),
                      withCondition: true,
                      showTags: false,
                      showReference: toldApartByReference(
                        protocols,
                        favoriteTitle,
                      ).contains(protocol.id),
                    ),
                  ),
              ],
            ),
          if (products.isNotEmpty)
            FormSection(
              title: 'Products',
              trailing: TextButton(
                key: const ValueKey('tag-in-inventory'),
                onPressed: () {
                  ref
                      .read(inventoryViewProvider.notifier)
                      .applyFilter(InventoryFilter(tags: {tag}));
                  context.go('/inventory');
                },
                child: const Text('Show in Inventory'),
              ),
              rows: [
                for (final product in products)
                  ProductRow(
                    key: ValueKey('tag-product-${product.id}'),
                    product: product,
                    locations: tree,
                    onTap: () => context.push('/product/${product.id}'),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Opens what a tap on [tag] should show: the tag's page when protocols
/// share it, else Inventory with the tag as its filter, as before.
void openTag(BuildContext context, WidgetRef ref, String tag) {
  final protocolsOn = ref.read(protocolsOnProvider).value ?? false;
  final protocols = ref.read(protocolsProvider).value ?? const <Protocol>[];
  final guides = ref.read(guidesProvider).value ?? const <Guide>[];
  if (protocolsOn &&
      (protocols.any((p) => p.tags.contains(tag)) ||
          guides.any((g) => g.tags.contains(tag)))) {
    context.push('/tag/${Uri.encodeComponent(tag)}');
    return;
  }
  ref
      .read(inventoryViewProvider.notifier)
      .applyFilter(InventoryFilter(tags: {tag}));
  context.go('/inventory');
}
