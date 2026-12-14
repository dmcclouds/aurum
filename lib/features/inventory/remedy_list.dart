import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/theme.dart';
import '../../domain/inventory_filter.dart';
import '../../domain/potency.dart';
import '../../domain/product.dart';

/// One card per remedy, with a chip for each potency held, lowest first,
/// coloured by level. Tapping a card opens the remedy's page.
class RemedyList extends StatelessWidget {
  const RemedyList({required this.products, this.header, super.key});

  final List<Product> products;

  /// Shown above the first card: the count line.
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final groups = groupByRemedy(products);
    final extra = header == null ? 0 : 1;
    return ListView.builder(
      key: const ValueKey('remedy-list'),
      padding: const EdgeInsets.only(bottom: PasSpacing.fabClearance),
      itemCount: groups.length + extra,
      itemBuilder: (context, index) {
        if (index < extra) return header!;
        final group = groups[index - extra];
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            PasSpacing.page,
            0,
            PasSpacing.page,
            PasSpacing.compact,
          ),
          child: RemedyCard(
            key: ValueKey('remedy-${group.name}'),
            group: group,
            onTap: () =>
                context.push('/remedy/${Uri.encodeComponent(group.name)}'),
          ),
        );
      },
    );
  }
}

class RemedyCard extends StatelessWidget {
  const RemedyCard({required this.group, required this.onTap, super.key});

  final RemedyGroup group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    // Potencies of single remedies only: a combination sharing this name
    // has its own ingredient potencies, which are not bottles of it.
    final singles = group.products
        .where((p) => p.kind == ProductKind.single)
        .toList();
    final pills = singles.isEmpty
        ? const <MapEntry<Potency, int>>[]
        : RemedyGroup(group.name, singles).potencyCounts.entries.toList();

    // Best level set at each potency: one full bottle beside an empty one
    // means that potency is in stock. A product with no level set may well
    // be fine, so it never lets Low or Empty colour the chip; with nothing
    // set the chip is plain.
    StockLevel? levelAt(Potency potency) {
      final here = singles.where((p) => p.potency == potency);
      final set = here.map((p) => p.level).nonNulls;
      if (set.isEmpty) return null;
      final best = set.reduce((a, b) => a.index < b.index ? a : b);
      final unset = here.any((p) => p.level == null);
      return unset && best.index >= StockLevel.low.index ? null : best;
    }

    // With no potency to show, say what it is instead: "Hyland's · Mother
    // tincture · 30 ml", or how many kinds when they differ.
    final details = {
      for (final p in group.products)
        if (p.detailLine.isNotEmpty) p.detailLine,
    };
    final summary = details.length == 1
        ? details.first
        : '${group.products.length} kinds';

    return PasCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  group.name,
                  style: PasTypography.bodyLarge.copyWith(
                    color: colors.evidenceText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '${group.quantity}',
                semanticsLabel: productsLabel(group.quantity),
                style: PasTypography.bodySmall.copyWith(
                  color: colors.conclusionText,
                ),
              ),
              Icon(Icons.chevron_right, color: colors.conclusionText),
            ],
          ),
          if (pills.isNotEmpty) ...[
            const SizedBox(height: PasSpacing.compact),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final MapEntry(key: potency, value: count) in pills)
                  PotencyPill(
                    label: potency.label,
                    count: count,
                    level: levelAt(potency),
                  ),
              ],
            ),
          ] else if (details.isNotEmpty) ...[
            const SizedBox(height: PasSpacing.tight),
            Text(
              summary,
              style: PasTypography.bodySmall.copyWith(
                color: colors.conclusionText,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// "1 product", "6 products": every bottle counts, quantity included.
String productsLabel(int count) => count == 1 ? '1 product' : '$count products';

class PotencyPill extends StatelessWidget {
  const PotencyPill({
    required this.label,
    required this.count,
    required this.level,
    super.key,
  });

  final String label;
  final int count;

  /// Null when no level is set: a plain chip.
  final StockLevel? level;

  @override
  Widget build(BuildContext context) {
    final aurum = context.aurum;
    final colors = context.pasColors;
    final level = this.level;
    final ink = level == null ? colors.evidenceText : aurum.level(level);
    return Semantics(
      label: [
        label,
        if (level != null) levelLabel(level),
        if (count > 1) '$count',
      ].join(', '),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: level == null
              ? colors.secondarySurface
              : aurum.levelTint(level),
          borderRadius: PasRadius.pillRadius,
          border: Border.all(
            color: level == null
                ? colors.divider
                : aurum.level(level).withValues(alpha: 0.5),
          ),
        ),
        child: Text(
          count > 1 ? '$label ×$count' : label,
          style: PasTypography.label.copyWith(
            color: ink,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
