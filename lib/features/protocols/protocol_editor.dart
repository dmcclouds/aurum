import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../application/protocol_service.dart';
import '../../domain/product.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_check.dart';
import '../../domain/protocol_search.dart';
import '../../domain/remedy_finder.dart';
import '../../domain/text_normalize.dart';
import '../common/widgets.dart';
import '../paywall/paywall.dart';
import '../product/remedy_name_field.dart';
import 'protocol_widgets.dart';

/// Opens a new protocol, first offering Pro if the free
/// limit is reached.
Future<void> startNewProtocol(
  BuildContext context,
  WidgetRef ref, {
  String? condition,
}) async {
  final service = ref.read(protocolServiceProvider);
  if (!await service.canAddOne()) {
    if (!context.mounted) return;
    final choice = await showPaywall(context);
    if (choice != PaywallResult.unlocked || !context.mounted) return;
  }
  if (!context.mounted) return;
  await context.push(
    condition == null
        ? '/protocol-new'
        : '/protocol-new?for=${Uri.encodeQueryComponent(condition)}',
  );
}

/// Suggestions for How often: they fill the field, which takes anything.
const frequencySuggestions = [
  'Every 15 minutes',
  'Every hour',
  'Twice daily',
  '3 times daily',
  'As needed',
];

/// Adds a protocol, or edits [protocolId].
class ProtocolEditorScreen extends ConsumerStatefulWidget {
  const ProtocolEditorScreen({this.protocolId, this.initialFor, super.key});

  final String? protocolId;

  /// What a new protocol is for, when started from another one's
  /// "Add another for…".
  final String? initialFor;

  @override
  ConsumerState<ProtocolEditorScreen> createState() =>
      _ProtocolEditorScreenState();
}

class _StepDraft {
  _StepDraft([ProtocolStep? step, bool written = false])
    : asWritten = step?.asWritten ?? written,
      text = TextEditingController(text: step?.text ?? ''),
      remedies = [...?step?.remedies],
      taken = step?.taken ?? Taken.together,
      frequency = TextEditingController(text: step?.frequency ?? ''),
      dose = TextEditingController(text: step?.dose ?? ''),
      onlyIf = TextEditingController(text: step?.onlyIf ?? ''),
      note = TextEditingController(text: step?.note ?? ''),
      showDose = step?.dose != null,
      showOnlyIf = step?.onlyIf != null,
      showNote = step?.note != null;

  /// Holds the user's own text, as written: see [ProtocolStep.written].
  final bool asWritten;
  final TextEditingController text;
  final List<StepRemedy> remedies;
  Taken taken;
  final TextEditingController frequency;
  final TextEditingController dose;
  final TextEditingController onlyIf;
  final TextEditingController note;
  final entry = TextEditingController();
  bool showDose;
  bool showOnlyIf;
  bool showNote;

  bool get isEmpty =>
      remedies.isEmpty &&
      [text, frequency, dose, onlyIf, note].every((c) => c.text.trim().isEmpty);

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
          remedies: remedies,
          taken: taken,
          frequency: _orNull(frequency.text),
          dose: _orNull(dose.text),
          onlyIf: _orNull(onlyIf.text),
          note: _orNull(note.text),
        );

  void dispose() {
    for (final c in [text, frequency, dose, onlyIf, note, entry]) {
      c.dispose();
    }
  }
}

class _LineDraft {
  _LineDraft([ProtocolLine? line])
    : label = TextEditingController(text: line?.label ?? ''),
      note = TextEditingController(text: line?.note ?? ''),
      showLabel = line?.label != null,
      showNote = line?.note != null,
      steps = [
        for (final step in line?.steps ?? const <ProtocolStep>[])
          _StepDraft(step),
      ] {
    if (steps.isEmpty) steps.add(_StepDraft());
  }

