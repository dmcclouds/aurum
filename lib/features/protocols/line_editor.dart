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
import '../../domain/remedy_finder.dart';
import '../../domain/text_normalize.dart';
import '../common/form_rows.dart';
import '../common/widgets.dart';
import '../product/remedy_name_field.dart';
import 'protocol_widgets.dart';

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
  StepDraft([ProtocolStep? step, bool written = false, bool isIf = false])
    : asWritten = step?.asWritten ?? written,
      text = TextEditingController(text: step?.text ?? ''),
      remedies = [...?step?.remedies],
      taken = step?.taken ?? Taken.together,
      frequency = TextEditingController(text: step?.frequency ?? ''),
      dose = TextEditingController(text: step?.dose ?? ''),
      onlyIf = TextEditingController(text: step?.onlyIf ?? ''),
      after = TextEditingController(text: step?.after ?? ''),
      note = TextEditingController(text: step?.note ?? ''),
      showDose = step?.dose != null,
      isIf = step?.onlyIf != null || isIf {
    settleFrequency();
  }

  /// Holds the user's own text, as written: see [ProtocolStep.written].
  final bool asWritten;
  final TextEditingController text;
  final List<StepRemedy> remedies;
  Taken taken;
  final TextEditingController frequency;
  final TextEditingController dose;
  final TextEditingController onlyIf;

  /// When a Later starts: "After 3 days".
  final TextEditingController after;

  /// A note on the step, from earlier versions: kept and shown, not offered.
  final TextEditingController note;
  final entry = TextEditingController();
  bool showDose;

  /// Taken only when [onlyIf] applies.
  final bool isIf;

  /// Each remedy has its own How often, so there is none for all. One or
  /// the other, never both: see [settleFrequency].
  bool get eachOwnFrequency =>
      remedies.length > 1 && remedies.any((r) => r.frequency != null);

  /// Keeps How often one for all, or each remedy's own. Once one remedy has
  /// its own, the others take the one for all as theirs and it goes. A
  /// remedy left on its own gives its How often to the step.
  void settleFrequency() {
    if (remedies.length == 1) {
      final own = remedies.single.frequency;
      if (own == null) return;
      if (frequency.text.trim().isEmpty) frequency.text = own;
      remedies[0] = remedies.single.withFrequency(null);
      return;
    }
    final group = orNull(frequency.text);
    if (group == null || !remedies.any((r) => r.frequency != null)) return;
    for (final (i, r) in remedies.indexed) {
      if (r.frequency == null) remedies[i] = r.withFrequency(group);
    }
    frequency.clear();
  }

  /// Back to one How often for all: [value], each remedy's own cleared.
  void oneFrequencyForAll(String? value) {
    for (final (i, r) in remedies.indexed) {
      remedies[i] = r.withFrequency(null);
    }
    frequency.text = value ?? '';
  }

  bool get isEmpty =>
      remedies.isEmpty &&
      [
        text,
        frequency,
        dose,
        onlyIf,
        after,
        note,
      ].every((c) => c.text.trim().isEmpty);

  /// Finds the remedies in the edited text again. Choices the user made
  /// stay (matched by what was written), remedies they added by hand stay,
  /// and one they said is not a remedy stays out.
  void refind(String before, Iterable<String> owned) {
    final foundBefore = {
      for (final r in findRemedies(before, owned: owned)) r.written,
    };
    final kept = {for (final r in remedies) r.written: r};
    final handAdded = [
      for (final r in remedies)
        if (!foundBefore.contains(r.written)) r,
    ];
    final dismissed = foundBefore.difference(kept.keys.toSet());
    final now = [
      for (final r in findRemedies(text.text, owned: owned))
        if (!dismissed.contains(r.written)) kept[r.written] ?? r,
    ];
    final keys = {for (final r in now) r.key};
    remedies
      ..clear()
      ..addAll(now)
      ..addAll(handAdded.where((r) => keys.add(r.key)));
  }

  ProtocolStep build() => asWritten && text.text.trim().isNotEmpty
      ? ProtocolStep.written(text.text.trim(), remedies: remedies)
      : ProtocolStep(
          taken: taken,
          // A remedy left on its own keeps its How often, as the step's.
          frequency:
              orNull(frequency.text) ??
              (remedies.length == 1 ? remedies.single.frequency : null),
          dose: orNull(dose.text),
          onlyIf: isIf ? tidy(onlyIf.text) : null,
          after: isIf ? null : orNull(after.text),
          // One remedy: its How often is the step's.
          remedies: remedies.length == 1
              ? [remedies.single.withFrequency(null)]
              : remedies,
          note: orNull(note.text),
        );

  void dispose() {
    for (final c in [text, frequency, dose, onlyIf, after, note, entry]) {
      c.dispose();
    }
  }
}

