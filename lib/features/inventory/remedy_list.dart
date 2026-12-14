import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/theme.dart';
import '../../domain/inventory_filter.dart';
import '../../domain/location.dart';
import '../../domain/potency.dart';
import '../../domain/product.dart';
import '../../domain/product_draft.dart';
import '../common/widgets.dart';
import '../product/product_form_screen.dart';

/// One card per remedy, with every potency held in a single row, lowest
/// first, coloured by level. Steps of the common ladder not held show as
/// hollow outlines, so gaps are visible at a glance; tapping one adds it.
class PotencyView extends StatelessWidget {
  const PotencyView({
    required this.products,
    required this.locations,
    required this.now,
    super.key,
  });

  final List<Product> products;
  final LocationTree locations;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final groups = groupByRemedy(products);
    return ListView.builder(
      key: const ValueKey('potency-list'),
      padding: const EdgeInsets.fromLTRB(
        PasSpacing.page,
        PasSpacing.compact,
        PasSpacing.page,
        PasSpacing.fabClearance,
      ),
      itemCount: groups.length,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.only(bottom: PasSpacing.compact),
        child: _RemedyCard(
          group: groups[index],
          locations: locations,
          now: now,
        ),
      ),
    );
  }
}

class _RemedyCard extends StatefulWidget {
  const _RemedyCard({
    required this.group,
    required this.locations,
    required this.now,
  });

  final RemedyGroup group;
  final LocationTree locations;
  final DateTime now;

  @override
  State<_RemedyCard> createState() => _RemedyCardState();
}

class _RemedyCardState extends State<_RemedyCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final group = widget.group;
    final singles = group.products
        .where((p) => p.kind == ProductKind.single)
        .toList();
    final isRemedy = singles.isNotEmpty;
    // Potencies of single remedies only: a combination that shares this
    // name has its own ingredient potencies, which are not bottles of this
    // remedy at that potency.
    final singlesGroup = RemedyGroup(group.name, singles);
    final held = singlesGroup.potencyCounts;
    final gaps = isRemedy
        ? singlesGroup.missingLadderSteps()
        : const <Potency>[];

    // Best level held at each potency: one full bottle beside an empty one
    // means that potency is in stock.
    StockLevel levelAt(Potency potency) => singles
        .where((p) => p.potency == potency)
        .map((p) => p.level)
        .reduce((a, b) => a.index < b.index ? a : b);

    final pills = <(Potency, bool)>[
      for (final potency in held.keys) (potency, true),
      for (final potency in gaps) (potency, false),
    ]..sort((a, b) => a.$1.dilutionExponent.compareTo(b.$1.dilutionExponent));

    return PasCard(
      padding: EdgeInsets.zero,
      onTap: () => setState(() => _open = !_open),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(PasSpacing.comfortable),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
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
                      '${group.products.length}',
                      style: PasTypography.bodySmall.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                    Icon(
                      _open ? Icons.expand_less : Icons.expand_more,
                      color: colors.conclusionText,
                    ),
                  ],
                ),
                if (isRemedy && pills.isNotEmpty) ...[
                  const SizedBox(height: PasSpacing.compact),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final (potency, isHeld) in pills)
                        isHeld
                            ? _PotencyPill(
                                label: potency.label,
                                count: held[potency]!,
                                level: levelAt(potency),
                              )
                            : _GapPill(
                                label: potency.label,
                                onTap: () => context.push(
                                  '/add',
                                  extra: AddRequest(
                                    draft: ProductDraft(
                                      name: group.name,
                                      potency: potency,
                                    ),
                                  ),
                                ),
                              ),
                    ],
                  ),
                ] else if (!isRemedy) ...[
                  const SizedBox(height: PasSpacing.tight),
                  Text(
                    group.products.first.detailLine,
                    style: PasTypography.bodySmall.copyWith(
                      color: colors.conclusionText,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (_open)
            for (final product in group.products) ...[
              Divider(height: 1, color: colors.divider),
              ProductRow(
                product: product,
                locations: widget.locations,
                now: widget.now,
                onTap: () => context.push('/product/${product.id}'),
              ),
            ],
        ],
      ),
    );
  }
}

class _PotencyPill extends StatelessWidget {
  const _PotencyPill({
    required this.label,
    required this.count,
    required this.level,
  });

  final String label;
  final int count;
  final StockLevel level;

  @override
  Widget build(BuildContext context) {
    final aurum = context.aurum;
    return Semantics(
      label: '$label, ${levelLabel(level)}${count > 1 ? ', $count' : ''}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: aurum.levelTint(level),
          borderRadius: PasRadius.pillRadius,
          border: Border.all(color: aurum.level(level).withValues(alpha: 0.5)),
        ),
        child: Text(
          count > 1 ? '$label ×$count' : label,
          style: PasTypography.label.copyWith(
            color: aurum.level(level),
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _GapPill extends StatelessWidget {
  const _GapPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Semantics(
      button: true,
      label: '$label, not held. Add it',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: PasRadius.pillRadius,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: PasRadius.pillRadius,
            border: Border.all(color: colors.divider, width: 1.2),
          ),
          child: Text(
            label,
            style: PasTypography.label.copyWith(color: colors.conclusionText),
          ),
        ),
      ),
    );
  }
}
