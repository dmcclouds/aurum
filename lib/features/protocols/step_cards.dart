import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/product.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_check.dart';
import '../../domain/shorthand.dart';
import '../common/widgets.dart';
import 'protocol_widgets.dart';

/// A line's steps on the protocol page, each a card with an edge of its
/// colour: the line's own remedies first, plum, with no heading, then each If and each Later under a
/// band of its colour (amber, blue) with a matching edge, so each is told
/// apart at a glance. How often, when one is for all, is bold at the right
/// of the band, or at the top right of the first card. A remedy is a full
/// row: its potency, its name, where it is or that it is missing, and a
/// mark; its own How often under it when each has its own. Between
/// remedies, how they are taken, in bold capitals; a group is a box of its
/// own, saying how it is taken.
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
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // The line's note first, as it says how the line is used: when to
      // move on.
      if (line.note case final note?)
        Padding(
          key: const ValueKey('line-instructions'),
          padding: const EdgeInsets.only(bottom: PasSpacing.standard),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.arrow_forward,
                  size: 18,
                  color: context.pasColors.primaryAction,
                ),
              ),
              const SizedBox(width: PasSpacing.compact),
              Expanded(
                child: Text(
                  note,
                  style: PasTypography.bodyStandard.copyWith(
                    color: context.pasColors.evidenceText,
                  ),
                ),
              ),
            ],
          ),
        ),
      for (final (s, step) in line.steps.indexed)
        Padding(
          padding: EdgeInsets.only(top: s == 0 ? 0 : PasSpacing.standard),
          child: _StepCard(
            key: ValueKey('step-card-$s'),
            step: step,
            kind: StepKind.of(step, s),
            checkOf: checkOf,
            onTapRemedy: onTapRemedy,
            onToBuy: onToBuy,
          ),
        ),
    ],
  );
}

/// What a step is: the line's own remedies, an If or a Later.
enum StepKind {
  take,
  ifThen,
  later;

  static StepKind of(ProtocolStep step, int index) => step.onlyIf != null
      ? StepKind.ifThen
      : index == 0 && step.after == null
      ? StepKind.take
      : StepKind.later;

  /// Its ink and band: plum for the remedies, amber for If, blue for Later.
  (Color ink, Color tint) colors(BuildContext context) {
    final aurum = context.aurum;
    return switch (this) {
      StepKind.take => (aurum.protocols, aurum.protocolsTint),
      StepKind.ifThen => (aurum.other, aurum.otherTint),
      StepKind.later => (aurum.half, aurum.halfTint),
    };
  }

  IconData get icon => switch (this) {
    StepKind.take => Icons.medication_outlined,
    StepKind.ifThen => Icons.subdirectory_arrow_right,
    StepKind.later => Icons.arrow_forward,
  };
}

/// A card with an edge of [rail]'s colour down its left, when given.
class RailCard extends StatelessWidget {
  const RailCard({required this.child, this.rail, super.key});

  final Widget child;
  final Color? rail;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: context.pasColors.primarySurface,
      borderRadius: BorderRadius.circular(16),
    ),
    child: rail == null
        ? child
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 4, color: rail),
                Expanded(child: child),
              ],
            ),
          ),
  );
}

/// How often for all of a step: a clock and the user's words, bold, in
/// the step's colour.
class StepFrequency extends StatelessWidget {
  const StepFrequency(this.text, {required this.ink, super.key});

  final String text;
  final Color ink;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'How often: $text',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Icon(Icons.schedule, size: 16, color: ink),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            textAlign: TextAlign.end,
            style: PasTypography.bodyStandard.copyWith(
              color: ink,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}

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
  final StepKind kind;
  final RemedyCheck Function(StepRemedy) checkOf;
  final void Function(RemedyCheck) onTapRemedy;
  final bool Function(StepRemedy) onToBuy;

