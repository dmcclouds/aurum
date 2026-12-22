import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/potency.dart';
import '../../domain/product.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_check.dart';
import '../../domain/shorthand.dart';
import '../../domain/text_normalize.dart';
import '../common/form_rows.dart';
import '../common/widgets.dart';
import '../product/remedy_name_field.dart';
import 'protocol_widgets.dart';
import 'step_cards.dart';

/// Suggestions for How often: they fill the field, which takes anything.
/// An amount, for a liquid, goes in it too: "2D, 10 drops".
const frequencySuggestions = [
  'Every 15 minutes',
  'Every hour',
  'Twice daily',
  '3 times daily',
  'As needed',
];

String? orNull(String text) {
  final t = tidy(text);
  return t.isEmpty ? null : t;
}

/// One step of a line while it is edited: its remedies and how they are
/// taken. After the first, a step is an If (remedies for when something
/// applies) or a Later (what comes after, with when it starts).
class StepDraft {
  StepDraft([ProtocolStep? step, bool isIf = false])
    : remedies = [...?step?.remedies],
      taken = step?.taken ?? Taken.together,
      frequency = TextEditingController(text: step?.frequency ?? ''),
      onlyIf = TextEditingController(text: step?.onlyIf ?? ''),
      after = TextEditingController(text: step?.after ?? ''),
      isIf = step?.onlyIf != null || isIf {
    settleFrequency();
  }

  /// Each a remedy, or a mix of remedies in one dose.
  final List<StepRemedy> remedies;
  Taken taken;
  final TextEditingController frequency;
  final TextEditingController onlyIf;

  /// When a Later starts: "After 3 days".
  final TextEditingController after;
  final entry = TextEditingController();

  /// Taken only when [onlyIf] applies.
  final bool isIf;

  /// Each remedy has its own How often, so there is none for all. One or
  /// the other, never both: see [settleFrequency].
  bool get eachOwnFrequency =>
      remedies.length > 1 && remedies.any((r) => r.hasOwnFrequency);

  /// Keeps How often one for all, or each remedy's own. Once one remedy has
  /// its own, the others take the one for all as theirs and it goes (in a
  /// group whose remedies have their own, each remedy without). A remedy
  /// left on its own gives its How often to the step.
  void settleFrequency() {
    if (remedies.length == 1) {
      final own = remedies.single.frequency;
      if (own == null) return;
      if (frequency.text.trim().isEmpty) frequency.text = own;
      remedies[0] = remedies.single.withFrequency(null);
      return;
    }
    final group = orNull(frequency.text);
    if (group == null || !remedies.any((r) => r.hasOwnFrequency)) return;
    for (final (i, r) in remedies.indexed) {
      remedies[i] = r.withFrequencyWhereNone(group);
    }
    frequency.clear();
  }

  /// Back to one How often for all: [value], each remedy's own cleared.
  void oneFrequencyForAll(String? value) {
    for (final (i, r) in remedies.indexed) {
      remedies[i] = r.withoutFrequencies();
    }
    frequency.text = value ?? '';
  }

  bool get isEmpty =>
      remedies.isEmpty &&
      [frequency, onlyIf, after].every((c) => c.text.trim().isEmpty);

  ProtocolStep build() => ProtocolStep(
    taken: taken,
    // A remedy left on its own keeps its How often, as the step's.
    frequency:
        orNull(frequency.text) ??
        (remedies.length == 1 ? remedies.single.frequency : null),
    onlyIf: isIf ? tidy(onlyIf.text) : null,
    after: isIf ? null : orNull(after.text),
    // One remedy: its How often is the step's.
    remedies: remedies.length == 1
        ? [remedies.single.withFrequency(null)]
        : remedies,
  ).tidied;

  void dispose() {
    for (final c in [frequency, onlyIf, after, entry]) {
      c.dispose();
    }
  }
}

/// A line while it is edited: its steps and its note.
class LineDraft {
  LineDraft([ProtocolLine? line])
    : note = TextEditingController(text: line?.note ?? ''),
      showNote = line?.note != null,
      steps = [
        for (final step in line?.steps ?? const <ProtocolStep>[])
          StepDraft(step),
      ] {
    if (steps.isEmpty) steps.add(StepDraft());
  }

  /// How to take this line: its instructions.
  final TextEditingController note;
  bool showNote;
  final List<StepDraft> steps;

  /// Set when Save found a problem: the If boxes then say what they lack.
  bool checked = false;

  /// What must be fixed before saving: an If needs what it is for and a
  /// remedy to take then. Null when nothing.
  String? get problem {
    for (final step in steps) {
      if (!step.isIf) continue;
      final when = tidy(step.onlyIf.text);
      if (when.isEmpty) return 'Say when an If applies, e.g. pain.';
      if (step.remedies.isEmpty) return 'Add a remedy to take if $when.';
    }
    return null;
  }

  ProtocolLine build() => ProtocolLine(
    note: orNull(note.text),
    steps: [
      for (final step in steps)
        if (!step.isEmpty || step.isIf) step.build(),
    ],
  );

  void dispose() {
    note.dispose();
    for (final step in steps) {
      step.dispose();
    }
  }
}