/// A line while it is edited: its steps, its own name and instructions.
class LineDraft {
  LineDraft([ProtocolLine? line])
    : label = TextEditingController(text: line?.label ?? ''),
      note = TextEditingController(text: line?.note ?? ''),
      showNote = line?.note != null,
      steps = [
        for (final step in line?.steps ?? const <ProtocolStep>[])
          StepDraft(step),
      ] {
    if (steps.isEmpty) steps.add(StepDraft());
  }

  /// Its own name ("Acute"), in place of "1st line".
  final TextEditingController label;

  /// How to take this line: its instructions.
  final TextEditingController note;
  bool showNote;
  final List<StepDraft> steps;

  /// Set when Save found a problem: the If boxes then say what they lack.
  bool checked = false;

  /// Whether its steps are the user's own text (imported).
  bool get isWritten => steps.any((step) => step.asWritten);

  /// What must be fixed before saving: an If needs what it is for and a
  /// remedy to take then. Null when nothing.
  String? get problem {
    for (final step in steps) {
      if (!step.isIf || step.asWritten) continue;
      final when = tidy(step.onlyIf.text);
      if (when.isEmpty) return 'Say when an If applies, e.g. pain.';
      if (step.remedies.isEmpty) return 'Add a remedy to take if $when.';
    }
    return null;
  }

  ProtocolLine build() => ProtocolLine(
    label: orNull(label.text),
    note: orNull(note.text),
    steps: [
      for (final step in steps)
        if (!step.isEmpty || step.isIf) step.build(),
    ],
  );