  @override
  Widget build(BuildContext context) {
    final (ink, tint) = kind.colors(context);
    final each = step.hasOwnFrequencies && step.remedies.length > 1;
    final forAll = each ? null : step.frequency;
    // Long words read better as a line of their own than squeezed beside
    // the heading.
    final long = forAll != null && isLongFrequency(forAll);
    final frequency = forAll == null || long
        ? null
        : StepFrequency(
            forAll,
            ink: ink,
            key: const ValueKey('step-frequency'),
          );
    final Widget header;
    if (kind == StepKind.take) {
      // No heading: the line's remedies simply come first. Read out as
      // "Remedies"; How often at the top right.
      header = Semantics(
        key: const ValueKey('step-title'),
        header: true,
        label: 'Remedies',
        child: frequency == null
            ? const SizedBox(height: 4)
            : Padding(
                padding: const EdgeInsets.fromLTRB(
                  PasSpacing.standard,
                  10,
                  PasSpacing.standard,
                  0,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: frequency,
                ),
              ),
      );
    } else {
      final when = kind == StepKind.ifThen
          ? (step.onlyIf!.isEmpty ? null : step.onlyIf)
          : step.after;
      final shown = kind == StepKind.ifThen
          ? ['If', ?when].join(' ')
          : ['Later', ?when].join(' · ');
      header = Container(
        color: tint,
        padding: const EdgeInsets.symmetric(
          horizontal: PasSpacing.standard,
          vertical: 10,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(kind.icon, size: 18, color: ink),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 3,
              child: Semantics(
                key: const ValueKey('step-title'),
                header: true,
                // "Later, after 3 days", read out without the dot.
                label: kind == StepKind.ifThen
                    ? shown
                    : ['Later', ?when].join(', '),
                excludeSemantics: true,
                child: Text(
                  shown,
                  style: PasTypography.bodyLarge.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            if (frequency != null) ...[
              const SizedBox(width: PasSpacing.compact),
              Flexible(
                flex: 2,
                child: Align(
                  alignment: AlignmentDirectional.topEnd,
                  child: frequency,
                ),
              ),
            ],
          ],
        ),
      );
    }
    final longLine = !long
        ? null
        : Padding(
            key: const ValueKey('step-frequency-long'),
            padding: EdgeInsets.fromLTRB(
              PasSpacing.standard,
              kind == StepKind.take ? 8 : 10,
              PasSpacing.standard,
              0,
            ),
            child: Semantics(
              label: 'How often: $forAll',
              excludeSemantics: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Icon(Icons.schedule, size: 16, color: ink),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      forAll,
                      style: PasTypography.bodyStandard.copyWith(
                        color: ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
    Widget line(StepRemedy r, int i) => StepRemedyLine(
      key: ValueKey('remedy-line-${r.key}'),
      check: checkOf(r),
      frequency: each ? step.frequencyOf(r) : null,
      frequencyKey: ValueKey('frequency-of-$i'),
      onToBuy: onToBuy(r),
      onTap: () => onTapRemedy(checkOf(r)),
    );
    // Every card has an edge of its colour: plum for the line's own
    // remedies, the anchor of the line.
    return RailCard(
      rail: ink,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            ?longLine,
            for (final (i, remedy) in step.remedies.indexed) ...[
              if (i > 0) JoinRule(step.taken, explain: true),
              if (remedy.isGroup)
                GroupBox(
                  key: ValueKey('group-$i'),
                  taken: remedy.groupTaken,
                  count: remedy.parts.length,
                  // The group's How often, in its heading; or each of its
                  // remedies' own, under it.
                  frequency: each && !remedy.partsTimed
                      ? step.frequencyOf(remedy)
                      : null,
                  frequencyKey: ValueKey('frequency-of-$i'),
                  children: [
                    for (final (p, part) in remedy.parts.indexed) ...[
                      if (p > 0)
                        JoinRule(
                          remedy.groupTaken,
                          inGroup: true,
                          explain: true,
                        ),
                      if (part.isGroup)
                        // A mix as one of the group: its own small box,
                        // one dose of its remedies together.
                        GroupBox(
                          key: ValueKey('group-$i-$p'),
                          taken: part.groupTaken,
                          count: part.parts.length,
                          nested: true,
                          frequency: remedy.partsTimed
                              ? step.frequencyOfPart(remedy, part)
                              : null,
                          frequencyKey: ValueKey('frequency-of-$i-$p'),
                          children: [
                            for (final (m, mixed) in part.parts.indexed) ...[
                              if (m > 0)
                                JoinRule(
                                  part.groupTaken,
                                  inGroup: true,
                                  explain: true,
                                ),
                              StepRemedyLine(
                                key: ValueKey('remedy-line-${mixed.key}'),
                                check: checkOf(mixed),
                                frequencyKey: ValueKey('frequency-of-$i-$p-$m'),
                                onToBuy: onToBuy(mixed),
                                onTap: () => onTapRemedy(checkOf(mixed)),
                              ),
                            ],
                          ],
                        )
                      else
                        StepRemedyLine(
                          key: ValueKey('remedy-line-${part.key}'),
                          check: checkOf(part),
                          frequency: remedy.partsTimed
                              ? step.frequencyOfPart(remedy, part)
                              : null,
                          frequencyKey: ValueKey('frequency-of-$i-$p'),
                          onToBuy: onToBuy(part),
                          onTap: () => onTapRemedy(checkOf(part)),
                        ),
                    ],
                  ],
                )
              else
                line(remedy, i),
            ],
          ],
        ),
      ),
    );
  }
}

/// A group of remedies inside a step: a box of its own, with a plum
/// border (no bar, as its card has one), headed by how they are taken (MIXED TOGETHER, BOTH, EITHER ONE,
/// ALTERNATING), so the step's own join reads as joining the whole group.
class GroupBox extends StatelessWidget {
  const GroupBox({
    required this.taken,
    required this.count,
    required this.children,
    this.onMenu,
    this.menuKey,
    this.frequency,
    this.frequencyKey,
    this.nested = false,
    super.key,
  });

