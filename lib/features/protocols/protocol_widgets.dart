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

/// How a remedy's holding looks: its symbol, fill, outline and ink, and
/// the words for it. Never colour alone: ✓ on hand (green), ⇄ another
/// potency (amber, with the one held in words), + not on hand, ? a name to
/// confirm.
({IconData icon, Color fill, Color border, Color ink, String state})
holdingLook(BuildContext context, Holding holding) {
  final colors = context.pasColors;
  final aurum = context.aurum;
  return switch (holding) {
    Holding.onHand => (
      icon: Icons.check,
      fill: aurum.heldTint,
      border: aurum.held,
      ink: aurum.held,
      state: 'on hand',
    ),
    Holding.otherPotency => (
      icon: Icons.swap_horiz,
      fill: aurum.otherTint,
      border: aurum.other,
      ink: aurum.other,
      state: 'other potency',
    ),
    Holding.notOnHand => (
      icon: Icons.add,
      fill: colors.elevatedSurface,
      border: colors.divider,
      ink: colors.conclusionText,
      state: 'not on hand',
    ),
    Holding.unclear => (
      icon: Icons.help_outline,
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
    final (icon, fill, border, state) = (
      look.icon,
      look.fill,
      look.border,
      look.state,
    );
    final under = holdingUnder(ref, check);
    return Semantics(
      container: true,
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
                  Icon(icon, size: 16, color: look.ink),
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
    final potency = remedy.potencyToConfirm ? '?' : remedy.potencyText;
    return Semantics(
      container: true,
      button: true,
      label:
          '${remedy.label}, ${look.state}${under == null ? '' : ', $under'}'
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
                      Row(
                        children: [
                          Icon(look.icon, size: 14, color: look.ink),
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
                    ],
                  ),
                ),
                if (frequency != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text(
                      frequency!,
                      style: PasTypography.bodyStandard.copyWith(
                        color: colors.conclusionText,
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

/// A protocol's state in its row: how many of its remedies you have.
class CheckPill extends StatelessWidget {
  const CheckPill({required this.check, super.key});

  final ProtocolCheck check;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final aurum = context.aurum;
    final all = check.highlighted;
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
}) async {
  if (remedy.needsConfirming) {
    return confirmRemedy(context, ref, remedy, canRemove: true);
  }
  // What is typed, kept as the sheet closes however it closes.
  final typedFrequency = [remedy.frequency ?? ''];
  final action = await showPasModalSheet<String>(
    context: context,
    builder: (context) => _RemedySheet(
      remedy: remedy,
      ownFrequency: ownFrequency,
      groupFrequency: groupFrequency,
      typed: typedFrequency,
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
    default:
      return notARemedy;
  }
}

/// The sheet [editRemedy] shows: its own How often, then what can be done.
/// What is typed goes into [typed] as it is typed.
class _RemedySheet extends StatefulWidget {
  const _RemedySheet({
    required this.remedy,
    required this.ownFrequency,
    required this.groupFrequency,
    required this.typed,
  });

  final StepRemedy remedy;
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
                  widget.remedy.label,
                  textAlign: TextAlign.center,
                  style: PasTypography.title.copyWith(
                    color: colors.evidenceText,
                  ),
                ),
              ),
              if (widget.ownFrequency)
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
                      helperText: group == null
                          ? 'For this remedy only'
                          : 'Type to give this remedy its own',
                      suffixIcon: _frequency.text.isEmpty && group != null
                          ? const _AllTag()
                          : null,
                      suffixIconConstraints: const BoxConstraints(),
                    ),
                  ),
                ),
              ListTile(
                key: const ValueKey('change-remedy'),
                leading: const Icon(Icons.search),
                title: const Text('Change remedy…'),
                onTap: () => Navigator.pop(context, 'remedy'),
              ),
              ListTile(
                key: const ValueKey('change-potency'),
                leading: const Icon(Icons.tune),
                title: const Text('Change potency…'),
                onTap: () => Navigator.pop(context, 'potency'),
              ),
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

/// What shows between two remedies: "and", "mixed", "⇄ alternate".
class JoinLabel extends StatelessWidget {
  const JoinLabel(this.taken, {super.key, this.onTap});

  final Taken taken;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final color = onTap == null ? colors.conclusionText : colors.primaryAction;
    // Words, with an icon for alternate: a symbol font may lack ⇄.
    final word = switch (taken) {
      Taken.together || Taken.unstated => 'and',
      Taken.mixed => 'mixed',
      Taken.alternately => 'alternate',
      Taken.either => 'or',
    };
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (taken == Taken.alternately)
          Padding(
            padding: const EdgeInsets.only(right: 3),
            child: Icon(Icons.swap_horiz, size: 15, color: color),
          ),
        Text(
          word,
          style: PasTypography.caption.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (onTap != null) Icon(Icons.arrow_drop_down, size: 18, color: color),
      ],
    );
    if (onTap == null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: colors.systemTint,
          borderRadius: BorderRadius.circular(12),
        ),
        child: label,
      );
    }
    return Material(
      color: colors.elevatedSurface,
      shape: StadiumBorder(side: BorderSide(color: colors.primaryAction)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32, minWidth: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Center(widthFactor: 1, child: label),
          ),
        ),
      ),
    );
  }
}

