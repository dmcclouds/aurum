import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/potency.dart';
import '../../domain/product.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_check.dart';
import '../common/widgets.dart';

/// "You have 30C, 200C".
String youHave(List<Potency> held) =>
    'You have ${held.map((p) => p.label).join(', ')}';

/// A protocol's remedy, showing whether the user has it with a symbol as
/// well as colour: ✓ on hand, ≈ another potency, + not on hand, ? a name to
/// confirm.
class RemedyChip extends StatelessWidget {
  const RemedyChip({required this.check, this.onTap, super.key});

  final RemedyCheck check;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final aurum = context.aurum;
    final (icon, fill, border, state) = switch (check.holding) {
      Holding.onHand => (Icons.check, aurum.heldTint, aurum.held, 'on hand'),
      Holding.otherPotency => (
        Icons.swap_horiz,
        colors.elevatedSurface,
        aurum.held,
        'other potency',
      ),
      Holding.notOnHand => (
        Icons.add,
        colors.elevatedSurface,
        colors.divider,
        'not on hand',
      ),
      Holding.unclear => (
        Icons.help_outline,
        colors.elevatedSurface,
        colors.conclusionText,
        'tap to choose which remedy',
      ),
    };
    final under = check.holding == Holding.otherPotency
        ? youHave(check.held)
        : null;
    return Semantics(
      button: onTap != null,
      label: '${check.remedy.label}, $state${under == null ? '' : ', $under'}',
      excludeSemantics: true,
      child: Material(
        color: fill,
        shape: StadiumBorder(side: BorderSide(color: border, width: 1.5)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: colors.evidenceText),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          check.remedy.label,
                          style: PasTypography.bodySmall.copyWith(
                            color: colors.evidenceText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (under != null)
                          Text(
                            under,
                            style: PasTypography.caption.copyWith(
                              color: colors.conclusionText,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A protocol's state in its row: how many of its remedies you have.
class CheckPill extends StatelessWidget {
  const CheckPill({required this.check, super.key});

  final ProtocolCheck check;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final aurum = context.aurum;
    final all = check.allOnHand;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: all ? aurum.heldTint : colors.systemTint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (all) ...[
            Icon(Icons.check, size: 14, color: colors.evidenceText),
            const SizedBox(width: 4),
          ],
          Text(
            check.summary,
            maxLines: 1,
            style: PasTypography.caption.copyWith(
              color: colors.evidenceText,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Asks for [remedy]'s potency, for a protocol that meant another scale
/// ("200" read as 200C, meant as 200X). Null when cancelled or unreadable.
Future<StepRemedy?> askPotency(BuildContext context, StepRemedy remedy) async {
  final typed = await askText(
    context,
    title: 'Potency of ${remedy.name ?? remedy.writtenName}',
    initial: remedy.potency?.label ?? '',
    hint: 'e.g. 200C, 200X, 1M, LM1',
  );
  if (typed == null) return null;
  final potency =
      Potency.tryParse(typed) ??
      (RegExp(r'^\d{1,6}$').hasMatch(typed)
          ? Potency(PotencyScale.centesimal, int.parse(typed))
          : null);
  if (potency == null) {
    if (context.mounted) {
      showMessage(context, 'Use a potency like 200C, 6X, 1M or LM1.');
    }
    return null;
  }
  return remedy.withPotency(potency);
}

/// Asks the user what Aurum would not guess: which remedy an unsettled name
/// is, then, if more than one potency was written, which potency. Returns
/// the remedy confirmed, or null when cancelled.
Future<StepRemedy?> confirmRemedy(
  BuildContext context,
  WidgetRef ref,
  StepRemedy remedy,
) async {
  var current = remedy;
  if (!current.isSettled) {
    final name = await _chooseName(context, ref, current);
    if (name == null) return null;
    current = current.settle(name);
  }
  if (current.potencyToConfirm && context.mounted) {
    final potency = await _choosePotency(context, ref, current);
    if (potency == null) return current == remedy ? null : current;
    current = potency;
  }
  return current;
}

Future<String?> _chooseName(
  BuildContext context,
  WidgetRef ref,
  StepRemedy remedy,
) async {
  final owned = ref.read(ownNamesProvider);
  final products = ref.read(productsProvider).value ?? const <Product>[];
  final choices = remedy.choices(owned: owned);
  const keep = '\u0000keep';
  final chosen = await showPasModalSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      final colors = context.pasColors;
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(PasSpacing.comfortable),
                child: Text(
                  choices.isEmpty
                      ? '"${remedy.writtenName}" is not a remedy Aurum knows'
                      : choices.length == 1
                      ? 'Did "${remedy.writtenName}" mean'
                      : '"${remedy.writtenName}" could be',
                  textAlign: TextAlign.center,
                  style: PasTypography.title.copyWith(
                    color: colors.evidenceText,
                  ),
                ),
              ),
              for (final name in choices)
                ListTile(
                  key: ValueKey('choose-$name'),
                  title: Text(name),
                  trailing: switch (checkRemedy(
                    remedy.settle(name).withPotency(null),
                    products,
                  )) {
                    RemedyCheck(held: final held) when held.isNotEmpty => Text(
                      youHave(held),
                      style: PasTypography.caption.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                    _ => null,
                  },
                  onTap: () => Navigator.pop(context, name),
                ),
              ListTile(
                key: const ValueKey('keep-as-written'),
                title: const Text('Keep as written'),
                subtitle: Text(remedy.writtenName),
                onTap: () => Navigator.pop(context, keep),
              ),
            ],
          ),
        ),
      );
    },
  );
  if (chosen == null) return null;
  return chosen == keep ? remedy.writtenName : chosen;
}

Future<StepRemedy?> _choosePotency(
  BuildContext context,
  WidgetRef ref,
  StepRemedy remedy,
) async {
  final products = ref.read(productsProvider).value ?? const <Product>[];
  final held = checkRemedy(remedy.withPotency(null), products).held;
  const other = '\u0000other';
  final chosen = await showPasModalSheet<String>(
    context: context,
    builder: (context) {
      final colors = context.pasColors;
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(PasSpacing.comfortable),
              child: Column(
                children: [
                  Text(
                    'Which potency of ${remedy.name}?',
                    textAlign: TextAlign.center,
                    style: PasTypography.title.copyWith(
                      color: colors.evidenceText,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Written as "${remedy.written}".',
                    textAlign: TextAlign.center,
                    style: PasTypography.bodySmall.copyWith(
                      color: colors.conclusionText,
                    ),
                  ),
                ],
              ),
            ),
            for (final potency in remedy.potencyChoices)
              ListTile(
                key: ValueKey('potency-${potency.label}'),
                title: Text(potency.label),
                trailing: held.contains(potency)
                    ? Text(
                        'You have it',
                        style: PasTypography.caption.copyWith(
                          color: colors.conclusionText,
                        ),
                      )
                    : null,
                onTap: () => Navigator.pop(context, potency.label),
              ),
            ListTile(
              key: const ValueKey('potency-other'),
              title: const Text('Other…'),
              onTap: () => Navigator.pop(context, other),
            ),
          ],
        ),
      );
    },
  );
  if (chosen == null || !context.mounted) return null;
  if (chosen == other) return askPotency(context, remedy);
  return remedy.withPotency(Potency.tryParse(chosen));
}