/// Edits one line: its remedies as rows (tap one for its own How often,
/// or to change it), how they are taken when there are several, How often
/// for them all, and below, what can be added to it: If… (remedies for when
/// something applies), Later… (what comes after) and, with [allowNote],
/// Notes for the line. [heading] names the line where there are several;
/// [onMenu] opens its ⋯.
class LineEditor extends ConsumerStatefulWidget {
  const LineEditor({
    required this.line,
    required this.id,
    required this.onChanged,
    this.heading,
    this.onMenu,
    this.noteLabel = 'Note for these remedies',
    this.allowNote = true,
    super.key,
  });

  final LineDraft line;

  /// Whether the line may have notes of its own: a protocol with one line
  /// has only the protocol's Notes. A note already there always shows.
  /// What the line's own note is called, naming its level: "Note for the
  /// 2nd line" in a protocol, "Note for these remedies" in a guide.
  final String noteLabel;

  /// Whether a note can be added: not where the protocol's or the
  /// ending's own note already covers it (one line, one set of remedies).
  /// One kept from before still shows, to edit or remove.
  final bool allowNote;

  /// Makes its fields' keys unique: "0" for the first line.
  final String id;
  final VoidCallback onChanged;
  final String? heading;
  final VoidCallback? onMenu;

  @override
  ConsumerState<LineEditor> createState() => _LineEditorState();
}

class _LineEditorState extends ConsumerState<LineEditor> {
  LineDraft get line => widget.line;

  void _change(VoidCallback f) {
    setState(() {
      f();
      for (final step in line.steps) {
        step.settleFrequency();
      }
    });
    widget.onChanged();
  }

