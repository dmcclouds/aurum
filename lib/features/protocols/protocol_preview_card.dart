import 'package:flutter/material.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/theme.dart';
import '../../domain/product.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_check.dart';
import 'protocol_widgets.dart';
import 'protocols_screen.dart';
import 'step_cards.dart';

/// A protocol as a card of its own, in a protocol's plum: its name or
/// source, its shape, its first remedies with whether you have each, and
/// what else it holds. Where a guide leads, and in the guide's editor.
class ProtocolPreviewCard extends StatelessWidget {
  const ProtocolPreviewCard({
    required this.protocol,
    required this.products,
    this.onTap,
    this.selected,
    this.openLabel = 'Open protocol',
    super.key,
  });

  final Protocol protocol;
  final List<Product> products;
  final VoidCallback? onTap;

  /// Non-null while choosing: ticked or not.
  final bool? selected;

  /// The footer's words; null for no footer.
  final String? openLabel;

  /// Remedies shown before "+N more".
  static const shown = 4;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final aurum = context.aurum;
    final line = protocol.lines.isEmpty ? null : protocol.lines.first;
    final first = line == null || line.steps.isEmpty ? null : line.steps.first;
    final remedies = line == null
        ? const <StepRemedy>[]
        : line.isWritten
        ? line.remedies
        : first?.remedies ?? const <StepRemedy>[];
    // What else the first line holds: "If loose cough · Later after 3 days".
    final more = [
      if (line != null && !line.isWritten)
        for (final step in line.steps.skip(1))
          step.onlyIf != null
              ? 'If ${step.onlyIf}'
              : ['Later', ?step.after?.toLowerCase()].join(' '),
    ];
    final shape = [
      protocolShape(protocol),
      if (protocol.lines.length > 1) '1st line shown',
    ].join(' · ');
    final picking = selected != null;
    return Semantics(
      container: true,
      button: onTap != null,
      selected: selected,
      label: [
        protocolTitle(protocol),
        shape,
        for (final r in remedies.take(shown))
          '${r.label}, ${holdingLook(context, checkRemedy(r, products).holding).state}',
        if (selected case final s?) s ? 'chosen' : 'not chosen',
      ].join(', '),
      child: Material(
        color: colors.primarySurface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: aurum.protocolsTint,
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: aurum.protocols,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(
                        Icons.menu_book_outlined,
                        size: 18,
                        color: aurum.onAccent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ExcludeSemantics(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              protocolTitle(protocol),
                              style: PasTypography.bodyLarge.copyWith(
                                color: aurum.protocols,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              shape,
                              style: PasTypography.bodySmall.copyWith(
                                color: aurum.protocols,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (picking)
                      Icon(
                        selected! ? Icons.check_circle : Icons.circle_outlined,
                        key: ValueKey('pick-mark-${protocol.id}'),
                        color: selected!
                            ? colors.primaryAction
                            : colors.conclusionText,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              for (final remedy in remedies.take(shown))
                _MiniRow(check: checkRemedy(remedy, products)),
              if (remedies.length > shown || more.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
                  child: Text(
                    [
                      if (remedies.length > shown)
                        '+${remedies.length - shown} more',
                      ...more,
                    ].join(' · '),
                    style: PasTypography.bodySmall.copyWith(
                      color: colors.conclusionText,
                    ),
                  ),
                )
              else
                const SizedBox(height: 4),
              if (openLabel case final label? when !picking)
                Container(
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: colors.divider)),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: PasTypography.bodyStandard.copyWith(
                            color: aurum.protocols,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(Icons.chevron_right, color: aurum.protocols),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A remedy in a preview: badge, name, mark.
class _MiniRow extends StatelessWidget {
  const _MiniRow({required this.check});

  final RemedyCheck check;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final aurum = context.aurum;
    final ink = switch (check.holding) {
      Holding.onHand => aurum.held,
      Holding.otherPotency => aurum.other,
      _ => colors.conclusionText,
    };
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        child: Row(
          children: [
            RemedyPotencyBadge(check.remedy, small: true),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                check.remedy.name ?? check.remedy.writtenName,
                style: PasTypography.bodyLarge.copyWith(
                  color: colors.evidenceText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            HoldingMark(holding: check.holding, ink: ink),
          ],
        ),
      ),
    );
  }
}
