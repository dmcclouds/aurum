import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/location.dart';
import '../../domain/potency.dart';
import '../../domain/product.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_check.dart';
import '../../domain/remedy_catalog.dart';
import '../common/widgets.dart';
import '../places/place_rows.dart';

/// A remedy's name, with the form the protocol says after it, quieter:
/// "Arnica montana · liquid".
class RemedyName extends StatelessWidget {
  const RemedyName(this.remedy, {super.key});

  final StepRemedy remedy;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final style = PasTypography.bodyLarge.copyWith(
      color: colors.evidenceText,
      fontWeight: FontWeight.w600,
    );
    return Text.rich(
      TextSpan(
        text: remedy.name ?? remedy.writtenName,
        children: [
          if (remedy.form case final form?)
            TextSpan(
              text: ' · ${form.toLowerCase()}',
              style: style.copyWith(
                color: colors.conclusionText,
                fontWeight: FontWeight.w400,
              ),
            ),
        ],
      ),
      key: const ValueKey('remedy-name'),
      style: style,
    );
  }
}

/// How much of a remedy to take, as the protocol says it ("two drops"):
/// a quiet icon and the words, sized to them, so its How often can sit
/// beside it on the same line.
class RemedyDose extends StatelessWidget {
  const RemedyDose(this.dose, {super.key});

  final String dose;

  @override
  Widget build(BuildContext context) => RemedyDetail(
    key: const ValueKey('remedy-dose'),
    icon: Icons.medication_outlined,
    text: dose,
  );
}

/// One small detail under a remedy's name: an icon and its words, in the
/// quiet colour, as wide as they are.
class RemedyDetail extends StatelessWidget {
  const RemedyDetail({required this.icon, required this.text, super.key});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final style = PasTypography.bodySmall.copyWith(
      color: colors.conclusionText,
    );
    // The icon grows with the text, and stays by its first line when the
    // words wrap, as a bullet does.
    final scaler = MediaQuery.textScalerOf(context);
    final size = scaler.scale(14);
    final line = scaler.scale(style.fontSize ?? 13) * (style.height ?? 1.3);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(top: ((line - size) / 2).clamp(0, 8)),
          child: Icon(icon, size: size, color: colors.conclusionText),
        ),
        const SizedBox(width: 4),
        Flexible(child: Text(text, style: style)),
      ],
    );
  }
}

/// "You have 30C, 200C".
String youHave(List<Potency> held) =>
    'You have ${held.map((p) => p.label).join(', ')}';

/// Where a remedy on hand is, short enough for under its name: "Case B ·
/// Slot 14", "Kitchen +1" when it is in more than one place. Null when no
/// place is set, so nothing shows.
String? whereShort(LocationTree tree, List<Product> products) {
  final places = <String>[];
  for (final product in products) {
    for (final stock in product.places) {
      if (stock.count <= 0 || stock.locationId == null) continue;
      final (main, _) = placeLines(tree, stock);
      if (!places.contains(main)) places.add(main);
    }
  }
  if (places.isEmpty) return null;
  return places.length == 1
      ? places.single
      : '${places.first} +${places.length - 1}';
}

/// How a remedy's holding looks: its fill, outline and ink, and the words
/// for it; [HoldingSymbol] draws its symbol. Never colour alone: ✓ on hand
/// (green), ≈ another potency (amber, with the one held in words), + not on
/// hand, ? a name to confirm.
({Color fill, Color border, Color ink, String state}) holdingLook(
  BuildContext context,
  Holding holding,
) {
  final colors = context.pasColors;
  final aurum = context.aurum;
  return switch (holding) {
    Holding.onHand => (
      fill: aurum.heldTint,
      border: aurum.held,
      ink: aurum.held,
      state: 'on hand',
    ),
    Holding.otherPotency => (
      fill: aurum.otherTint,
      border: aurum.other,
      ink: aurum.other,
      state: 'other potency',
    ),
    Holding.notOnHand => (
      fill: colors.elevatedSurface,
      border: colors.divider,
      ink: colors.conclusionText,
      state: 'not on hand',
    ),
    Holding.unclear => (
      fill: colors.elevatedSurface,
      border: colors.conclusionText,
      ink: colors.conclusionText,
      state: 'tap to choose which remedy',
    ),
  };
}

