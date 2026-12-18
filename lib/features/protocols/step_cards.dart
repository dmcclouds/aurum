import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/product.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_check.dart';
import 'protocol_widgets.dart';

/// A line's steps on the protocol page, each a card of its own: Remedies
/// with a plum header, each If amber, each Later slate. A remedy is a full
/// row: its potency, its name, where it is or that it is missing, and a
/// mark. How often goes in the header when it is one for all, under each
/// remedy when each has its own.
class StepCards extends StatelessWidget {
  const StepCards({
    required this.line,
    required this.checkOf,
    required this.onTapRemedy,
    required this.onToBuy,
    super.key,
  });

  final ProtocolLine line;
  final RemedyCheck Function(StepRemedy) checkOf;
  final void Function(RemedyCheck) onTapRemedy;

  /// Whether the remedy is on the To Buy list already.
  final bool Function(StepRemedy) onToBuy;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (s, step) in line.steps.indexed)
          Padding(
            padding: EdgeInsets.only(top: s == 0 ? 0 : PasSpacing.standard),
            child: _StepCard(
              key: ValueKey('step-card-$s'),
              step: step,
              kind: step.onlyIf != null
                  ? _Kind.ifThen
                  : s == 0
                  ? _Kind.main
                  : _Kind.later,
              checkOf: checkOf,
              onTapRemedy: onTapRemedy,
              onToBuy: onToBuy,
            ),
          ),
        if (line.note case final note?)
          Container(
            key: const ValueKey('line-instructions'),
            margin: const EdgeInsets.only(top: PasSpacing.standard),
            padding: const EdgeInsets.all(PasSpacing.standard),
            decoration: BoxDecoration(
              color: colors.systemTint,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.sticky_note_2_outlined,
                  size: 18,
                  color: colors.primaryAction,
                ),
                const SizedBox(width: PasSpacing.compact),
                Expanded(
                  child: Text(
                    note,
                    style: PasTypography.bodyStandard.copyWith(
                      color: colors.evidenceText,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

enum _Kind { main, ifThen, later }

class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.step,
    required this.kind,
    required this.checkOf,
    required this.onTapRemedy,
    required this.onToBuy,
    super.key,
  });

  final ProtocolStep step;
  final _Kind kind;
  final RemedyCheck Function(StepRemedy) checkOf;
  final void Function(RemedyCheck) onTapRemedy;
  final bool Function(StepRemedy) onToBuy;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final aurum = context.aurum;
    final (Color tint, Color ink, Color? rail, String title) = switch (kind) {
      _Kind.main => (aurum.protocolsTint, aurum.protocols, null, 'Remedies'),
      _Kind.ifThen => (
        aurum.otherTint,
        aurum.other,
        aurum.other,
        step.onlyIf!.isEmpty ? 'If' : 'If ${step.onlyIf}',
      ),
      _Kind.later => (
        aurum.halfTint,
        aurum.half,
        aurum.half,
        step.after == null ? 'Later' : 'Later · ${step.after}',
      ),
    };
    final each = step.hasOwnFrequencies && step.remedies.length > 1;
    final forAll = each ? '' : (step.frequency ?? '');
    final header = Container(
      color: tint,
      padding: const EdgeInsets.symmetric(
        horizontal: PasSpacing.standard,
        vertical: 10,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (kind != _Kind.main) ...[
            Icon(
              kind == _Kind.ifThen
                  ? Icons.subdirectory_arrow_right
                  : Icons.arrow_forward,
              size: 18,
              color: ink,
            ),
            const SizedBox(width: 6),
          ],
          Expanded(
            flex: 3,
            child: Semantics(
              header: true,
              child: Text(
                title,
                key: const ValueKey('step-title'),
                style: PasTypography.bodyLarge.copyWith(
                  color: ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          if (forAll.isNotEmpty) ...[
            const SizedBox(width: PasSpacing.compact),
            Flexible(
              flex: 2,
              child: Row(
                key: const ValueKey('step-frequency'),
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Icon(Icons.schedule, size: 15, color: ink),
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      forAll,
                      textAlign: TextAlign.end,
                      style: PasTypography.bodySmall.copyWith(
                        color: ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.primarySurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (rail != null) Container(width: 5, color: rail),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  for (final (i, remedy) in step.remedies.indexed) ...[
                    if (i > 0) _Join(step.taken),
                    if (remedy.isMix)
                      _Mix(
                        key: ValueKey('mix-$i'),
                        rail: ink,
                        children: [
                          for (final (p, part) in remedy.parts.indexed) ...[
                            if (p > 0) const _Join(Taken.mixed),
                            StepRemedyLine(
                              key: ValueKey('remedy-line-${part.key}'),
                              check: checkOf(part),
                              // The mix's How often, under its first.
                              frequency: each && p == 0
                                  ? step.frequencyOf(remedy)
                                  : null,
                              frequencyKey: ValueKey('frequency-of-$i'),
                              onToBuy: onToBuy(part),
                              onTap: () => onTapRemedy(checkOf(part)),
                            ),
                          ],
                        ],
                      )
                    else
                      StepRemedyLine(
                        key: ValueKey('remedy-line-${remedy.key}'),
                        check: checkOf(remedy),
                        frequency: each ? step.frequencyOf(remedy) : null,
                        frequencyKey: ValueKey('frequency-of-$i'),
                        onToBuy: onToBuy(remedy),
                        onTap: () => onTapRemedy(checkOf(remedy)),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Remedies mixed in one dose, inside a step: set in, with a rail, so the
/// step's own AND, ALTERNATE or OR reads as joining the whole mix.
class _Mix extends StatelessWidget {
  const _Mix({required this.rail, required this.children, super.key});

  final Color rail;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(PasSpacing.standard, 4, 0, 4),
    child: Container(
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: rail.withValues(alpha: 0.5), width: 3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

/// Between two remedies: a rule with "AND", "ALTERNATE", "MIXED" or "OR".
class _Join extends StatelessWidget {
  const _Join(this.taken);

  final Taken taken;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final word = switch (taken) {
      Taken.together || Taken.unstated => 'and',
      Taken.mixed => 'mixed',
      Taken.alternately => 'alternate',
      Taken.either => 'or',
    };
    Widget rule() => Expanded(child: Divider(height: 1, color: colors.divider));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: PasSpacing.standard),
      child: Row(
        children: [
          rule(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              word.toUpperCase(),
              key: ValueKey('join-$word'),
              semanticsLabel: word,
              style: PasTypography.caption.copyWith(
                color: colors.conclusionText,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
          ),
          rule(),
        ],
      ),
    );
  }
}

/// One remedy as a full row: potency badge, name, its state, a mark.
class StepRemedyLine extends ConsumerWidget {
  const StepRemedyLine({
    required this.check,
    required this.onTap,
    required this.onToBuy,
    required this.frequencyKey,
    this.frequency,
    super.key,
  });

  final RemedyCheck check;
  final VoidCallback onTap;
  final bool onToBuy;
  final String? frequency;
  final Key frequencyKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final aurum = context.aurum;
    final look = holdingLook(context, check.holding);
    final remedy = check.remedy;
    final tree = ref.watch(locationTreeProvider);
    // Where it is: the bottles that satisfy it, or for another potency the
    // ones you have.
    final where = switch (check.holding) {
      Holding.onHand => whereShort(tree, check.products),
      Holding.otherPotency => whereShort(tree, [
        for (final p in ref.watch(productsProvider).value ?? const <Product>[])
          if (p.kind == ProductKind.single &&
              !p.isOut &&
              remedy.name != null &&
              p.name.toLowerCase() == remedy.name!.toLowerCase())
            p,
      ]),
      _ => null,
    };
    final (String? lead, bool pin) = switch (check.holding) {
      Holding.onHand => (where == null ? 'In your inventory' : null, true),
      Holding.otherPotency => (
        'Have ${check.held.map((p) => p.label).join(', ')}',
        true,
      ),
      Holding.notOnHand => (onToBuy ? 'Missing · On To Buy' : 'Missing', false),
      Holding.unclear => ('Tap to choose which remedy', false),
    };
    final ink = switch (check.holding) {
      Holding.onHand => aurum.held,
      Holding.otherPotency => aurum.other,
      _ => colors.conclusionText,
    };
    final statusStyle = PasTypography.bodySmall.copyWith(color: ink);
    return Semantics(
      container: true,
      button: true,
      label: [remedy.label, look.state, ?lead, ?where, ?frequency].join(', '),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: PasSpacing.standard,
            vertical: 11,
          ),
          child: Row(
            children: [
              RemedyPotencyBadge(remedy),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      remedy.name ?? remedy.writtenName,
                      style: PasTypography.bodyLarge.copyWith(
                        color: colors.evidenceText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(
                        children: [
                          if (pin && where != null && lead == null) ...[
                            Icon(Icons.place_outlined, size: 14, color: ink),
                            const SizedBox(width: 3),
                          ],
                          Flexible(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  if (lead != null) TextSpan(text: lead),
                                  if (pin && where != null && lead != null) ...[
                                    const TextSpan(text: ' · '),
                                    WidgetSpan(
                                      alignment: PlaceholderAlignment.middle,
                                      child: Icon(
                                        Icons.place_outlined,
                                        size: 14,
                                        color: ink,
                                      ),
                                    ),
                                    TextSpan(text: where),
                                  ] else if (where != null && lead == null)
                                    TextSpan(text: where),
                                ],
                              ),
                              key: const ValueKey('remedy-status'),
                              style: statusStyle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (frequency != null)
                      Padding(
                        key: frequencyKey,
                        padding: const EdgeInsets.only(top: 2),
                        child: Row(
                          children: [
                            Icon(
                              Icons.schedule,
                              size: 14,
                              color: colors.conclusionText,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                frequency!,
                                style: PasTypography.bodySmall.copyWith(
                                  color: colors.conclusionText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: PasSpacing.compact),
              HoldingMark(holding: check.holding, ink: ink),
            ],
          ),
        ),
      ),
    );
  }
}

/// The mark at the end of a remedy's row: ✓ have it, ⇄ another potency,
/// + missing (dashed), ? to choose. A symbol as well as colour.
class HoldingMark extends StatelessWidget {
  const HoldingMark({required this.holding, required this.ink, super.key});

  final Holding holding;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final aurum = context.aurum;
    final colors = context.pasColors;
    final (IconData icon, Color? fill) = switch (holding) {
      Holding.onHand => (Icons.check, aurum.heldTint),
      Holding.otherPotency => (Icons.swap_horiz, aurum.otherTint),
      Holding.notOnHand => (Icons.add, null),
      Holding.unclear => (Icons.help_outline, null),
    };
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: fill == null
            ? Border.all(color: colors.conclusionText, width: 1.5)
            : null,
      ),
      child: Icon(icon, size: 16, color: ink),
    );
  }
}

/// A protocol remedy's potency in the grey badge: "30C", "?" while one is
/// to confirm, "Any" when it names none.
class RemedyPotencyBadge extends StatelessWidget {
  const RemedyPotencyBadge(this.remedy, {this.small = false, super.key});

  final StepRemedy remedy;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final aurum = context.aurum;
    final potency = remedy.potencyToConfirm ? '?' : remedy.potencyText;
    return Container(
      width: small ? 50 : 56,
      height: small ? 28 : 32,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: aurum.potencyTint,
        borderRadius: BorderRadius.circular(8),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          potency ?? 'Any',
          maxLines: 1,
          style: PasTypography.label.copyWith(
            color: aurum.potencyInk,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