  /// Back to one How often for all, the first remedy's; the others' own
  /// go, with Undo to put each back.
  void _oneForAll(StepDraft step) {
    final own = {for (final r in step.remedies) ...r.ownFrequencies}.toList();
    final before = [...step.remedies];
    final forAllBefore = step.frequency.text;
    _change(() => step.oneFrequencyForAll(own.firstOrNull));
    showMessage(
      context,
      'One How often for all',
      onUndo: () {
        // The step may have gone since.
        if (!mounted || !line.steps.contains(step)) return;
        _change(() {
          step.remedies
            ..clear()
            ..addAll(before);
          step.frequency.text = forAllBefore;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final id = widget.id;
    return Column(
      key: ValueKey('line-$id'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The line's name over its card, as a section's heading: in its own
        // case, as it is the user's name for it ("Acute").
        if (widget.heading != null)
          Padding(
            padding: const EdgeInsets.only(left: PasSpacing.comfortable),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.heading!,
                    key: ValueKey('line-heading-$id'),
                    style: PasTypography.bodyStandard.copyWith(
                      color: colors.conclusionText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (widget.onMenu != null)
                  IconButton(
                    key: ValueKey('line-menu-$id'),
                    tooltip: 'More for ${widget.heading}',
                    icon: Icon(Icons.more_horiz, color: colors.primaryAction),
                    onPressed: widget.onMenu,
                  ),
              ],
            ),
          )
        else
          const SizedBox(height: PasSpacing.tight),
        // The line's own remedies, then each If and each Later in a card
        // of its own, banded as on the protocol's page.
        for (final (s, step) in line.steps.indexed)
          if (s == 0 && !step.isIf)
            _card(
              // Plum, as on the protocol's page: the line's anchor.
              rail: StepKind.take.colors(context).$1,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  PasSpacing.comfortable,
                  PasSpacing.tight,
                  PasSpacing.standard,
                  PasSpacing.tight,
                ),
                child: _stepBody('$id-$s', step, products, joins: true),
              ),
            )
          else
            _box('$id-$s', step, products),
        if (line.showNote)
          _card(
            child: Padding(
              padding: const EdgeInsets.only(left: PasSpacing.comfortable),
              child: Row(
                children: [
                  Expanded(
                    child: _Field(
                      label: widget.noteLabel,
                      child: RowTextField(
                        key: ValueKey('line-note-$id'),
                        controller: line.note,
                        placeholder: 'e.g. Next line if no change in 2 days',
                        textCapitalization: TextCapitalization.sentences,
                        minLines: 1,
                        maxLines: 6,
                        onChanged: (_) => widget.onChanged(),
                      ),
                    ),
                  ),
                  IconButton(
                    key: ValueKey('remove-note-$id'),
                    tooltip: 'Remove note',
                    icon: Icon(
                      Icons.close,
                      size: 20,
                      color: context.pasColors.conclusionText,
                    ),
                    onPressed: () => _change(() {
                      line.note.clear();
                      line.showNote = false;
                    }),
                  ),
                ],
              ),
            ),
          ),
        // What can be added: one button, its choices explained in its menu.
        Padding(
          padding: const EdgeInsets.only(bottom: PasSpacing.standard),
          child: _AddMenu(
            id: id,
            choices: [
              (
                'add-if-$id',
                'If…',
                'Only when something happens',
                () => _change(() => line.steps.add(StepDraft(null, true))),
              ),
              (
                'add-next-$id',
                'Later…',
                'After a time, or once something changes',
                () => _change(() => line.steps.add(StepDraft())),
              ),
              if (!line.showNote && widget.allowNote)
                (
                  'add-instructions-$id',
                  widget.noteLabel,
                  'Shown above the remedies',
                  () => _change(() => line.showNote = true),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// A card of the line: white, with an edge of [rail]'s colour down its
  /// left when given.
  Widget _card({required Widget child, Color? rail, Key? key}) {
    final colors = context.pasColors;
    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: PasSpacing.compact),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.elevatedSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.divider),
      ),
      child: rail == null
          ? child
          : DecoratedBox(
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: rail, width: 4)),
              ),
              child: child,
            ),
    );
  }

  /// The ways of taking the step's groups use, by name ("Mixed",
  /// "Mixed, Or"): the step can't be taken so.
  static String? _groupJoins(StepDraft step) {
    const names = {
      Taken.together: 'And',
      Taken.alternately: 'Alternate',
      Taken.mixed: 'Mixed',
      Taken.either: 'Or',
    };
    final used = [
      for (final t in names.keys)
        if (step.remedies.any((r) => r.isGroup && r.groupTaken == t)) names[t]!,
    ];
    return used.isEmpty ? null : used.join(', ');
  }

  /// Something to add to the line: "+ If…".

  /// An If or a Later: a card of its own under a band of its colour, as
  /// on the protocol's page, saying when, with its own remedies.
  Widget _box(String id, StepDraft step, List<Product> products) {
    final colors = context.pasColors;
    final kind = step.isIf ? StepKind.ifThen : StepKind.later;
    final (ink, tint) = kind.colors(context);
    return _card(
      key: ValueKey('box-$id'),
      rail: ink,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: tint,
            padding: const EdgeInsets.fromLTRB(PasSpacing.standard, 6, 0, 6),
            child: Row(
              children: [
                Icon(kind.icon, size: 18, color: ink),
                const SizedBox(width: 6),
                Text(
                  step.isIf ? 'If' : 'Later',
                  style: PasTypography.bodyLarge.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: PasSpacing.compact),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: colors.elevatedSurface,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: step.isIf
                        ? RowTextField(
                            key: ValueKey('only-if-$id'),
                            controller: step.onlyIf,
                            placeholder: 'e.g. pain',
                            onChanged: (_) => widget.onChanged(),
                          )
                        : RowTextField(
                            key: ValueKey('after-$id'),
                            controller: step.after,
                            placeholder: 'When? e.g. after 3 days',
                            onChanged: (_) => widget.onChanged(),
                          ),
                  ),
                ),
                IconButton(
                  key: ValueKey('remove-step-$id'),
                  tooltip: step.isIf ? 'Remove this If' : 'Remove this Later',
                  icon: Icon(Icons.close, size: 20, color: ink),
                  onPressed: () => _change(() {
                    line.steps.remove(step);
                    step.dispose();
                  }),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PasSpacing.comfortable,
              0,
              PasSpacing.standard,
              PasSpacing.tight,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (line.checked && step.isIf && tidy(step.onlyIf.text).isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Say when an If applies, e.g. pain.',
                      style: PasTypography.caption.copyWith(
                        color: colors.error,
                      ),
                    ),
                  ),
                if (step.isIf && step.remedies.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'then take',
                      style: PasTypography.caption.copyWith(
                        color: ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                _stepBody(id, step, products, joins: true),
                if (line.checked &&
                    step.isIf &&
                    step.remedies.isEmpty &&
                    tidy(step.onlyIf.text).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Add a remedy to take if ${tidy(step.onlyIf.text)}.',
                      style: PasTypography.caption.copyWith(
                        color: colors.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The sheet for remedy [r] of [step]: its How often, change it, mix it
  /// with another of the step, separate a mix, or remove it.
  Future<void> _editRemedy(StepDraft step, int r) async {
    final remedy = step.remedies[r];
    final several = step.remedies.length > 1;
    final changed = await editRemedy(
      context,
      ref,
      remedy,
      ownFrequency: several,
      groupFrequency: orNull(step.frequency.text),
      // A group needs one remedy left outside it: grouping them all is
      // Taken. A group joins no other here: a mix goes inside one from
      // its remedy's Mix with….
      canGroup:
          step.remedies.where((o) => !o.isGroup).length > 2 && !remedy.isGroup,
    );
    if (changed == null || !mounted) return;
    if (identical(changed, groupRequested)) {
      await _group(step, from: r);
      return;
    }
    _change(() {
      if (identical(changed, ungroupRequested)) {
        // A mix inside it stays one, unless the step is mixed: then its
        // remedies are the step's, as a mix in a mix is one mix.
        step.remedies
          ..removeAt(r)
          ..insertAll(r, [
            for (final o in remedy.ungroup())
              if (o.isGroup && step.taken == Taken.mixed) ...o.ungroup() else o,
          ]);
      } else if (identical(changed, notARemedy)) {
        step.remedies.removeAt(r);
      } else {
        step.remedies[r] = changed;
      }
    });
  }

  /// The sheet for remedy [p] of the group [r] of [step]: change it, take
  /// it out of the group (it then follows the group in the step), or
  /// remove it. A group left with one remedy is that remedy again.
  Future<void> _editPart(StepDraft step, int r, int p) async {
    final group = step.remedies[r];
    final part = group.parts[p];
    final changed = await editRemedy(
      context,
      ref,
      part,
      inGroup: true,
      // Together or either: each its own How often, if wanted. A mix is
      // one dose, and remedies that alternate share one.
      ownFrequency: group.timesEach,
      groupFrequency: group.frequency ?? orNull(step.frequency.text),
      canMix: _canMixIn(group, p),
    );
    if (changed == null || !mounted) return;
    if (identical(changed, mixRequested)) {
      await _mixIn(step, r, p);
      return;
    }
    _change(() {
      if (identical(changed, takeOutRequested)) {
        step.remedies
          ..[r] = group.withoutPart(p)
          ..insert(r + 1, part);
      } else if (identical(changed, notARemedy)) {
        step.remedies[r] = group.withoutPart(p);
      } else {
        step.remedies[r] = group.withPart(p, changed);
      }
    });
  }

  /// Whether remedy [p] of [group] can be mixed with others of it, as one
  /// side of the group: a group not mixed itself, with a remedy to mix
  /// with and one left beside the mix.
  static bool _canMixIn(StepRemedy group, int p) =>
      group.groupTaken != Taken.mixed &&
      !group.parts[p].isGroup &&
      group.parts.where((o) => !o.isGroup).length > 2;

  /// Mix with…: remedy [p] of the group [r] mixed with those ticked, the
  /// mix one side of the group, where [p] was.
  Future<void> _mixIn(StepDraft step, int r, int p) async {
    final group = step.remedies[r];
    final chosen = await showSheet<(Set<int>, Taken)>(
      context: context,
      builder: (context) => _GroupSheet(
        remedy: group.parts[p],
        others: [
          for (final (i, o) in group.parts.indexed)
            if (i != p && !o.isGroup) (i, o),
        ],
        choices: const {Taken.mixed},
        // At least one beside the mix.
        most: group.parts.length - 2,
      ),
    );
    if (chosen == null || !mounted) return;
    final picked = chosen.$1;
    _change(() {
      final parts = group.parts;
      final mix = StepRemedy.group([
        parts[p],
        for (final i in picked.toList()..sort()) parts[i],
      ], Taken.mixed);
      step.remedies[r] = StepRemedy.group(
        [
          for (final (i, o) in parts.indexed)
            if (i == p) mix else if (!picked.contains(i)) o,
        ],
        group.groupTaken,
        frequency: group.frequency,
      );
    });
  }

  /// The menu of the mix [p] inside the group [r]: its How often (if the
  /// group times each), Separate (its remedies back into the group), or
  /// Remove.
  Future<void> _editMix(StepDraft step, int r, int p) async {
    final group = step.remedies[r];
    final mix = group.parts[p];
    final changed = await editRemedy(
      context,
      ref,
      mix,
      ownFrequency: group.timesEach,
      groupFrequency: group.frequency ?? orNull(step.frequency.text),
    );
    if (changed == null || !mounted) return;
    _change(() {
      if (identical(changed, ungroupRequested)) {
        step.remedies[r] = StepRemedy.group(
          [
            for (final (i, o) in group.parts.indexed)
              if (i == p)
                for (final m in mix.parts) m.withFrequency(mix.frequency)
              else
                o,
          ],
          group.groupTaken,
          frequency: group.frequency,
        );
      } else if (identical(changed, notARemedy)) {
        step.remedies[r] = group.withoutPart(p);
      } else {
        step.remedies[r] = group.withPart(p, changed);
      }
    });
  }

  /// The sheet for remedy [m] of the mix [p] inside the group [r]: change
  /// it, take it out of the mix (it then follows the mix in the group), or
  /// remove it. A mix left with one remedy is that remedy again.
  Future<void> _editMixed(StepDraft step, int r, int p, int m) async {
    final group = step.remedies[r];
    final mix = group.parts[p];
    final mixed = mix.parts[m];
    final changed = await editRemedy(context, ref, mixed, inGroup: true);
    if (changed == null || !mounted) return;
    _change(() {
      final parts = [...group.parts];
      if (identical(changed, takeOutRequested)) {
        parts
          ..[p] = mix.withoutPart(m)
          ..insert(p + 1, mixed);
      } else if (identical(changed, notARemedy)) {
        parts[p] = mix.withoutPart(m);
      } else {
        parts[p] = mix.withPart(m, changed);
      }
      step.remedies[r] = StepRemedy.group(
        parts,
        group.groupTaken,
        frequency: group.frequency,
      );
    });
  }

  /// Whether some of [step]'s remedies can be grouped: two or more, with
  /// one left outside (grouping them all is Taken), none a group already
  /// (a mix goes inside one from its remedy's Mix with…).
  static bool _canGroup(StepDraft step) =>
      step.remedies.where((o) => !o.isGroup).length > 2;

  /// Group with…: from remedy [from] (tapped), or, from "Group…", any of
  /// the step's remedies; then how the group is taken.
  Future<void> _group(StepDraft step, {int? from}) async {
    final others = [
      for (final (i, o) in step.remedies.indexed)
        if (i != from && !o.isGroup) (i, o),
    ];
    final chosen = await showSheet<(Set<int>, Taken)>(
      context: context,
      builder: (context) => _GroupSheet(
        remedy: from == null ? null : step.remedies[from],
        others: others,
        // Never as the step is: that is no group (or, for Alternate,
        // another thing), and the step keeps its join.
        choices: {
          Taken.mixed,
          Taken.together,
          Taken.either,
          Taken.alternately,
        }.difference({step.taken}),
        // At least one must stay outside.
        most: step.remedies.length - (from == null ? 1 : 2),
      ),
    );
    if (chosen == null || !mounted) return;
    final (picked, taken) = chosen;
    final first = from ?? (picked.toList()..sort()).first;
    final rest = {...picked}..remove(first);
    _change(() {
      step.remedies[first] = step.remedies[first].groupWith([
        for (final i in rest.toList()..sort()) step.remedies[i],
      ], taken);
      for (final i in rest.toList()..sort((a, b) => b - a)) {
        step.remedies.removeAt(i);
      }
    });
  }

  Widget _stepBody(
    String id,
    StepDraft step,
    List<Product> products, {
    required bool joins,
  }) {
    final colors = context.pasColors;
    final several = step.remedies.length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (r, remedy) in step.remedies.indexed) ...[
          // How they are taken, in words, as on the protocol's page.
          if (r > 0) JoinRule(step.taken),
          if (remedy.isGroup)
            GroupBox(
              key: ValueKey('group-$id-$r'),
              taken: remedy.groupTaken,
              count: remedy.parts.length,
              // The group as a whole: its How often, Separate, Remove.
              menuKey: ValueKey('group-menu-$id-$r'),
              onMenu: () => _editRemedy(step, r),
              // The group's own, or each of its remedies' under them.
              frequency: several && !remedy.partsTimed
                  ? remedy.frequency
                  : null,
              frequencyKey: ValueKey('group-frequency-$id-$r'),
              children: [
                for (final (p, part) in remedy.parts.indexed) ...[
                  if (p > 0) JoinRule(remedy.groupTaken, inGroup: true),
                  if (part.isGroup)
                    // A mix as one side of the group: its own small box.
                    GroupBox(
                      key: ValueKey('group-$id-$r-$p'),
                      taken: part.groupTaken,
                      count: part.parts.length,
                      nested: true,
                      menuKey: ValueKey('group-menu-$id-$r-$p'),
                      onMenu: () => _editMix(step, r, p),
                      frequency: remedy.partsTimed ? part.frequency : null,
                      frequencyKey: ValueKey('group-frequency-$id-$r-$p'),
                      children: [
                        for (final (m, mixed) in part.parts.indexed) ...[
                          if (m > 0) JoinRule(part.groupTaken, inGroup: true),
                          RemedyRow(
                            key: ValueKey('remedy-$id-$r-$p-$m'),
                            check: checkRemedy(mixed, products),
                            onTap: () => _editMixed(step, r, p, m),
                          ),
                        ],
                      ],
                    )
                  else
                    RemedyRow(
                      key: ValueKey('remedy-$id-$r-$p'),
                      check: checkRemedy(part, products),
                      frequency: remedy.partsTimed ? part.frequency : null,
                      // One remedy of it: change it, take it out, remove it.
                      onTap: () => _editPart(step, r, p),
                    ),
                ],
              ],
            )
          else
            RemedyRow(
              key: ValueKey('remedy-$id-$r'),
              check: checkRemedy(remedy, products),
              frequency: several ? remedy.frequency : null,
              onTap: () => _editRemedy(step, r),
            ),
        ],
        Padding(
          padding: const EdgeInsets.only(top: PasSpacing.compact),
          child: RemedyAdder(
            key: ValueKey('remedy-adder-$id'),
            id: id,
            controller: step.entry,
            products: products,
            first: step.remedies.isEmpty,
            label: step.isIf && step.remedies.isEmpty ? 'Then take' : null,
            onAdd: (remedy) => _change(() {
              if (!step.remedies.any((r) => r.key == remedy.key)) {
                step.remedies.add(remedy);
              }
            }),
          ),
        ),
        // In view, so grouping is found without tapping a remedy first.
        if (_canGroup(step))
          AddRow(
            key: ValueKey('group-open-$id'),
            label: 'Group…',
            icon: Icons.group_work_outlined,
            inset: 0,
            onTap: () => _group(step),
          ),
        if (joins && several)
          Padding(
            padding: const EdgeInsets.only(top: PasSpacing.standard),
            // The label above, so each choice has the width to stay on
            // one line.
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TakenLabel('Taken', key: ValueKey('taken-label-$id')),
                SizedBox(
                  width: double.infinity,
                  // None chosen while the source did not say how.
                  child: CupertinoSlidingSegmentedControl<Taken>(
                    key: ValueKey('taken-$id'),
                    groupValue: step.taken == Taken.unstated
                        ? null
                        : step.taken,
                    // A group's own join is not the step's: shown, greyed.
                    disabledChildren: {
                      for (final r in step.remedies)
                        if (r.isGroup) r.groupTaken,
                    },
                    children: {
                      for (final (taken, label, key) in const [
                        (Taken.together, 'And', 'join-together'),
                        (Taken.alternately, 'Alternate', 'join-alternately'),
                        (Taken.mixed, 'Mixed', 'join-mixed'),
                        (Taken.either, 'Or', 'join-either'),
                      ])
                        taken: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            key: ValueKey(key),
                            maxLines: 1,
                            softWrap: false,
                          ),
                        ),
                    },
                    onValueChanged: (taken) {
                      if (taken != null) _change(() => step.taken = taken);
                    },
                  ),
                ),
                if (_groupJoins(step) case final used? when used.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: PasSpacing.tight),
                    child: Text(
                      step.remedies.where((r) => r.isGroup).length == 1
                          ? 'Used by the group: $used.'
                          : 'Used by the groups: $used.',
                      key: ValueKey('taken-used-$id'),
                      style: PasTypography.caption.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: PasSpacing.tight),
        // One How often for all, or each remedy's own: never both.
        if (step.eachOwnFrequency)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: ValueKey('frequency-one-for-all-$id'),
              icon: const Icon(Icons.merge_type, size: 18),
              label: const Text('One How often for all'),
              onPressed: () => _oneForAll(step),
            ),
          )
        else
          FrequencyField(
            key: ValueKey('frequency-$id'),
            controller: step.frequency,
            onChanged: widget.onChanged,
            label: several ? 'How often, for all' : 'How often',
            // Only while typing here, where it is wanted.
            hint: several ? 'To give one remedy its own, tap it.' : null,
          ),
      ],
    );
  }
}

/// "Taken" over its choices, with ⓘ: tapped, a sheet says what each
/// way of taking means. The icon is small; its tap area is full size.
class TakenLabel extends StatelessWidget {
  const TakenLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Row(
      children: [
        Text(
          text,
          style: PasTypography.bodySmall.copyWith(color: colors.conclusionText),
        ),
        IconButton(
          key: const ValueKey('taken-info'),
          tooltip: 'What these mean',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 44, height: 44),
          icon: Icon(Icons.info_outline, size: 18, color: colors.primaryAction),
          onPressed: () => showTakenMeanings(context),
        ),
      ],
    );
  }
}