/// What shows under a remedy: where it is, or the potency you have.
String? holdingUnder(WidgetRef ref, RemedyCheck check) =>
    switch (check.holding) {
      Holding.otherPotency => youHave(check.held),
      Holding.onHand => whereShort(
        ref.watch(locationTreeProvider),
        check.products,
      ),
      _ => null,
    };

/// A protocol's remedy, showing whether the user has it with a symbol as
/// well as colour (see [holdingLook]). One on hand says where it is, so it
/// can be found at once; another potency says which you have.
class RemedyChip extends ConsumerWidget {
  const RemedyChip({required this.check, this.onTap, super.key});

  final RemedyCheck check;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final look = holdingLook(context, check.holding);
    final (fill, border, state) = (look.fill, look.border, look.state);
    final under = holdingUnder(ref, check);
    return Semantics(
      container: true,
      button: onTap != null,
      label:
          '${check.remedy.labelWithForm}, $state'
          '${under == null ? '' : ', $under'}',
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
                  HoldingSymbol(check.holding, size: 16, color: look.ink),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          check.remedy.labelWithForm,
                          style: PasTypography.bodySmall.copyWith(
                            color: colors.evidenceText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (under != null)
                          Text(
                            under,
                            style: PasTypography.caption.copyWith(
                              color: check.holding == Holding.otherPotency
                                  ? look.ink
                                  : colors.conclusionText,
                              fontWeight: check.holding == Holding.otherPotency
                                  ? FontWeight.w600
                                  : null,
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

/// A remedy in the editor, as a row: its potency, its name, whether you
/// have it, and its own How often when it has one. Tap to change it.
class RemedyRow extends ConsumerWidget {
  const RemedyRow({
    required this.check,
    required this.onTap,
    this.frequency,
    super.key,
  });

  final RemedyCheck check;
  final VoidCallback onTap;

  /// Its own How often, shown at the end.
  final String? frequency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final aurum = context.aurum;
    final look = holdingLook(context, check.holding);
    final remedy = check.remedy;
    final under = holdingUnder(ref, check);
    final status = switch (check.holding) {
      Holding.onHand => under ?? 'In your inventory',
      Holding.otherPotency => under!,
      Holding.notOnHand => 'Not in your inventory',
      Holding.unclear => 'Tap to choose which remedy',
    };
    // A combination product has no potency of its own.
    final potency = remedy.isCombination
        ? 'COMBO'
        : remedy.potencyToConfirm
        ? '?'
        : remedy.potencyText;
    return Semantics(
      container: true,
      button: true,
      label:
          '${remedy.labelWithForm}, ${look.state}'
          '${under == null ? '' : ', $under'}'
          '${remedy.dose == null ? '' : ', dose ${remedy.dose}'}'
          '${frequency == null ? '' : ', $frequency'}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Container(
                  constraints: const BoxConstraints(minWidth: 52),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: aurum.potencyTint,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    potency ?? 'Any',
                    textAlign: TextAlign.center,
                    style: PasTypography.label.copyWith(
                      color: aurum.potencyInk,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                // The name keeps the larger share; a long How often
                // ("every 4 hours") wraps rather than crowding it out.
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RemedyName(remedy),
                      Row(
                        children: [
                          HoldingSymbol(
                            check.holding,
                            size: 14,
                            color: look.ink,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              status,
                              style: PasTypography.caption.copyWith(
                                color:
                                    check.holding == Holding.onHand ||
                                        check.holding == Holding.otherPotency
                                    ? look.ink
                                    : colors.conclusionText,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (remedy.dose case final dose?)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: RemedyDose(dose),
                        ),
                    ],
                  ),
                ),
                if (frequency != null)
                  Flexible(
                    flex: 2,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(
                        frequency!,
                        textAlign: TextAlign.end,
                        style: PasTypography.bodyStandard.copyWith(
                          color: colors.conclusionText,
                        ),
                      ),
                    ),
                  ),
                Icon(Icons.chevron_right, color: colors.conclusionText),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks for [remedy]'s potency, for a protocol that meant another scale
/// ("200" read as 200C, meant as 200X). Null when cancelled or unreadable.
Future<StepRemedy?> askPotency(BuildContext context, StepRemedy remedy) async {
  final potency = await _typedPotency(
    context,
    title: 'Potency of ${remedy.name ?? remedy.writtenName}',
    initial: remedy.potency?.label ?? '',
  );
  return potency == null ? null : remedy.withPotency(potency);
}

/// Asks for the form [remedy] is to be taken in, or none. The record
/// tells "no form" from cancelling, which is null.
Future<(String?,)?> askForm(BuildContext context, StepRemedy remedy) =>
    showSheet<(String?,)>(
      context: context,
      builder: (context) {
        final colors = context.pasColors;
        Widget row(String? form) => ListTile(
          key: ValueKey('form-${form ?? 'none'}'),
          title: Text(form ?? 'Any form'),
          trailing: remedy.form == form
              ? Icon(Icons.check, color: colors.primaryAction)
              : null,
          onTap: () => Navigator.pop(context, (form,)),
        );
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(PasSpacing.comfortable),
                child: Text(
                  'Form of ${remedy.name ?? remedy.writtenName}',
                  textAlign: TextAlign.center,
                  style: PasTypography.title.copyWith(
                    color: colors.evidenceText,
                  ),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [row(null), for (final f in productForms) row(f)],
                ),
              ),
            ],
          ),
        );
      },
    );

/// The potency of [remedy] to buy or add: its own, or for "30C or 200C"
/// the one chosen, asked under [title]. A record, so that no potency at all
/// differs from cancelling, which is null.
Future<(Potency?,)?> potencyToGet(
  BuildContext context,
  StepRemedy remedy, {
  required String title,
}) async {
  final choices = remedy.potenciesThatDo;
  if (choices.length < 2) return (remedy.potency,);
  final chosen = await showSheet<Potency>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(PasSpacing.comfortable),
            child: Column(
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: PasTypography.title.copyWith(
                    color: context.pasColors.evidenceText,
                  ),
                ),
                const SizedBox(height: PasSpacing.tight),
                Text(
                  '${remedy.label}: either will do.',
                  textAlign: TextAlign.center,
                  style: PasTypography.bodySmall.copyWith(
                    color: context.pasColors.conclusionText,
                  ),
                ),
              ],
            ),
          ),
          for (final p in choices.nonNulls)
            ListTile(
              key: ValueKey('get-potency-${p.label}'),
              title: Text('${remedy.name ?? remedy.writtenName} ${p.label}'),
              onTap: () => Navigator.pop(context, p),
            ),
        ],
      ),
    ),
  );
  return chosen == null ? null : (chosen,);
}