  final Taken taken;
  final int count;
  final List<Widget> children;

  /// A mix inside another group: drawn lighter and closer in, so the
  /// group around it still reads as the whole.
  final bool nested;

  /// The group's own How often, in its heading: it is the whole group's,
  /// not its first remedy's.
  final String? frequency;
  final Key? frequencyKey;

  /// In the editor: ⋯ beside the heading, for the group as a whole.
  final VoidCallback? onMenu;
  final Key? menuKey;

  /// "Mixed together", "Both", "All of these", "Either one", "Any one",
  /// "Alternating".
  static String label(Taken taken, int count) => switch (taken) {
    Taken.mixed => 'Mixed together',
    Taken.together || Taken.unstated => count == 2 ? 'Both' : 'All of these',
    Taken.either => count == 2 ? 'Either one' : 'Any one',
    Taken.alternately => 'Alternating',
  };

  @override
  Widget build(BuildContext context) {
    final aurum = context.aurum;
    return Container(
      margin: nested
          ? const EdgeInsets.fromLTRB(8, 2, 8, 4)
          : const EdgeInsets.fromLTRB(10, 4, 10, 6),
      padding: EdgeInsets.only(top: nested ? 7 : 9),
      decoration: BoxDecoration(
        color: nested
            ? context.pasColors.elevatedSurface.withValues(alpha: 0.7)
            : aurum.protocolsTint.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(nested ? 10 : 12),
        border: Border.all(
          color: aurum.protocols.withValues(alpha: nested ? 0.3 : 0.45),
          width: nested ? 1 : 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label(taken, count).toUpperCase(),
                    key: const ValueKey('group-label'),
                    style: PasTypography.caption.copyWith(
                      color: aurum.protocols,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                if (frequency case final text?)
                  Flexible(
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(
                        start: 8,
                        end: onMenu == null ? 0 : 4,
                      ),
                      child: Semantics(
                        label: 'How often, for the group: $text',
                        excludeSemantics: true,
                        child: Row(
                          key: frequencyKey,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.schedule,
                              size: 14,
                              color: aurum.protocols,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                text,
                                textAlign: TextAlign.end,
                                style: PasTypography.bodySmall.copyWith(
                                  color: aurum.protocols,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (onMenu case final onMenu?)
                  SizedBox(
                    height: 24,
                    child: IconButton(
                      key: menuKey,
                      tooltip: 'Group',
                      padding: EdgeInsets.zero,
                      // Still 44 points to tap: the row is only drawn low.
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      style: const ButtonStyle(
                        tapTargetSize: MaterialTapTargetSize.padded,
                      ),
                      icon: Icon(
                        Icons.more_horiz,
                        size: 22,
                        color: aurum.protocols,
                      ),
                      onPressed: onMenu,
                    ),
                  ),
              ],
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

/// Between two remedies, how they are taken, in bold capitals on a rule:
/// AND, ALTERNATE WITH, MIXED WITH, OR. In a group, which says how
/// already, mixed is a plain "+", and the words are in the group's plum.
class JoinRule extends StatelessWidget {
  const JoinRule(
    this.taken, {
    this.inGroup = false,
    this.explain = false,
    super.key,
  });

  final Taken taken;
  final bool inGroup;

  /// On the protocol page: ⓘ beside the words, and a tap says what they
  /// mean.
  final bool explain;

  /// The words between two remedies of a step.
  static String words(Taken taken, {bool inGroup = false}) => switch (taken) {
    Taken.together || Taken.unstated => 'AND',
    Taken.mixed => inGroup ? '+' : 'MIXED WITH',
    Taken.alternately => 'ALTERNATE WITH',
    Taken.either => 'OR',
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final word = takenWord(taken);
    final ink = inGroup ? context.aurum.protocols : colors.conclusionText;
    Widget rule() => Expanded(child: Divider(height: 1, color: colors.divider));
    // At the largest text sizes the words take the row, centred, and wrap.
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.6;
    Widget fit(Widget words) =>
        large ? Expanded(child: Center(child: words)) : words;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: PasSpacing.standard),
      child: Row(
        children: [
          if (!large) rule(),
          fit(
            explain && taken != Taken.unstated
                ? Semantics(
                    button: true,
                    label: '$word: what it means',
                    excludeSemantics: true,
                    child: InkWell(
                      key: ValueKey('join-info-$word'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => showTakenMeanings(context, current: taken),
                      child: ConstrainedBox(
                        // 44 points to tap, as every control.
                        constraints: const BoxConstraints(minHeight: 44),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  words(taken, inGroup: inGroup),
                                  textAlign: TextAlign.center,
                                  key: ValueKey('join-$word'),
                                  style: PasTypography.caption.copyWith(
                                    color: ink,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.info_outline,
                                size: 14,
                                color: colors.primaryAction,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 2,
                    ),
                    child: Text(
                      words(taken, inGroup: inGroup),
                      textAlign: TextAlign.center,
                      key: ValueKey('join-$word'),
                      semanticsLabel: word,
                      style: PasTypography.caption.copyWith(
                        color: ink,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
          ),
          if (!large) rule(),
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
      // "30C or 200C": which of them the user has.
      Holding.onHand when remedy.eitherPotency => (
        'Have ${check.held.where(remedy.potencyChoices.contains).map((p) => p.label).join(', ')}',
        true,
      ),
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
      label: [
        remedy.labelWithForm,
        look.state,
        ?lead,
        ?where,
        if (remedy.dose case final dose?) 'dose $dose',
        ?frequency,
      ].join(', '),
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
                    RemedyName(remedy),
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
                    // How much and how often: on one line when they fit.
                    if (remedy.dose != null || frequency != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 2,
                          children: [
                            if (remedy.dose case final dose?) RemedyDose(dose),
                            if (frequency case final often?)
                              RemedyDetail(
                                key: frequencyKey,
                                icon: Icons.schedule,
                                text: often,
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

/// The mark at the end of a remedy's row: ✓ have it, ≈ another potency,
/// + missing (dashed), ? to choose. A symbol as well as colour.
class HoldingMark extends StatelessWidget {
  const HoldingMark({required this.holding, required this.ink, super.key});

  final Holding holding;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final aurum = context.aurum;
    final colors = context.pasColors;
    final fill = switch (holding) {
      Holding.onHand => aurum.heldTint,
      Holding.otherPotency => aurum.otherTint,
      Holding.notOnHand || Holding.unclear => null,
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
      child: Center(child: HoldingSymbol(holding, size: 16, color: ink)),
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
    // A combination product has no potency of its own.
    // "30C or 200C or 1M": one potency a line, each full size, rather
    // than all three shrunk to fit one.
    final lines = remedy.isCombination
        ? const ['COMBO']
        : remedy.potencyToConfirm
        ? const ['?']
        : remedy.eitherPotency
        ? [for (final p in remedy.potencyChoices) p.label]
        : [remedy.potencyText ?? 'Any'];
    final style = PasTypography.label.copyWith(
      color: aurum.potencyInk,
      fontWeight: FontWeight.w700,
    );
    return Container(
      width: small ? 50 : 56,
      constraints: BoxConstraints(minHeight: small ? 28 : 32),
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(
        horizontal: 6,
        vertical: lines.length > 1 ? 5 : 0,
      ),
      decoration: BoxDecoration(
        color: aurum.potencyTint,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final line in lines)
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(line, maxLines: 1, style: style),
            ),
        ],
      ),
    );
  }
}

/// Whether How often is too long for the pill beside a card's heading:
/// more than three words, or more than 20 letters.
bool isLongFrequency(String text) {
  final t = text.trim();
  return t.length > 20 || t.split(RegExp(r'\s+')).length > 3;
}

/// What each way of taking remedies means, [current] marked: from ⓘ by
/// Taken in the editor, and by a join on the protocol page.
Future<void> showTakenMeanings(BuildContext context, {Taken? current}) =>
    showSheet<void>(
      context: context,
      builder: (context) => _TakenMeanings(current: current),
    );

class _TakenMeanings extends StatelessWidget {
  const _TakenMeanings({this.current});

  final Taken? current;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return SafeArea(
      child: Padding(
        key: const ValueKey('taken-meanings'),
        padding: const EdgeInsets.all(PasSpacing.comfortable),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'How they are taken',
              textAlign: TextAlign.center,
              style: PasTypography.title.copyWith(color: colors.evidenceText),
            ),
            const SizedBox(height: PasSpacing.standard),
            for (final (taken, word, meaning) in takenMeanings)
              Container(
                key: ValueKey('meaning-${taken.name}'),
                margin: const EdgeInsets.only(bottom: PasSpacing.tight),
                padding: const EdgeInsets.symmetric(
                  horizontal: PasSpacing.compact,
                  vertical: PasSpacing.compact,
                ),
                decoration: BoxDecoration(
                  color: taken == current
                      ? colors.primaryAction.withValues(alpha: 0.10)
                      : null,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 96,
                      child: Text(
                        word,
                        style: PasTypography.bodyLarge.copyWith(
                          color: colors.evidenceText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        meaning,
                        style: PasTypography.bodyLarge.copyWith(
                          color: colors.evidenceText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: PasSpacing.compact),
            FilledButton(
              key: const ValueKey('taken-meanings-done'),
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }
}