/// Group with…: tick the remedies to group with [remedy] and say how they
/// are taken. Returns the ticked indexes and the way, or null.
class _GroupSheet extends StatefulWidget {
  const _GroupSheet({
    required this.remedy,
    required this.others,
    required this.choices,
    required this.most,
  });

  /// The remedy tapped, grouped with those ticked; null from "Group…",
  /// where two or more are ticked.
  final StepRemedy? remedy;
  final List<(int, StepRemedy)> others;
  final Set<Taken> choices;
  final int most;

  @override
  State<_GroupSheet> createState() => _GroupSheetState();
}

class _GroupSheetState extends State<_GroupSheet> {
  final _picked = <int>{};
  // One way only (Mix with…): already chosen.
  late Taken? _taken = widget.choices.length == 1
      ? widget.choices.single
      : null;
  bool get _mixOnly => widget.choices.length == 1;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final tooMany = _picked.length > widget.most;
    final least = widget.remedy == null ? 2 : 1;
    final ready = _picked.length >= least && !tooMany && _taken != null;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(PasSpacing.comfortable),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.remedy == null
                  ? 'Group remedies'
                  : _mixOnly
                  ? 'Mix ${widget.remedy!.label} with'
                  : 'Group ${widget.remedy!.label} with',
              textAlign: TextAlign.center,
              style: PasTypography.title.copyWith(color: colors.evidenceText),
            ),
            const SizedBox(height: PasSpacing.compact),
            for (final (i, o) in widget.others)
              CheckboxListTile(
                key: ValueKey('group-choice-$i'),
                value: _picked.contains(i),
                title: Text(o.label),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                onChanged: (on) =>
                    setState(() => on! ? _picked.add(i) : _picked.remove(i)),
              ),
            if (tooMany)
              Text(
                _mixOnly
                    ? 'Leave at least one remedy beside the mix.'
                    : 'Leave at least one remedy out of the group.',
                key: const ValueKey('group-too-many'),
                style: PasTypography.bodySmall.copyWith(
                  color: colors.conclusionText,
                ),
              ),
            const SizedBox(height: PasSpacing.standard),
            if (!_mixOnly) ...[
              const TakenLabel(
                'Taken in the group',
                key: ValueKey('group-taken-label'),
              ),
              CupertinoSlidingSegmentedControl<Taken>(
                key: const ValueKey('group-taken'),
                groupValue: _taken,
                children: {
                  for (final (taken, label) in const [
                    (Taken.together, 'And'),
                    (Taken.alternately, 'Alternate'),
                    (Taken.mixed, 'Mixed'),
                    (Taken.either, 'Or'),
                  ])
                    if (widget.choices.contains(taken))
                      taken: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          key: ValueKey('group-taken-${taken.name}'),
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                },
                onValueChanged: (taken) => setState(() => _taken = taken),
              ),
            ],
            const SizedBox(height: PasSpacing.comfortable),
            FilledButton(
              key: const ValueKey('group-go'),
              onPressed: ready
                  ? () => Navigator.pop(context, (_picked, _taken!))
                  : null,
              child: Text(_mixOnly ? 'Mix' : 'Group'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Adds a remedy: type a name or shorthand ("bry 30"); choose a remedy and
/// its potency is a tap, the ones the user has first.
class RemedyAdder extends ConsumerStatefulWidget {
  const RemedyAdder({
    required this.id,
    required this.controller,
    required this.products,
    required this.onAdd,
    this.first = true,
    this.label,
    this.autofocus = false,
    super.key,
  });

  /// Ready to type in as soon as it shows.
  final bool autofocus;

  /// The field's label, in place of "Add a remedy".
  final String? label;

  final String id;
  final TextEditingController controller;
  final List<Product> products;
  final ValueChanged<StepRemedy> onAdd;

  /// No remedy yet: "Add a remedy" rather than "Add another".
  final bool first;

  @override
  ConsumerState<RemedyAdder> createState() => _RemedyAdderState();
}

class _RemedyAdderState extends ConsumerState<RemedyAdder> {
  /// The remedy chosen, waiting for its potency.
  String? _picked;

  /// Whether [_picked] is a remedy Aurum knows, rather than a name typed
  /// as it is ("Coffea tosta" before it was listed): that stays unsettled,
  /// as typed, with the potency tapped.
  bool _known = true;

  /// Opened from "+ Add remedy", once the step has one already.
  bool _open = false;

  void _add(StepRemedy remedy) {
    widget.onAdd(remedy);
    widget.controller.clear();
    setState(() {
      _picked = null;
      _open = false;
    });
  }

  /// What was typed: added at once with a potency, else its potency asked.
  void _typed(List<String> owned) {
    final text = widget.controller.text.trim();
    if (text.isEmpty) return;
    final remedy = StepRemedy.read(text, owned: owned);
    // A combination has no potency to choose: added as it is. Any other
    // name typed without one, known or not, has its potency asked.
    if (remedy.potency == null &&
        !remedy.isCombination &&
        !remedy.potencyToConfirm &&
        !remedy.eitherPotency) {
      setState(() {
        _picked = remedy.name ?? remedy.writtenName;
        _known = remedy.name != null;
      });
    } else {
      _add(remedy);
    }
  }

  /// The potencies the user has of [name], lowest first.
  List<Potency> _owned(String name) {
    final key = name.toLowerCase();
    final found = <String, Potency>{};
    for (final p in widget.products) {
      final potency = p.potency;
      if (potency == null) continue;
      if (p.name.toLowerCase() == key) found[potency.label] = potency;
    }
    return found.values.toList()
      ..sort((a, b) => a.dilutionExponent.compareTo(b.dilutionExponent));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final owned = ref.watch(ownNamesProvider);
    final picked = _picked;
    if (picked == null && !widget.first && !_open) {
      return AddRow(
        key: ValueKey('add-remedy-open-${widget.id}'),
        label: 'Add a remedy',
        inset: 0,
        onTap: () => setState(() => _open = true),
      );
    }
    if (picked == null) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: RemedyNameField(
              key: ValueKey('remedy-entry-${widget.id}'),
              controller: widget.controller,
              ownNames: owned,
              combinationNames: ref.watch(ownCombinationNamesProvider),
              makers: const [],
              markOwned: true,
              // Combination products Aurum knows, by name: ColdCalm.
              combinations: true,
              autofocus: _open || widget.autofocus,
              inRow: true,
              hint:
                  '${widget.label ?? (widget.first ? 'Add a remedy' : 'Another remedy')}, '
                  'e.g. bry 30',
              onName: (name) => setState(() {
                _picked = name;
                _known = true;
              }),
              onDraft: (draft) => draft.kind == ProductKind.combination
                  // A combination: the product, whole, with no potency.
                  ? _add(StepRemedy.read(draft.name))
                  : draft.potency == null
                  ? setState(() {
                      _picked = draft.name;
                      _known = true;
                    })
                  : _add(
                      StepRemedy(
                        written: '${draft.name} ${draft.potency!.label}',
                        name: draft.name,
                        potency: draft.potency,
                      ),
                    ),
            ),
          ),
          IconButton(
            key: ValueKey('add-remedy-${widget.id}'),
            tooltip: 'Add remedy',
            icon: Icon(Icons.add_circle_outline, color: colors.primaryAction),
            onPressed: () => _typed(owned),
          ),
        ],
      );
    }
    final have = _owned(picked);
    final haveLabels = {for (final p in have) p.label};
    StepRemedy at(Potency? potency) => StepRemedy(
      written: potency == null ? picked : '$picked ${potency.label}',
      name: _known ? picked : null,
      potency: potency,
    );
    return Container(
      key: ValueKey('potency-picker-${widget.id}'),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 10),
      decoration: BoxDecoration(
        border: Border.all(color: colors.primaryAction),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  picked,
                  style: PasTypography.bodyLarge.copyWith(
                    color: colors.evidenceText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('potency-cancel-${widget.id}'),
                tooltip: 'Choose another remedy',
                icon: Icon(Icons.close, size: 20, color: colors.conclusionText),
                onPressed: () => setState(() => _picked = null),
              ),
            ],
          ),
          Text(
            have.isEmpty ? 'Potency' : 'Potency · green: you have it',
            style: PasTypography.caption.copyWith(
              color: colors.conclusionText,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              // Yours stand out, green with a dot and said in words, but
              // none is chosen until tapped: a tap adds that one.
              for (final p in have)
                ActionChip(
                  key: ValueKey('potency-${widget.id}-${p.label}'),
                  tooltip: 'You have ${p.label}',
                  backgroundColor: context.aurum.heldTint,
                  side: BorderSide.none,
                  avatar: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: context.aurum.held,
                      shape: BoxShape.circle,
                    ),
                  ),
                  label: Text(
                    p.label,
                    style: TextStyle(color: context.aurum.held),
                  ),
                  onPressed: () => _add(at(p)),
                ),
              for (final label in potencyChips)
                if (!haveLabels.contains(label))
                  ActionChip(
                    key: ValueKey('potency-${widget.id}-$label'),
                    label: Text(label),
                    onPressed: () => _add(at(Potency.tryParse(label))),
                  ),
              ActionChip(
                key: ValueKey('potency-${widget.id}-other'),
                label: const Text('Other…'),
                onPressed: () async {
                  final typed = await askText(
                    context,
                    title: 'Potency',
                    hint: 'e.g. 10M, LM1, 3X',
                    action: 'Add',
                  );
                  final potency = Potency.tryParse(typed ?? '');
                  if (potency != null) _add(at(potency));
                },
              ),
              ActionChip(
                key: ValueKey('potency-${widget.id}-any'),
                label: const Text('Any'),
                onPressed: () => _add(at(null)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// How often: any words, with suggestions offered as the user taps in.
class FrequencyField extends StatefulWidget {
  const FrequencyField({
    required this.controller,
    required this.onChanged,
    this.label = 'How often',
    this.hint,
    super.key,
  });

  final TextEditingController controller;
  final VoidCallback onChanged;
  final String label;

  /// Shown under the field while it is being typed in.
  final String? hint;

  @override
  State<FrequencyField> createState() => _FrequencyFieldState();
}

/// Under How often, how [text] will read on the protocol page when it
/// has shorthand ("Reads as: every 3 hours"), and which words Aurum cannot
/// spell out, so the writer can write them out for someone new to them.
class FrequencyReading extends StatelessWidget {
  const FrequencyReading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final spelled = spellOut(text);
    final unknown = unknownShorthandIn(text);
    if (spelled == text && unknown.isEmpty) return const SizedBox.shrink();
    final quoted = unknown.map((w) => '“$w”').join(', ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PasSpacing.comfortable,
        0,
        PasSpacing.comfortable,
        PasSpacing.compact,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (spelled != text)
            Text(
              'Reads as: $spelled',
              key: const ValueKey('frequency-reads-as'),
              style: PasTypography.bodySmall.copyWith(
                color: colors.conclusionText,
              ),
            ),
          if (unknown.isNotEmpty)
            Text(
              '$quoted ${unknown.length == 1 ? 'is' : 'are'} shown as '
              'typed: Aurum can’t spell ${unknown.length == 1 ? 'it' : 'them'} '
              'out. Write ${unknown.length == 1 ? 'it' : 'them'} in full if '
              'someone new will read this.',
              key: const ValueKey('frequency-unknown'),
              style: PasTypography.bodySmall.copyWith(
                color: colors.conclusionText,
              ),
            ),
        ],
      ),
    );
  }
}