/// Asks for one more potency of [remedy], any of which will do: "30C or
/// 200C". Null when cancelled.
Future<StepRemedy?> askOrPotency(
  BuildContext context,
  StepRemedy remedy,
) async {
  final potency = await _typedPotency(
    context,
    title: 'Or which potency of ${remedy.name ?? remedy.writtenName}?',
    initial: '',
    action: 'Add',
  );
  return potency == null ? null : remedy.orPotency(potency);
}

Future<Potency?> _typedPotency(
  BuildContext context, {
  required String title,
  required String initial,
  String action = 'Save',
}) async {
  final typed = await askText(
    context,
    title: title,
    initial: initial,
    action: action,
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
  return potency;
}

/// Asks the user what Aurum would not guess: which remedy an unsettled name
/// is, then, if more than one potency was written, which potency. Returns
/// the remedy confirmed, or null when cancelled.
///
/// With [canRemove], the user may also say it is not a remedy at all: the
/// result is then [notARemedy].
Future<StepRemedy?> confirmRemedy(
  BuildContext context,
  WidgetRef ref,
  StepRemedy remedy, {
  bool canRemove = false,
}) async {
  var current = remedy;
  if (!current.isSettled) {
    final name = await _chooseName(context, ref, current, canRemove: canRemove);
    if (name == null) return null;
    if (name == _notARemedy) return notARemedy;
    current = current.settle(name);
  }
  if (current.potencyToConfirm && context.mounted) {
    final potency = await _choosePotency(context, ref, current);
    if (potency == null) return current == remedy ? null : current;
    current = potency;
  }
  return current;
}

/// What [confirmRemedy] returns when the user says the text it found is
/// not a remedy: take the chip away, keep the text.
const notARemedy = StepRemedy(written: '');

const _notARemedy = '\u0000none';

Future<String?> _chooseName(
  BuildContext context,
  WidgetRef ref,
  StepRemedy remedy, {
  required bool canRemove,
}) async {
  final owned = ref.read(ownNamesProvider);
  final products = ref.read(productsProvider).value ?? const <Product>[];
  final choices = remedy.choices(owned: owned);
  const keep = '\u0000keep';
  const other = '\u0000other';
  final chosen = await showSheet<String>(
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
                key: const ValueKey('choose-other'),
                title: Text(
                  'Choose another remedy…',
                  style: TextStyle(color: context.pasColors.primaryAction),
                ),
                onTap: () => Navigator.pop(context, other),
              ),
              ListTile(
                key: const ValueKey('keep-as-written'),
                title: const Text('Keep as written'),
                subtitle: Text(remedy.writtenName),
                onTap: () => Navigator.pop(context, keep),
              ),
              if (canRemove)
                ListTile(
                  key: const ValueKey('not-a-remedy'),
                  title: const Text('Not a remedy'),
                  subtitle: const Text('Your text stays as written'),
                  onTap: () => Navigator.pop(context, _notARemedy),
                ),
            ],
          ),
        ),
      );
    },
  );
  if (chosen == null || !context.mounted) return null;
  if (chosen == other) {
    return pickRemedyName(context, ref, written: remedy.written);
  }
  return chosen == keep ? remedy.writtenName : chosen;
}

