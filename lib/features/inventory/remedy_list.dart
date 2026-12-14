import 'package:collection/collection.dart';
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
    // be fine, so it never lets Low or Empty mark the chip; with nothing
    // set the chip is plain gold.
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
    // A combination says so, with how many remedies are in it.
    final combination = group.products.firstWhereOrNull(
      (p) => p.kind == ProductKind.combination,
    );
    final remedyCount = combination?.ingredients.map((i) => i.name).toSet();
    final summary = combination != null
        ? [
            'Combination',
            if (remedyCount!.isNotEmpty)
              remedyCount.length == 1
                  ? '1 remedy'
                  : '${remedyCount.length} remedies',
            ?combination.maker,
          ].join(' · ')
        : details.length == 1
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
                    potency: potency,
                    count: count,
                    level: levelAt(potency),
                  ),
              ],
            ),
          ] else if (details.isNotEmpty || combination != null) ...[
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
    required this.potency,
    required this.count,
    required this.level,
    super.key,
  });

  /// Its colour comes from the potency's band: Ø, X, low C, 30C, 200C,
  /// M and higher, LM.
  final Potency potency;
  final int count;

  /// The potency's stock level, when one is known. Only Low and Empty
  /// show, as a small dot: a chip is the potency, and only stock that
  /// needs attention adds anything to it.
  final StockLevel? level;

  @override
  Widget build(BuildContext context) {
    final aurum = context.aurum;
    final level = this.level;
    final warn = level == StockLevel.low || level == StockLevel.empty
        ? level
        : null;
    // Mother tincture is written Ø, as in the materia medica.
    final label = potency.label;
    final isTincture = potency.scale == PotencyScale.motherTincture;
    final shown = isTincture ? 'Ø' : label;
    final ink = aurum.bandInk(potency.band);
    final tint = aurum.bandTint(potency.band);
    return Semantics(
      label: [
        if (isTincture) 'Mother tincture' else label,
        if (warn != null) levelLabel(warn),
        if (count > 1) '$count',
      ].join(', '),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: tint,
          borderRadius: PasRadius.pillRadius,
          border: Border.all(color: ink.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (warn != null) ...[
              Container(
                key: ValueKey('pill-dot-${warn.name}'),
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: aurum.level(warn),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
            ],
            Text(
              count > 1 ? '$shown ×$count' : shown,
              style: PasTypography.label.copyWith(
                color: ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
