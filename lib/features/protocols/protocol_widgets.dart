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

/// A protocol's remedy, showing whether the user has it with a symbol as
/// well as colour: ✓ on hand, ≈ another potency, + not on hand, ? a name to
/// confirm. One on hand says where it is, so it can be found at once.
class RemedyChip extends ConsumerWidget {
  const RemedyChip({required this.check, this.onTap, super.key});

  final RemedyCheck check;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
    final under = switch (check.holding) {
      Holding.otherPotency => youHave(check.held),
      Holding.onHand => whereShort(
        ref.watch(locationTreeProvider),
        check.products,
      ),
      _ => null,
    };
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
/// otherwise change the remedy (search every remedy; the potency stays),
/// change the potency, or remove it. Returns the remedy changed,
/// [notARemedy] to remove it, or null.
Future<StepRemedy?> editRemedy(
  BuildContext context,
  WidgetRef ref,
  StepRemedy remedy,
) async {
  if (remedy.needsConfirming) {
    return confirmRemedy(context, ref, remedy, canRemove: true);
  }
  final action = await showPasModalSheet<String>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(PasSpacing.comfortable),
            child: Text(
              remedy.label,
              textAlign: TextAlign.center,
              style: PasTypography.title.copyWith(
                color: context.pasColors.evidenceText,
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
            leading: Icon(Icons.close, color: context.pasColors.error),
            title: Text(
              'Remove',
              style: TextStyle(color: context.pasColors.error),
            ),
            onTap: () => Navigator.pop(context, 'remove'),
          ),
        ],
      ),
    ),
  );
  if (action == null || !context.mounted) return null;
  switch (action) {
    case 'remedy':
      final name = await pickRemedyName(context, ref, written: remedy.written);
      return name == null ? null : remedy.settle(name);
    case 'potency':
      return askPotency(context, remedy);
    default:
      return notARemedy;
  }
}