/// Lets the user pick any remedy by name: their own first, then every
/// remedy Aurum knows, or the name as typed. Returns the name, or null.
Future<String?> pickRemedyName(
  BuildContext context,
  WidgetRef ref, {
  required String written,
}) => Navigator.of(context).push<String>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (context) => _RemedyPicker(
      written: written,
      initial: StepRemedy(written: written).writtenName,
    ),
  ),
);

class _RemedyPicker extends ConsumerStatefulWidget {
  const _RemedyPicker({required this.written, required this.initial});

  final String written;
  final String initial;

  @override
  ConsumerState<_RemedyPicker> createState() => _RemedyPickerState();
}

class _RemedyPickerState extends ConsumerState<_RemedyPicker> {
  late final _query = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final owned = ref.watch(ownNamesProvider);
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final query = _query.text.trim();
    final found = searchRemedyNames(
      query,
      extraNames: owned,
      preferred: owned.toSet(),
      combinations: ref.watch(ownCombinationNamesProvider),
      limit: 30,
    );
    final yours = [
      for (final name in found)
        if (owned.contains(name)) name,
    ];
    final others = [
      for (final name in found)
        if (!owned.contains(name)) name,
    ];
    Widget row(String name) {
      final held = checkRemedy(
        StepRemedy(written: name, name: name),
        products,
      ).held;
      return ListTile(
        key: ValueKey('pick-$name'),
        title: Text(name),
        trailing: held.isEmpty
            ? null
            : Text(
                youHave(held),
                style: PasTypography.caption.copyWith(
                  color: colors.conclusionText,
                ),
              ),
        onTap: () => Navigator.pop(context, name),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Which remedy?'),
        leading: TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        leadingWidth: 88,
      ),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PasSpacing.page,
              PasSpacing.compact,
              PasSpacing.page,
              0,
            ),
            child: Text(
              'Written as "${widget.written}"',
              style: PasTypography.bodySmall.copyWith(
                color: colors.conclusionText,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(PasSpacing.page),
            child: TextField(
              key: const ValueKey('pick-remedy-search'),
              controller: _query,
              autofocus: true,
              autocorrect: false,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search every remedy',
              ),
            ),
          ),
          if (yours.isNotEmpty) ...[
            const SectionLabel('Your remedies'),
            for (final name in yours) row(name),
          ],
          if (others.isNotEmpty) ...[
            const SectionLabel('All remedies'),
            for (final name in others) row(name),
          ],
          if (query.isNotEmpty) ...[
            const SectionLabel('Not listed?'),
            ListTile(
              key: const ValueKey('pick-as-typed'),
              title: Text('Use "$query" as the name'),
              onTap: () => Navigator.pop(context, query),
            ),
          ],
        ],
      ),
    );
  }
}