class _FrequencyFieldState extends State<FrequencyField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focused);
  }

  void _focused() => setState(() {});

  @override
  void dispose() {
    _focus
      ..removeListener(_focused)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final onChanged = widget.onChanged;
    // A tap anywhere but a text field or the suggestions closes them (see
    // RowAutocomplete).
    return TextFieldTapRegion(
      onTapOutside: (_) => _focus.unfocus(),
      child: RawAutocomplete<String>(
        textEditingController: widget.controller,
        focusNode: _focus,
        optionsBuilder: (value) {
          final typed = value.text.trim().toLowerCase();
          return frequencySuggestions.where(
            (s) =>
                s.toLowerCase().startsWith(typed) && s.toLowerCase() != typed,
          );
        },
        onSelected: (_) => onChanged(),
        fieldViewBuilder: (context, c, focus, submit) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Field(
              label: widget.label,
              child: RowTextField(
                controller: c,
                focusNode: focus,
                placeholder: 'e.g. 2D, or 3 times daily',
                onChanged: (_) => onChanged(),
              ),
            ),
            if (widget.hint case final hint? when focus.hasFocus)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  PasSpacing.comfortable,
                  0,
                  PasSpacing.comfortable,
                  PasSpacing.tight,
                ),
                child: Text(
                  hint,
                  key: const ValueKey('frequency-hint'),
                  style: PasTypography.caption.copyWith(
                    color: colors.conclusionText,
                  ),
                ),
              ),
            // How it will read on the protocol page; and shorthand it
            // cannot spell out, which shows as typed.
            ValueListenableBuilder(
              valueListenable: c,
              builder: (context, value, _) => FrequencyReading(value.text),
            ),
          ],
        ),
        optionsViewBuilder: (context, onSelected, options) => Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 6,
            color: colors.elevatedSurface,
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260, maxWidth: 360),
              child: ListView(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                children: [
                  for (final option in options)
                    ListTile(
                      key: ValueKey('frequency-option-$option'),
                      dense: true,
                      title: Text(option),
                      onTap: () => onSelected(option),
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

/// A field in a line's card: a hairline above, its label on the left.
class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(height: 1, color: colors.divider),
        Row(
          children: [
            SizedBox(
              width: FormRow.labelWidth - PasSpacing.comfortable,
              child: Text(
                label,
                style: PasTypography.bodyLarge.copyWith(
                  color: colors.evidenceText,
                ),
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ],
    );
  }
}

/// "+ Add…" under a line: a menu of what can be added to it, each with a
/// line saying what it does, as an iOS pull-down menu has.
class _AddMenu extends StatelessWidget {
  const _AddMenu({required this.id, required this.choices});

  final String id;

  /// Key, title, what it does, and what choosing it does.
  final List<(String, String, String, VoidCallback)> choices;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return MenuAnchor(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(colors.elevatedSurface),
        elevation: const WidgetStatePropertyAll(8),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      ),
      menuChildren: [
        for (final (i, (key, title, does, onTap)) in choices.indexed) ...[
          if (i > 0) Divider(height: 1, color: colors.divider),
          MenuItemButton(
            key: ValueKey(key),
            onPressed: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 240, maxWidth: 280),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: PasSpacing.tight),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: PasTypography.bodyLarge.copyWith(
                        color: colors.evidenceText,
                      ),
                    ),
                    Text(
                      does,
                      style: PasTypography.caption.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
      builder: (context, controller, _) => AddRow(
        key: ValueKey('add-more-$id'),
        label: 'Add…',
        inset: 0,
        onTap: () => controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}