  /// Its own heading ("Acute"), in place of "1st line".
  final TextEditingController label;
  final TextEditingController note;
  bool showLabel;
  bool showNote;
  final List<_StepDraft> steps;

  /// Whether its steps are the user's own text (imported).
  bool get isWritten => steps.any((step) => step.asWritten);

  void dispose() {
    label.dispose();
    note.dispose();
    for (final step in steps) {
      step.dispose();
    }
  }
}

String? _orNull(String text) {
  final t = tidy(text);
  return t.isEmpty ? null : t;
}

class _ProtocolEditorScreenState extends ConsumerState<ProtocolEditorScreen> {
  final _condition = TextEditingController();
  final _name = TextEditingController();
  final _source = TextEditingController();

  /// Other names for the condition, shared by all its protocols.
  List<String> _alsoCalled = [];

  /// The other names when the editor opened: saving changes them for the
  /// condition's other protocols only if the user changed them.
  List<String> _alsoCalledBefore = const [];
  List<String> _tags = [];
  final _notes = TextEditingController();
  final _lines = <_LineDraft>[_LineDraft()];
  Protocol? _original;
  bool _loaded = false;

  /// Lines are options to choose between, not tried in order.
  bool _chooseOne = false;
  bool _changed = false;
  String? _conditionError;