/// Asks for a remedy to add by hand ("bell 30"), then anything about it
/// Aurum is not sure of. Null when cancelled.
Future<StepRemedy?> askNewRemedy(BuildContext context, WidgetRef ref) async {
  final typed = await askText(
    context,
    title: 'Add a remedy',
    action: 'Add',
    hint: 'Remedy and potency, e.g. bell 30',
  );
  if (typed == null || !context.mounted) return null;
  final remedy = StepRemedy.read(typed, owned: ref.read(ownNamesProvider));
  if (!remedy.needsConfirming) return remedy;
  return confirmRemedy(context, ref, remedy);
}

Future<StepRemedy?> _choosePotency(
  BuildContext context,
  WidgetRef ref,
  StepRemedy remedy,
) async {
  final products = ref.read(productsProvider).value ?? const <Product>[];
  final held = checkRemedy(remedy.withPotency(null), products).held;
  const other = '\u0000other';
  final chosen = await showSheet<String>(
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

/// What tapping a remedy in Edit offers: settle it if Aurum is unsure;
/// otherwise its own How often (with [ownFrequency], when its step has
/// others: [groupFrequency] shows in grey until the user types), change the
/// remedy (search every remedy; the potency stays), change the potency, or
/// remove it. Returns the remedy changed, [notARemedy] to remove it, or
/// null.
Future<StepRemedy?> editRemedy(
  BuildContext context,
  WidgetRef ref,
  StepRemedy remedy, {
  bool ownFrequency = false,
  String? groupFrequency,
  bool canGroup = false,
  bool inGroup = false,
  bool canMix = false,
}) async {
  if (!remedy.isGroup && remedy.needsConfirming) {
    return confirmRemedy(context, ref, remedy, canRemove: true);
  }
  // What is typed, kept as the sheet closes however it closes.
  final typedFrequency = [remedy.frequency ?? ''];
  final action = await showSheet<String>(
    context: context,
    builder: (context) => _RemedySheet(
      remedy: remedy,
      ownFrequency: ownFrequency,
      groupFrequency: groupFrequency,
      typed: typedFrequency,
      canGroup: canGroup,
      inGroup: inGroup,
      canMix: canMix,
    ),
  );
  final typed = typedFrequency.first.trim();
  final own = typed.isEmpty ? null : typed;
  final base = own == remedy.frequency ? remedy : remedy.withFrequency(own);
  if (!context.mounted) return null;
  switch (action) {
    case null:
      return identical(base, remedy) ? null : base;
    case 'remedy':
      final name = await pickRemedyName(context, ref, written: remedy.written);
      return name == null
          ? (identical(base, remedy) ? null : base)
          : base.settle(name);
    case 'potency':
      return await askPotency(context, base) ??
          (identical(base, remedy) ? null : base);
    case 'or-potency':
      return await askOrPotency(context, base) ??
          (identical(base, remedy) ? null : base);
    case 'form':
      final form = await askForm(context, base);
      return form == null
          ? (identical(base, remedy) ? null : base)
          : base.withForm(form.$1);
    case 'dose':
      final dose = await askText(
        context,
        title: 'Dose',
        initial: base.dose ?? '',
        hint: 'How much each time, e.g. two drops',
        allowEmpty: true,
      );
      // Saved empty: no dose said.
      return dose == null
          ? (identical(base, remedy) ? null : base)
          : base.withDose(dose);
    case 'mix':
      return groupRequested;
    case 'mix-in':
      return mixRequested;
    case 'separate':
      return ungroupRequested;
    case 'take-out':
      return takeOutRequested;
    default:
      return notARemedy;
  }
}

/// What [editRemedy] returns for Mix with…: the caller asks which remedy.
const groupRequested = StepRemedy(written: 'mix');

/// What [editRemedy] returns for Mix with…, inside a group: the caller
/// asks which of the group's remedies.
const mixRequested = StepRemedy(written: 'mix in');

/// What [editRemedy] returns for Separate: the mix becomes its remedies.
const ungroupRequested = StepRemedy(written: 'separate');

/// What [editRemedy] returns for Take out of the group.
const takeOutRequested = StepRemedy(written: 'take out');

/// The sheet [editRemedy] shows: its own How often, then what can be done.
/// What is typed goes into [typed] as it is typed.
class _RemedySheet extends StatefulWidget {
  const _RemedySheet({
    required this.remedy,
    required this.ownFrequency,
    required this.groupFrequency,
    required this.typed,
    required this.canGroup,
    required this.inGroup,
    required this.canMix,
  });

  final StepRemedy remedy;
  final bool canGroup;

  /// One remedy of a group not mixed: it can be mixed with others of it.
  final bool canMix;

  /// One remedy of a group: it can be taken out of it.
  final bool inGroup;
  final bool ownFrequency;
  final String? groupFrequency;
  final List<String> typed;

  @override
  State<_RemedySheet> createState() => _RemedySheetState();
}

class _RemedySheetState extends State<_RemedySheet> {
  late final _frequency = TextEditingController(text: widget.typed.first);

  @override
  void dispose() {
    _frequency.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final group = widget.groupFrequency;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(PasSpacing.comfortable),
                child: Text(
                  widget.remedy.labelWithForm,
                  textAlign: TextAlign.center,
                  style: PasTypography.title.copyWith(
                    color: colors.evidenceText,
                  ),
                ),
              ),
              // A group whose remedies each have their own How often has
              // none of its own: clear theirs to give it one again.
              if (widget.ownFrequency && !widget.remedy.partsTimed)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    PasSpacing.page,
                    0,
                    PasSpacing.page,
                    PasSpacing.standard,
                  ),
                  child: TextField(
                    key: const ValueKey('remedy-frequency'),
                    controller: _frequency,
                    textInputAction: TextInputAction.done,
                    onChanged: (text) => setState(() => widget.typed[0] = text),
                    onSubmitted: (_) => Navigator.pop(context),
                    decoration: InputDecoration(
                      labelText: 'How often',
                      hintText: group ?? 'e.g. 2D',
                      // A group's How often is the group's: say so.
                      helperText: widget.remedy.isGroup
                          ? (group == null
                                ? 'For this group only'
                                : 'Type to give the group its own')
                          : group == null
                          ? 'For this remedy only'
                          : 'Type to give each remedy its own',
                      suffixIcon: _frequency.text.isEmpty && group != null
                          ? const _AllTag()
                          : null,
                      suffixIconConstraints: const BoxConstraints(),
                    ),
                  ),
                ),
              if (widget.remedy.isGroup)
                ListTile(
                  key: const ValueKey('ungroup'),
                  leading: const Icon(Icons.call_split),
                  title: const Text('Separate'),
                  subtitle: const Text('Each remedy on its own again'),
                  onTap: () => Navigator.pop(context, 'separate'),
                )
              else ...[
                ListTile(
                  key: const ValueKey('change-remedy'),
                  leading: const Icon(Icons.search),
                  title: const Text('Change remedy…'),
                  onTap: () => Navigator.pop(context, 'remedy'),
                ),
                ListTile(
                  key: const ValueKey('change-potency'),
                  leading: const Icon(Icons.tune),
                  title: Text(
                    widget.remedy.eitherPotency
                        ? 'One potency only…'
                        : 'Change potency…',
                  ),
                  onTap: () => Navigator.pop(context, 'potency'),
                ),
                // The form the protocol says, if any: for reading, not
                // for whether it is on hand.
                if (!widget.remedy.isCombination)
                  ListTile(
                    key: const ValueKey('change-form'),
                    leading: const Icon(Icons.water_drop_outlined),
                    title: const Text('Form…'),
                    subtitle: Text(widget.remedy.form ?? 'Any form'),
                    onTap: () => Navigator.pop(context, 'form'),
                  ),
                // How much each time, as the protocol says it.
                ListTile(
                  key: const ValueKey('change-dose'),
                  leading: const Icon(Icons.medication_outlined),
                  title: const Text('Dose…'),
                  subtitle: Text(widget.remedy.dose ?? 'Not said'),
                  onTap: () => Navigator.pop(context, 'dose'),
                ),
                // A settled remedy with a potency: another that will do.
                if (widget.remedy.isSettled &&
                    widget.remedy.potencyText != null &&
                    !widget.remedy.isCombination)
                  ListTile(
                    key: const ValueKey('or-potency'),
                    leading: const Icon(Icons.add),
                    title: const Text('Or another potency…'),
                    subtitle: Text(
                      'Any of them will do: '
                      '${widget.remedy.potencyText} or …',
                    ),
                    onTap: () => Navigator.pop(context, 'or-potency'),
                  ),
                if (widget.inGroup)
                  ListTile(
                    key: const ValueKey('take-out'),
                    leading: const Icon(Icons.output),
                    title: const Text('Take out of the group'),
                    subtitle: const Text('On its own in this step'),
                    onTap: () => Navigator.pop(context, 'take-out'),
                  ),
                if (widget.canMix)
                  ListTile(
                    key: const ValueKey('mix-in'),
                    leading: const Icon(Icons.merge),
                    title: const Text('Mix with…'),
                    subtitle: const Text(
                      'One dose of both, as one side of the group',
                    ),
                    onTap: () => Navigator.pop(context, 'mix-in'),
                  ),
                if (widget.canGroup)
                  ListTile(
                    key: const ValueKey('group-with'),
                    leading: const Icon(Icons.merge),
                    title: const Text('Group with…'),
                    subtitle: const Text(
                      'Taken their own way, inside this step',
                    ),
                    onTap: () => Navigator.pop(context, 'mix'),
                  ),
              ],
              ListTile(
                key: const ValueKey('remove-remedy'),
                leading: Icon(Icons.close, color: colors.error),
                title: Text('Remove', style: TextStyle(color: colors.error)),
                onTap: () => Navigator.pop(context, 'remove'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "All": the How often shown is the step's, for all its remedies.
class _AllTag extends StatelessWidget {
  const _AllTag();

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: colors.secondarySurface,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(
          'All',
          style: PasTypography.caption.copyWith(
            color: colors.conclusionText,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// A remedy's holding as a symbol: ✓ on hand, ≈ another potency (not ⇄,
/// which means alternate), + not on hand, ? to choose.
class HoldingSymbol extends StatelessWidget {
  const HoldingSymbol(
    this.holding, {
    required this.size,
    required this.color,
    super.key,
  });

  final Holding holding;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => switch (holding) {
    Holding.otherPotency => SizedBox(
      width: size,
      height: size,
      child: Center(
        child: Text(
          '≈',
          key: const ValueKey('mark-other-potency'),
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: size * 1.15,
            height: 1,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
    ),
    Holding.onHand => Icon(Icons.check, size: size, color: color),
    Holding.notOnHand => Icon(Icons.add, size: size, color: color),
    Holding.unclear => Icon(Icons.help_outline, size: size, color: color),
  };
}