/// "If pain".
class IfTag extends StatelessWidget {
  const IfTag(String condition, {super.key})
    : text = condition == '' ? 'If' : 'If $condition';

  /// A tag with its own words: "Next".
  const IfTag.text(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.systemTint,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: PasTypography.caption.copyWith(
          color: colors.evidenceText,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// A line's steps, read-only: the first step's remedies and how often;
/// each If and Later in a tinted box of its own; the line's instructions
/// last. The same shape the editor gives them.
class LineStepsView extends StatelessWidget {
  const LineStepsView({
    required this.line,
    required this.chipFor,
    this.showNote = true,
    super.key,
  });

  final ProtocolLine line;
  final Widget Function(StepRemedy) chipFor;
  final bool showNote;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (s, step) in line.steps.indexed)
          if (s == 0 && step.onlyIf == null)
            StepView(step: step, chipFor: chipFor)
          else
            Container(
              key: ValueKey('step-box-$s'),
              margin: EdgeInsets.only(top: s == 0 ? 0 : PasSpacing.standard),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.pageGround,
                borderRadius: BorderRadius.circular(12),
              ),
              child: StepView(
                step: step,
                chipFor: chipFor,
                tag: step.onlyIf != null ? 'If ${step.onlyIf}' : 'Later',
              ),
            ),
        if (showNote && line.note != null)
          Container(
            key: const ValueKey('line-instructions'),
            margin: const EdgeInsets.only(top: PasSpacing.standard),
            padding: const EdgeInsets.only(top: PasSpacing.compact),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: colors.divider)),
            ),
            child: Text(
              line.note!,
              style: PasTypography.bodyStandard.copyWith(
                color: colors.evidenceText,
              ),
            ),
          ),
      ],
    );
  }
}

/// One step, read-only: its tag (If pain, Later) and when a later step
/// starts, its remedies with how they go together, and how often: under
/// each remedy when they differ, else once for all.
class StepView extends StatelessWidget {
  const StepView({
    required this.step,
    required this.chipFor,
    this.tag,
    super.key,
  });

  final ProtocolStep step;
  final Widget Function(StepRemedy) chipFor;
  final String? tag;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final each = step.hasOwnFrequencies;
    final several = step.remedies.length > 1;
    final all = switch (step.taken) {
      _ when !several => null,
      // Not when the source did not say how, or when either one will do.
      Taken.unstated || Taken.either => null,
      Taken.together => step.remedies.length == 2 ? 'both' : 'all',
      Taken.mixed => 'mixed',
      Taken.alternately => 'in turn',
    };
    final when = [
      if (step.frequency case final f?) all == null || each ? f : '$f, $all',
      ?step.dose,
    ].join(' · ');
    Widget clock(String text, {Key? key}) => Padding(
      key: key,
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(Icons.schedule, size: 16, color: colors.conclusionText),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: PasTypography.bodyStandard.copyWith(
                color: colors.evidenceText,
              ),
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (tag != null || step.after != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (tag != null) IfTag.text(tag!),
                if (step.after case final after?)
                  Text(
                    after,
                    key: const ValueKey('step-after'),
                    style: PasTypography.bodyStandard.copyWith(
                      color: colors.evidenceText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
        if (each)
          for (final (i, remedy) in step.remedies.indexed) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: JoinLabel(step.taken),
              ),
            chipFor(remedy),
            if (step.frequencyOf(remedy) case final f?)
              clock(f, key: ValueKey('frequency-of-$i')),
          ]
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final (i, remedy) in step.remedies.indexed) ...[
                if (i > 0) JoinLabel(step.taken),
                chipFor(remedy),
              ],
            ],
          ),
        if (each && step.dose != null) clock(step.dose!),
        if (!each && when.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 2), child: clock(when)),
        if (step.note != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              step.note!,
              style: PasTypography.bodySmall.copyWith(
                color: colors.conclusionText,
              ),
            ),
          ),
      ],
    );
  }
}