  bool get _editing => widget.protocolId != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = widget.protocolId;
    final all = await ref.read(repositoryProvider).protocols();
    if (id == null && widget.initialFor != null) {
      _condition.text = widget.initialFor!;
      _alsoCalled = alsoCalledForConditions([widget.initialFor!], all);
    }
    if (id != null) {
      final protocol = await ref.read(repositoryProvider).protocol(id);
      if (protocol != null) {
        _original = protocol;
        _condition.text = protocol.conditions.join(', ');
        _name.text = protocol.name ?? '';
        _source.text = protocol.source ?? '';
        _alsoCalled = alsoCalledFor(protocol, all);
        _tags = [...protocol.tags];
        _notes.text = protocol.notes ?? '';
        _chooseOne = protocol.chooseOne;
        for (final line in _lines) {
          line.dispose();
        }
        _lines
          ..clear()
          ..addAll(protocol.lines.map(_LineDraft.new));
      }
    }
    _alsoCalledBefore = [..._alsoCalled];
    if (mounted) setState(() => _loaded = true);
  }

  /// Adds names typed or pasted with commas between them as each its own.
  void _addAlsoCalled(String typed) => setState(() {
    for (final n in typed.split(RegExp('[,;]'))) {
      final name = n.trim();
      if (name.isNotEmpty &&
          !_alsoCalled.any((a) => a.toLowerCase() == name.toLowerCase())) {
        _alsoCalled = [..._alsoCalled, name];
      }
    }
    _changed = true;
  });

  @override
  void dispose() {
    for (final c in [_condition, _name, _source, _notes]) {
      c.dispose();
    }
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  void _touch() {
    if (!_changed) setState(() => _changed = true);
  }

  List<String> _split(String text) => [
    for (final part in text.split(','))
      if (tidy(part).isNotEmpty) tidy(part),
  ];

  Future<void> _save() async {
    final conditions = _split(_condition.text);
    if (conditions.isEmpty) {
      setState(() => _conditionError = 'Add a condition, e.g. Fever.');
      return;
    }
    final lines = [
      for (final line in _lines)
        ProtocolLine(
          label: _orNull(line.label.text),
          note: _orNull(line.note.text),
          steps: [
            for (final step in line.steps)
              if (!step.isEmpty) step.build(),
          ],
        ),
    ].where((line) => line.steps.isNotEmpty).toList();
    final now = ref.read(clockProvider)().toUtc();
    final service = ref.read(protocolServiceProvider);
    final protocol = Protocol(
      id: _original?.id ?? service.newId(),
      conditions: conditions,
      name: _orNull(_name.text),
      alsoCalled: _alsoCalled,
      source: _orNull(_source.text),
      tags: _tags,
      notes: _orNull(_notes.text),
      lines: lines.isEmpty ? const [ProtocolLine(steps: [])] : lines,
      chooseOne: _chooseOne && lines.length > 1,
      createdAt: _original?.createdAt ?? now,
      updatedAt: now,
    );
    try {
      await service.save(protocol);
    } on ProtocolLimitReached {
      if (!mounted) return;
      final choice = await showPaywall(context);
      if (choice != PaywallResult.unlocked) return;
      await service.save(protocol);
    }
    // Other names belong to the condition: its other protocols get them too.
    if (_alsoCalled.join('|') != _alsoCalledBefore.join('|')) {
      for (final other in await ref.read(repositoryProvider).protocols()) {
        if (other.id != protocol.id && sameCondition(protocol, other)) {
          await service.save(other.copyWith(alsoCalled: _alsoCalled));
        }
      }
    }
    if (!mounted) return;
    showMessage(context, 'Saved');
    if (_editing) {
      context.pop();
    } else {
      context.pushReplacement('/protocol/${protocol.id}');
    }
  }

  Future<void> _cancel() async {
    if (!_changed) {
      context.pop();
      return;
    }
    final discard = await confirm(
      context,
      title: 'Discard changes?',
      action: 'Discard',
      cancelLabel: 'Keep editing',
      destructive: true,
    );
    if (discard && mounted) context.pop();
  }

  void _addRemedy(_StepDraft step, StepRemedy remedy) {
    setState(() {
      step.remedies.add(remedy);
      step.entry.clear();
      _changed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final protocols = ref.watch(protocolsProvider).value ?? const <Protocol>[];
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final ownNames = ref.watch(ownNamesProvider);
    final conditions = {for (final p in protocols) ...p.conditions}.toList()
      ..sort();

    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel();
      },
      child: Scaffold(
        backgroundColor: colors.pageGround,
        appBar: AppBar(
          leading: TextButton(
            key: const ValueKey('cancel'),
            onPressed: _cancel,
            child: const Text('Cancel'),
          ),
          leadingWidth: 88,
          title: Text(_editing ? 'Edit protocol' : 'New protocol'),
          actions: [
            TextButton(
              key: const ValueKey('save'),
              onPressed: _loaded ? _save : null,
              child: const Text('Save'),
            ),
          ],
        ),
        body: !_loaded
            ? const SizedBox.shrink()
            : ListView(
                padding: const EdgeInsets.fromLTRB(
                  PasSpacing.page,
                  PasSpacing.compact,
                  PasSpacing.page,
                  PasSpacing.section,
                ),
                children: [
                  Autocomplete<String>(
                    optionsBuilder: (value) {
                      final typed = value.text.trim().toLowerCase();
                      if (typed.isEmpty) return const [];
                      return conditions.where(
                        (c) =>
                            c.toLowerCase().startsWith(typed) &&
                            c.toLowerCase() != typed,
                      );
                    },
                    onSelected: (_) => _touch(),
                    fieldViewBuilder: (context, controller, focus, submit) {
                      if (controller.text != _condition.text &&
                          controller.text.isEmpty) {
                        controller.text = _condition.text;
                      }
                      return TextField(
                        key: const ValueKey('protocol-for'),
                        controller: controller,
                        focusNode: focus,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: (text) {
                          _condition.text = text;
                          _conditionError = null;
                          _touch();
                        },
                        decoration: InputDecoration(
                          labelText: 'Condition',
                          hintText: 'e.g. Fever',
                          errorText: _conditionError,
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: PasSpacing.standard),
                  TextField(
                    key: const ValueKey('protocol-name'),
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    onChanged: (_) => _touch(),
                    decoration: const InputDecoration(
                      labelText: 'Name (optional)',
                      hintText: 'e.g. Banerji, Dr. Lee, My notes',
                      helperText: 'Tells protocols for one condition apart',
                    ),
                  ),
                  const SizedBox(height: PasSpacing.comfortable),
                  // Only once there are two: one line needs no choice.
                  if (_lines.length > 1) ...[
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<bool>(
                        key: const ValueKey('lines-mode'),
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: false, label: Text('In order')),
                          ButtonSegment(value: true, label: Text('Choose one')),
                        ],
                        selected: {_chooseOne},
                        onSelectionChanged: (value) => setState(() {
                          _chooseOne = value.single;
                          _changed = true;
                        }),
                      ),
                    ),
                    const SizedBox(height: PasSpacing.standard),
                  ],
                  for (final (index, line) in _lines.indexed)
                    _lineCard(index, line, products, ownNames),
                  OutlinedButton.icon(
                    key: const ValueKey('add-line'),
                    onPressed: () => setState(() {
                      _lines.add(_LineDraft());
                      _changed = true;
                    }),
                    icon: const Icon(Icons.add),
                    label: Text(
                      _lines.length == 1
                          ? 'Add another line or option'
                          : _chooseOne
                          ? 'Add another option'
                          : 'Add a ${ordinal(_lines.length + 1)} line',
                    ),
                  ),
                  const SizedBox(height: PasSpacing.comfortable),
                  TextField(
                    key: const ValueKey('protocol-notes'),
                    controller: _notes,
                    minLines: 2,
                    maxLines: 8,
                    onChanged: (_) => _touch(),
                    decoration: const InputDecoration(labelText: 'Notes'),
                  ),
                  const SizedBox(height: PasSpacing.standard),
                  Text(
                    'Tags',
                    style: PasTypography.caption.copyWith(
                      color: context.pasColors.conclusionText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  PasTagInput(
                    key: const ValueKey('protocol-tags'),
                    selected: _tags,
                    suggestions: ref.watch(allTagsProvider),
                    hintText: 'e.g. kids, travel',
                    onAdd: (tag) => setState(() {
                      _tags = {..._tags, tag}.toList();
                      _changed = true;
                    }),
                    onRemove: (tag) => setState(() {
                      _tags = _tags.where((t) => t != tag).toList();
                      _changed = true;
                    }),
                  ),
                  const SizedBox(height: PasSpacing.standard),
                  ExpansionTile(
                    key: const ValueKey('more-details'),
                    tilePadding: EdgeInsets.zero,
                    initiallyExpanded:
                        _source.text.isNotEmpty || _alsoCalled.isNotEmpty,
                    title: const Text('More details'),
                    subtitle: const Text('Also called, source'),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Also called',
                          style: PasTypography.caption.copyWith(
                            color: context.pasColors.conclusionText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      // Outlined, unlike tags: names for the condition,
                      // not labels to sort by.
                      ChipTheme(
                        data: ChipTheme.of(context).copyWith(
                          backgroundColor: Colors.transparent,
                          side: BorderSide(
                            color: context.pasColors.primaryAction,
                          ),
                        ),
                        child: PasTagInput(
                          key: const ValueKey('protocol-also-called'),
                          selected: _alsoCalled,
                          suggestions: const [],
                          label: 'Another name',
                          submitTooltip: 'Add name',
                          hintText: 'e.g. Common cold',
                          onAdd: _addAlsoCalled,
                          onRemove: (name) => setState(() {
                            _alsoCalled = _alsoCalled
                                .where((a) => a != name)
                                .toList();
                            _changed = true;
                          }),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: ValueListenableBuilder(
                          valueListenable: _condition,
                          builder: (context, value, _) {
                            final first = value.text.split(',').first.trim();
                            return Text(
                              first.isEmpty
                                  ? 'Searchable. Shared by every protocol '
                                        'for this condition.'
                                  : 'Searchable. Shared by all $first '
                                        'protocols.',
                              key: const ValueKey('also-called-hint'),
                              style: PasTypography.caption.copyWith(
                                color: context.pasColors.conclusionText,
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: PasSpacing.standard),
                      TextField(
                        key: const ValueKey('protocol-source'),
                        controller: _source,
                        onChanged: (_) => _touch(),
                        decoration: const InputDecoration(
                          labelText: 'Source',
                          hintText: 'e.g. The Banerji Protocols, p. 60',
                        ),
                      ),
                      const SizedBox(height: PasSpacing.standard),
                    ],
                  ),
                ],
              ),
      ),
    );
  }

  Widget _lineCard(
    int index,
    _LineDraft line,
    List<Product> products,
    List<String> ownNames,
  ) {
    final colors = context.pasColors;
    final ownLabel = _orNull(line.label.text);
    final heading = _lines.length > 1
        ? (ownLabel ?? lineName(index, chooseOne: _chooseOne))
        : ownLabel;
    Widget lineField(
      String key,
      TextEditingController c,
      String label,
      String hint,
    ) => Padding(
      padding: const EdgeInsets.only(bottom: PasSpacing.compact),
      child: TextField(
        key: ValueKey('$key-$index'),
        controller: c,
        onChanged: (_) => setState(() => _changed = true),
        decoration: InputDecoration(labelText: label, hintText: hint),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: PasSpacing.standard),
      child: PasCard(
        key: ValueKey('line-$index'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (heading != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      heading,
                      style: PasTypography.bodyLarge.copyWith(
                        color: colors.evidenceText,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (_lines.length > 1)
                    IconButton(
                      key: ValueKey('remove-line-$index'),
                      tooltip: 'Remove this line',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => setState(() {
                        _lines.removeAt(index).dispose();
                        _changed = true;
                      }),
                    ),
                ],
              ),
            if (line.showLabel)
              lineField(
                'line-label',
                line.label,
                'Heading',
                'Instead of "${lineName(index, chooseOne: _chooseOne)}", '
                    'e.g. Acute',
              ),
            if (line.showNote)
              lineField(
                'line-note',
                line.note,
                'Line note',
                'e.g. Next line if no change in 2 days',
              ),
            for (final (s, step) in line.steps.indexed) ...[
              if (s > 0)
                Divider(height: PasSpacing.comfortable, color: colors.divider),
              _stepEditor('$index-$s', line, step, products, ownNames),
            ],
            Wrap(
              children: [
                if (line.isWritten)
                  TextButton.icon(
                    key: ValueKey('add-text-$index'),
                    onPressed: () => setState(() {
                      line.steps.add(_StepDraft(null, true));
                      _changed = true;
                    }),
                    icon: const Icon(Icons.add),
                    label: const Text('Add text'),
                  ),
                TextButton.icon(
                  key: ValueKey('add-step-$index'),
                  onPressed: () => setState(() {
                    line.steps.add(_StepDraft());
                    _changed = true;
                  }),
                  icon: const Icon(Icons.add),
                  label: const Text('Add a step'),
                ),
                if (!line.showLabel)
                  TextButton(
                    key: ValueKey('show-line-label-$index'),
                    onPressed: () => setState(() => line.showLabel = true),
                    child: const Text('+ Heading'),
                  ),
                if (!line.showNote)
                  TextButton(
                    key: ValueKey('show-line-note-$index'),
                    onPressed: () => setState(() => line.showNote = true),
                    child: const Text('+ Line note'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepEditor(
    String id,
    _LineDraft line,
    _StepDraft step,
    List<Product> products,
    List<String> ownNames,
  ) {
    final colors = context.pasColors;
    Widget optional(String label, TextEditingController c, String key) =>
        Padding(
          padding: const EdgeInsets.only(top: PasSpacing.compact),
          child: TextField(
            key: ValueKey('$key-$id'),
            controller: c,
            onChanged: (_) => _touch(),
            decoration: InputDecoration(labelText: label),
          ),
        );

    if (step.asWritten) return _writtenStepEditor(id, line, step, products);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (step.remedies.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (r, remedy) in step.remedies.indexed)
                InputChip(
                  key: ValueKey('remedy-$id-$r'),
                  avatar: Icon(switch (checkRemedy(remedy, products).holding) {
                    Holding.onHand => Icons.check,
                    Holding.otherPotency => Icons.swap_horiz,
                    Holding.notOnHand => Icons.add,
                    Holding.unclear => Icons.help_outline,
                  }, size: 16),
                  label: Text(remedy.label),
                  tooltip: 'Change remedy or potency',
                  onPressed: () async {
                    final changed = await editRemedy(context, ref, remedy);
                    if (changed == null) return;
                    setState(() {
                      if (identical(changed, notARemedy)) {
                        step.remedies.removeAt(r);
                      } else {
                        step.remedies[r] = changed;
                      }
                      _changed = true;
                    });
                  },
                  onDeleted: () => setState(() {
                    step.remedies.removeAt(r);
                    _changed = true;
                  }),
                ),
            ],
          ),
        const SizedBox(height: PasSpacing.compact),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: RemedyNameField(
                key: ValueKey('remedy-entry-$id'),
                controller: step.entry,
                ownNames: ownNames,
                makers: const [],
                label: step.remedies.isEmpty ? 'Remedy' : 'Another remedy',
                hint: 'Remedy and potency, e.g. bry 30',
                onDraft: (draft) => _addRemedy(
                  step,
                  draft.name.isEmpty
                      ? StepRemedy.read(step.entry.text, owned: ownNames)
                      : StepRemedy(
                          written: [
                            draft.name,
                            if (draft.potency != null) draft.potency!.label,
                          ].join(' '),
                          name: draft.name,
                          potency: draft.potency,
                        ),
                ),
              ),
            ),
            IconButton(
              key: ValueKey('add-remedy-$id'),
              tooltip: 'Add remedy',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () {
                if (step.entry.text.trim().isEmpty) return;
                _addRemedy(
                  step,
                  StepRemedy.read(step.entry.text, owned: ownNames),
                );
              },
            ),
          ],
        ),
        if (step.remedies.length > 1) ...[
          const SizedBox(height: PasSpacing.compact),
          SegmentedButton<Taken>(
            key: ValueKey('taken-$id'),
            segments: const [
              ButtonSegment(value: Taken.together, label: Text('And')),
              ButtonSegment(value: Taken.mixed, label: Text('Mixed')),
              ButtonSegment(value: Taken.alternately, label: Text('Alternate')),
            ],
            selected: {if (step.taken != Taken.unstated) step.taken},
            emptySelectionAllowed: step.taken == Taken.unstated,
            showSelectedIcon: false,
            onSelectionChanged: (value) => setState(() {
              step.taken = value.single;
              _changed = true;
            }),
          ),
        ],
        const SizedBox(height: PasSpacing.compact),
        TextField(
          key: ValueKey('frequency-$id'),
          controller: step.frequency,
          onChanged: (_) => setState(() => _changed = true),
          decoration: const InputDecoration(
            labelText: 'How often',
            hintText: 'e.g. Every 15 minutes, then hourly as it eases',
          ),
        ),
        const SizedBox(height: PasSpacing.compact),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final suggestion in frequencySuggestions)
              ChoiceChip(
                label: Text(suggestion),
                selected: step.frequency.text == suggestion,
                onSelected: (_) => setState(() {
                  step.frequency.text = suggestion;
                  _changed = true;
                }),
              ),
          ],
        ),
        if (step.showDose) optional('Dose', step.dose, 'dose'),
        if (step.showOnlyIf) optional('If…', step.onlyIf, 'only-if'),
        if (step.showNote) optional('Note', step.note, 'note'),
        Wrap(
          children: [
            if (!step.showDose)
              TextButton(
                key: ValueKey('show-dose-$id'),
                onPressed: () => setState(() => step.showDose = true),
                child: const Text('+ Dose'),
              ),
            if (!step.showOnlyIf)
              TextButton(
                key: ValueKey('show-only-if-$id'),
                onPressed: () => setState(() => step.showOnlyIf = true),
                child: const Text('+ If…'),
              ),
            if (!step.showNote)
              TextButton(
                key: ValueKey('show-note-$id'),
                onPressed: () => setState(() => step.showNote = true),
                child: const Text('+ Note'),
              ),
            if (line.steps.length > 1)
              TextButton(
                key: ValueKey('remove-step-$id'),
                onPressed: () => setState(() {
                  line.steps.remove(step);
                  step.dispose();
                  _changed = true;
                }),
                child: Text(
                  'Remove step',
                  style: TextStyle(color: colors.error),
                ),
              ),
          ],
        ),
      ],
    );
  }

  /// A step of the user's own text (imported): the text to edit freely,
  /// and the remedies found in it, found again as they type.
  Widget _writtenStepEditor(
    String id,
    _LineDraft line,
    _StepDraft step,
    List<Product> products,
  ) {
    final colors = context.pasColors;
    final owned = ref.read(ownNamesProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _WrittenField(
          key: ValueKey('step-text-$id'),
          controller: step.text,
          onChanged: (before) => setState(() {
            step.refind(before, owned);
            _changed = true;
          }),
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
              InputChip(
                key: ValueKey('remedy-$id-$r'),
                avatar: Icon(switch (checkRemedy(remedy, products).holding) {
                  Holding.onHand => Icons.check,
                  Holding.otherPotency => Icons.swap_horiz,
                  Holding.notOnHand => Icons.add,
                  Holding.unclear => Icons.help_outline,
                }, size: 16),
                label: Text(remedy.label),
                tooltip: 'Change remedy or potency',
                onPressed: () async {
                  final changed = await editRemedy(context, ref, remedy);
                  if (changed == null) return;
                  setState(() {
                    if (identical(changed, notARemedy)) {
                      step.remedies.removeAt(r);
                    } else {
                      step.remedies[r] = changed;
                    }
                    _changed = true;
                  });
                },
                onDeleted: () => setState(() {
                  step.remedies.removeAt(r);
                  _changed = true;
                }),
              ),
            ActionChip(
              key: ValueKey('add-missed-$id'),
              avatar: const Icon(Icons.add, size: 16),
              label: const Text('Add a remedy it missed'),
              onPressed: () async {
                final remedy = await askNewRemedy(context, ref);
                if (remedy == null) return;
                setState(() {
                  if (!step.remedies.any((r) => r.key == remedy.key)) {
                    step.remedies.add(remedy);
                  }
                  _changed = true;
                });
              },
            ),
          ],
        ),
        if (line.steps.length > 1)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: ValueKey('remove-step-$id'),
              onPressed: () => setState(() {
                line.steps.remove(step);
                step.dispose();
                _changed = true;
              }),
              child: Text('Remove', style: TextStyle(color: colors.error)),
            ),
          ),
      ],
    );
  }
}

/// The text of a written step. Reports the text as it was before each
/// change, so the remedies found can be compared.
class _WrittenField extends StatefulWidget {
  const _WrittenField({
    required this.controller,
    required this.onChanged,
    super.key,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  State<_WrittenField> createState() => _WrittenFieldState();
}

class _WrittenFieldState extends State<_WrittenField> {
  late String _before;

  @override
  void initState() {
    super.initState();
    _before = widget.controller.text;
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: widget.controller,
    minLines: 2,
    maxLines: 12,
    keyboardType: TextInputType.multiline,
    decoration: const InputDecoration(labelText: 'As written'),
    onChanged: (text) {
      final before = _before;
      _before = text;
      widget.onChanged(before);
    },
  );
}