  void dispose() {
    label.dispose();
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
    this.allowNote = true,
    super.key,
  });

  final LineDraft line;

  /// Whether the line may have notes of its own: a protocol with one line
  /// has only the protocol's Notes. A note already there always shows.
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

  /// Back to one How often for all; asks first when the remedies' own
  /// differ, and keeps the first.
  Future<void> _oneForAll(StepDraft step) async {
    final own = {for (final r in step.remedies) ?r.frequency}.toList();
    if (own.length > 1) {
      final ok = await confirm(
        context,
        title: 'One How often for all?',
        message: 'Each remedy now has its own. All will take ${own.first}.',
        action: 'Use ${own.first}',
      );
      if (!ok || !mounted) return;
    }
    _change(() => step.oneFrequencyForAll(own.firstOrNull));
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
        Container(
          margin: const EdgeInsets.only(bottom: PasSpacing.standard),
          padding: const EdgeInsets.fromLTRB(
            PasSpacing.comfortable,
            PasSpacing.tight,
            PasSpacing.standard,
            0,
          ),
          decoration: BoxDecoration(
            color: colors.elevatedSurface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.divider),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (s, step) in line.steps.indexed)
                if (step.asWritten)
                  WrittenStepEditor(
                    key: ObjectKey(step),
                    id: '$id-$s',
                    step: step,
                    onChanged: widget.onChanged,
                    onRemove: line.steps.length > 1
                        ? () => _change(() {
                            line.steps.remove(step);
                            step.dispose();
                          })
                        : null,
                  )
                else if (s == 0 && !step.isIf)
                  _stepBody('$id-$s', step, products, joins: true)
                else
                  _box('$id-$s', step, products),
              if (line.showNote)
                _Field(
                  label: 'Notes',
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
              Divider(height: 1, color: colors.divider),
              // What can be added, on one row.
              Wrap(
                spacing: PasSpacing.generous,
                children: [
                  // The user's own text: more text, not structured steps.
                  if (line.isWritten)
                    _add('add-text-$id', '+ Add text', () {
                      line.steps.add(StepDraft(null, true));
                    })
                  else ...[
                    _add('add-if-$id', '+ If…', () {
                      line.steps.add(StepDraft(null, false, true));
                    }),
                    _add('add-next-$id', '+ Later…', () {
                      line.steps.add(StepDraft());
                    }),
                  ],
                  if (!line.showNote && widget.allowNote)
                    _add('add-instructions-$id', '+ Notes', () {
                      line.showNote = true;
                    }),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Something to add to the line: "+ If…".
  Widget _add(String key, String label, VoidCallback f) {
    final colors = context.pasColors;
    return InkWell(
      key: ValueKey(key),
      onTap: () => _change(f),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 46),
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          child: Text(
            label,
            style: PasTypography.bodyLarge.copyWith(
              color: colors.primaryAction,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  /// An If or a Later: its own remedies, hanging off a thin rule in the
  /// line's card.
  Widget _box(String id, StepDraft step, List<Product> products) {
    final colors = context.pasColors;
    return Container(
      key: ValueKey('box-$id'),
      margin: const EdgeInsets.only(
        top: PasSpacing.compact,
        bottom: PasSpacing.compact,
      ),
      padding: const EdgeInsets.only(left: PasSpacing.standard),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: colors.systemTint, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              BoxTag(step.isIf ? 'If' : 'Later'),
              const SizedBox(width: PasSpacing.compact),
              if (step.isIf)
                Expanded(
                  child: RowTextField(
                    key: ValueKey('only-if-$id'),
                    controller: step.onlyIf,
                    placeholder: 'e.g. pain',
                    onChanged: (_) => widget.onChanged(),
                  ),
                )
              else
                Expanded(
                  child: RowTextField(
                    key: ValueKey('after-$id'),
                    controller: step.after,
                    placeholder: 'When? e.g. after 3 days',
                    onChanged: (_) => widget.onChanged(),
                  ),
                ),
              IconButton(
                key: ValueKey('remove-step-$id'),
                tooltip: step.isIf ? 'Remove this If' : 'Remove this Later',
                icon: Icon(Icons.close, size: 20, color: colors.conclusionText),
                onPressed: () => _change(() {
                  line.steps.remove(step);
                  step.dispose();
                }),
              ),
            ],
          ),
          if (line.checked && step.isIf && tidy(step.onlyIf.text).isEmpty)
            Text(
              'Say when an If applies, e.g. pain.',
              style: PasTypography.caption.copyWith(color: colors.error),
            ),
          if (step.isIf && step.remedies.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6, right: 6),
              child: Text(
                'then take',
                style: PasTypography.caption.copyWith(
                  color: colors.conclusionText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: _stepBody(id, step, products, joins: true),
          ),
          if (line.checked &&
              step.isIf &&
              step.remedies.isEmpty &&
              tidy(step.onlyIf.text).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Add a remedy to take if ${tidy(step.onlyIf.text)}.',
                style: PasTypography.caption.copyWith(color: colors.error),
              ),
            ),
        ],
      ),
    );
  }

  Widget _stepBody(
    String id,
    StepDraft step,
    List<Product> products, {
    required bool joins,
  }) {
    if (step.asWritten) {
      return WrittenStepEditor(
        id: id,
        step: step,
        onChanged: widget.onChanged,
        onRemove: line.steps.length > 1
            ? () => _change(() {
                line.steps.remove(step);
                step.dispose();
              })
            : null,
      );
    }
    final colors = context.pasColors;
    final several = step.remedies.length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (r, remedy) in step.remedies.indexed) ...[
          if (r > 0) Divider(height: 1, indent: 64, color: colors.divider),
          RemedyRow(
            key: ValueKey('remedy-$id-$r'),
            check: checkRemedy(remedy, products),
            frequency: several ? remedy.frequency : null,
            onTap: () async {
              final changed = await editRemedy(
                context,
                ref,
                remedy,
                ownFrequency: several,
                groupFrequency: orNull(step.frequency.text),
              );
              if (changed == null) return;
              _change(() {
                if (identical(changed, notARemedy)) {
                  step.remedies.removeAt(r);
                } else {
                  step.remedies[r] = changed;
                }
              });
            },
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
        if (joins && several)
          Padding(
            padding: const EdgeInsets.only(top: PasSpacing.standard),
            // The label above, so each choice has the width to stay on
            // one line.
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Taken',
                  style: PasTypography.bodySmall.copyWith(
                    color: colors.conclusionText,
                  ),
                ),
                const SizedBox(height: PasSpacing.tight),
                SizedBox(
                  width: double.infinity,
                  // None chosen while the source did not say how.
                  child: CupertinoSlidingSegmentedControl<Taken>(
                    key: ValueKey('taken-$id'),
                    groupValue: step.taken == Taken.unstated
                        ? null
                        : step.taken,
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
          ),
        // Amounts go in How often now; one saved before still shows.
        if (step.showDose)
          _Field(
            label: 'Amount',
            child: RowTextField(
              key: ValueKey('dose-$id'),
              controller: step.dose,
              onChanged: (_) => widget.onChanged(),
            ),
          ),
        if (step.note.text.isNotEmpty)
          _Field(
            label: 'Note',
            child: RowTextField(
              key: ValueKey('note-$id'),
              controller: step.note,
              onChanged: (_) => widget.onChanged(),
            ),
          ),
      ],
    );
  }
}

/// "If" or "Later": what a box in a line is.
class BoxTag extends StatelessWidget {
  const BoxTag(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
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
    super.key,
  });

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
    if (remedy.potency == null && remedy.name != null) {
      setState(() => _picked = remedy.name);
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
              makers: const [],
              markOwned: true,
              autofocus: _open,
              inRow: true,
              hint:
                  '${widget.label ?? (widget.first ? 'Add a remedy' : 'Another remedy')}, '
                  'e.g. bry 30',
              onName: (name) => setState(() => _picked = name),
              onDraft: (draft) => draft.potency == null
                  ? setState(() => _picked = draft.name)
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
      name: picked,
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

/// A step of the user's own text (imported): the text to edit freely,
/// and the remedies found in it, found again as they type.
class WrittenStepEditor extends ConsumerStatefulWidget {
  const WrittenStepEditor({
    required this.id,
    required this.step,
    required this.onChanged,
    this.onRemove,
    super.key,
  });

  final String id;
  final StepDraft step;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;

  @override
  ConsumerState<WrittenStepEditor> createState() => _WrittenStepEditorState();
}

class _WrittenStepEditorState extends ConsumerState<WrittenStepEditor> {
  /// The text as it was before the latest change. Set in initState, not
  /// lazily: a lazy read would come after the change.
  late String _before;

  @override
  void initState() {
    super.initState();
    _before = widget.step.text.text;
  }

  void _change(VoidCallback f) {
    setState(f);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final step = widget.step;
    final id = widget.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: PasSpacing.compact),
        TextField(
          key: ValueKey('step-text-$id'),
          controller: step.text,
          minLines: 2,
          maxLines: 12,
          keyboardType: TextInputType.multiline,
          decoration: const InputDecoration(labelText: 'As written'),
          onChanged: (text) {
            final before = _before;
            _before = text;
            _change(() => step.refind(before, ref.read(ownNamesProvider)));
          },
        ),
        const SizedBox(height: PasSpacing.compact),
        Text(
          step.remedies.isEmpty ? 'No remedies found' : 'Remedies found',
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
            for (final (r, remedy) in step.remedies.indexed)
              RemedyChip(
                key: ValueKey('remedy-$id-$r'),
                check: checkRemedy(remedy, products),
                onTap: () async {
                  final changed = await editRemedy(context, ref, remedy);
                  if (changed == null) return;
                  _change(() {
                    if (identical(changed, notARemedy)) {
                      step.remedies.removeAt(r);
                    } else {
                      step.remedies[r] = changed;
                    }
                  });
                },
              ),
            ActionChip(
              key: ValueKey('add-missed-$id'),
              avatar: const Icon(Icons.add, size: 16),
              label: const Text('Add a remedy it missed'),
              onPressed: () async {
                final remedy = await askNewRemedy(context, ref);
                if (remedy == null) return;
                _change(() {
                  if (!step.remedies.any((r) => r.key == remedy.key)) {
                    step.remedies.add(remedy);
                  }
                });
              },
            ),
          ],
        ),
        if (widget.onRemove != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: ValueKey('remove-step-$id'),
              onPressed: widget.onRemove,
              child: Text('Remove', style: TextStyle(color: colors.error)),
            ),
          ),
      ],
    );
  }
}

/// How often: any words, with suggestions offered as the user taps in.
class FrequencyField extends StatefulWidget {
  const FrequencyField({
    required this.controller,
    required this.onChanged,
    this.label = 'How often',
    super.key,
  });

  final TextEditingController controller;
  final VoidCallback onChanged;
  final String label;

  @override
  State<FrequencyField> createState() => _FrequencyFieldState();
}

class _FrequencyFieldState extends State<FrequencyField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final onChanged = widget.onChanged;
    return RawAutocomplete<String>(
      textEditingController: widget.controller,
      focusNode: _focus,
      optionsBuilder: (value) {
        final typed = value.text.trim().toLowerCase();
        return frequencySuggestions.where(
          (s) => s.toLowerCase().startsWith(typed) && s.toLowerCase() != typed,
        );
      },
      onSelected: (_) => onChanged(),
      fieldViewBuilder: (context, c, focus, submit) => _Field(
        label: widget.label,
        child: RowTextField(
          controller: c,
          focusNode: focus,
          placeholder: 'e.g. 2D, or 3 times daily',
          onChanged: (_) => onChanged(),
        ),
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
