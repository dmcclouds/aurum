import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../application/protocol_service.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_search.dart';
import '../../domain/text_normalize.dart';
import '../common/form_rows.dart';
import '../common/widgets.dart';
import '../paywall/paywall.dart';
import 'line_editor.dart';

/// Opens a new protocol, first offering Pro if the free
/// limit is reached.
Future<void> startNewProtocol(
  BuildContext context,
  WidgetRef ref, {
  String? condition,
  String? copyOf,
}) async {
  final service = ref.read(protocolServiceProvider);
  if (!await service.canAddOne()) {
    if (!context.mounted) return;
    final choice = await showPaywall(context);
    if (choice != PaywallResult.unlocked || !context.mounted) return;
  }
  if (!context.mounted) return;
  await context.push(
    copyOf != null
        ? '/protocol-new?copy=${Uri.encodeQueryComponent(copyOf)}'
        : condition == null
        ? '/protocol-new'
        : '/protocol-new?for=${Uri.encodeQueryComponent(condition)}',
  );
}

/// Adds a protocol, or edits [protocolId].
class ProtocolEditorScreen extends ConsumerStatefulWidget {
  const ProtocolEditorScreen({
    this.protocolId,
    this.initialFor,
    this.copyOf,
    super.key,
  });

  final String? protocolId;

  /// What a new protocol is for, when started from another one's
  /// "Add another for…".
  final String? initialFor;

  /// A new protocol starting as a copy of this one, saved only on Save.
  final String? copyOf;

  @override
  ConsumerState<ProtocolEditorScreen> createState() =>
      _ProtocolEditorScreenState();
}

class _ProtocolEditorScreenState extends ConsumerState<ProtocolEditorScreen> {
  final _condition = TextEditingController();

  /// Where it came from: the protocol's [Protocol.name], which tells
  /// protocols for one condition apart.
  final _name = TextEditingController();

  /// A separate source an older version saved beside a name: kept and
  /// shown under More details only then.
  final _source = TextEditingController();
  bool _keepsOwnSource = false;

  /// Other names for the condition, shared by all its protocols.
  List<String> _alsoCalled = [];

  /// The other names when the editor opened: saving changes them for the
  /// condition's other protocols only if the user changed them.
  List<String> _alsoCalledBefore = const [];
  List<String> _tags = [];
  final _notes = TextEditingController();
  final _lines = <LineDraft>[LineDraft()];
  Protocol? _original;
  bool _loaded = false;

  /// Lines tried in order (Banerji): headings and Add a line show.
  bool _multiLine = false;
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
    final from = id ?? widget.copyOf;
    if (from != null) {
      final protocol = await ref.read(repositoryProvider).protocol(from);
      if (protocol != null) {
        // A copy keeps everything but is new: its own id, not a favourite.
        if (id != null) _original = protocol;
        _condition.text = protocol.conditions.join(', ');
        // One Source field: the name, or a source saved without one.
        _name.text = protocol.name ?? protocol.source ?? '';
        _keepsOwnSource =
            protocol.name != null &&
            protocol.source != null &&
            protocol.source != protocol.name;
        _source.text = _keepsOwnSource ? protocol.source! : '';
        _alsoCalled = alsoCalledFor(protocol, all);
        _tags = [...protocol.tags];
        _notes.text = protocol.notes ?? '';
        _multiLine = protocol.isMultiLine;
        for (final line in _lines) {
          line.dispose();
        }
        _lines
          ..clear()
          ..addAll(protocol.lines.map(LineDraft.new));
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
    // An If needs a when and a remedy: the box says which it lacks.
    if (_lines.any((line) => line.problem != null)) {
      setState(() {
        for (final line in _lines) {
          line.checked = true;
        }
      });
      return;
    }
    final lines = [
      for (final line in _lines) line.build(),
    ].where((line) => line.steps.isNotEmpty).toList();
    final now = ref.read(clockProvider)().toUtc();
    final service = ref.read(protocolServiceProvider);
    final protocol = Protocol(
      id: _original?.id ?? service.newId(),
      conditions: conditions,
      name: orNull(_name.text),
      alsoCalled: _alsoCalled,
      source: _keepsOwnSource ? orNull(_source.text) : null,
      tags: _tags,
      notes: orNull(_notes.text),
      lines: lines.isEmpty ? const [ProtocolLine(steps: [])] : lines,
      multiLine: _multiLine,
      favorite: _original?.favorite ?? false,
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

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final protocols = ref.watch(protocolsProvider).value ?? const <Protocol>[];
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
          title: Text(
            _editing
                ? 'Edit protocol'
                // A duplicate says so, so it is not taken for the original.
                : widget.copyOf != null
                ? 'Copy of protocol'
                : 'New protocol',
          ),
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
                padding: const EdgeInsets.only(
                  top: PasSpacing.compact,
                  bottom: PasSpacing.section,
                ),
                children: [
                  FormSection(
                    title: 'Protocol',
                    rows: [
                      FormRow(
                        label: 'Condition',
                        child: Autocomplete<String>(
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
                          fieldViewBuilder:
                              (context, controller, focus, submit) {
                                if (controller.text != _condition.text &&
                                    controller.text.isEmpty) {
                                  controller.text = _condition.text;
                                }
                                return RowTextField(
                                  key: const ValueKey('protocol-for'),
                                  controller: controller,
                                  focusNode: focus,
                                  placeholder: 'e.g. Fever',
                                  textCapitalization:
                                      TextCapitalization.sentences,
                                  onChanged: (text) {
                                    _condition.text = text;
                                    _conditionError = null;
                                    _touch();
                                  },
                                );
                              },
                          optionsViewBuilder: (context, onSelected, options) =>
                              RowOptions(
                                options: options.toList(),
                                onSelected: onSelected,
                              ),
                        ),
                      ),
                      // Suggests the sources already used, so one is typed
                      // once.
                      FormRow(
                        label: 'Source',
                        child: Autocomplete<String>(
                          optionsBuilder: (value) {
                            final typed = value.text.trim().toLowerCase();
                            if (typed.isEmpty) return const [];
                            final used = {
                              for (final p in protocols) ?(p.name ?? p.source),
                            }.toList()..sort();
                            return used.where(
                              (u) =>
                                  u.toLowerCase().contains(typed) &&
                                  u.toLowerCase() != typed,
                            );
                          },
                          onSelected: (picked) {
                            _name.text = picked;
                            _touch();
                          },
                          fieldViewBuilder:
                              (context, controller, focus, submit) {
                                if (controller.text != _name.text &&
                                    controller.text.isEmpty) {
                                  controller.text = _name.text;
                                }
                                return RowTextField(
                                  key: const ValueKey('protocol-name'),
                                  controller: controller,
                                  focusNode: focus,
                                  placeholder: 'Optional, e.g. Banerji',
                                  textCapitalization: TextCapitalization.words,
                                  onChanged: (text) {
                                    _name.text = text;
                                    _touch();
                                  },
                                );
                              },
                          optionsViewBuilder: (context, onSelected, options) =>
                              RowOptions(
                                options: options.toList(),
                                onSelected: onSelected,
                              ),
                        ),
                      ),
                      // Always offered, even with one line so far. Its own
                      // Material, for the tile's ink inside the card.
                      Material(
                        type: MaterialType.transparency,
                        child: SwitchListTile.adaptive(
                          key: const ValueKey('multi-line'),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: PasSpacing.comfortable,
                          ),
                          title: Text(
                            'Multi-line protocol',
                            style: PasTypography.bodyLarge.copyWith(
                              color: colors.evidenceText,
                            ),
                          ),
                          value: _multiLine,
                          onChanged: _setMultiLine,
                        ),
                      ),
                    ],
                    footer: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_conditionError case final error?)
                          Padding(
                            padding: const EdgeInsets.only(
                              bottom: PasSpacing.tight,
                            ),
                            child: Text(
                              error,
                              style: PasTypography.bodySmall.copyWith(
                                color: colors.error,
                              ),
                            ),
                          ),
                        Text(
                          'Lines tried in order, e.g. Banerji.',
                          style: PasTypography.caption.copyWith(
                            color: colors.conclusionText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!_multiLine) const FormSection(title: 'Remedies'),
                  for (final (index, line) in _lines.indexed)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: PasSpacing.page,
                      ),
                      child: LineEditor(
                        key: ObjectKey(line),
                        line: line,
                        id: '$index',
                        onChanged: _touch,
                        heading: _multiLine
                            ? (orNull(line.label.text) ?? lineName(index))
                            : null,
                        onMenu: _multiLine ? () => _lineMenu(index) : null,
                        // One line: the protocol's Notes cover it.
                        allowNote: _multiLine,
                      ),
                    ),
                  if (_multiLine)
                    CardList(
                      children: [
                        AddRow(
                          key: const ValueKey('add-line'),
                          label: 'Add ${lineName(_lines.length)}',
                          onTap: () => setState(() {
                            _lines.add(LineDraft());
                            _changed = true;
                          }),
                        ),
                      ],
                    ),
                  FormSection(
                    title: 'More',
                    rows: [
                      FormRow(
                        label: 'Notes',
                        child: RowTextField(
                          key: const ValueKey('protocol-notes'),
                          controller: _notes,
                          placeholder: 'Anything else, in your words',
                          textCapitalization: TextCapitalization.sentences,
                          minLines: 1,
                          maxLines: 8,
                          onChanged: (_) => _touch(),
                        ),
                      ),
                      FormRow(
                        key: const ValueKey('protocol-tags'),
                        label: 'Tags',
                        onTap: _editTags,
                        child: RowValue(
                          _tags.isEmpty ? null : _tags.join(', '),
                        ),
                      ),
                      FormRow(
                        key: const ValueKey('more-details'),
                        label: 'Also called',
                        onTap: _editAlsoCalled,
                        child: RowValue(
                          _alsoCalled.isEmpty ? null : _alsoCalled.join(', '),
                        ),
                      ),
                      // A separate source an older version saved: kept, and
                      // shown only then.
                      if (_keepsOwnSource)
                        FormRow(
                          label: 'Also from',
                          child: RowTextField(
                            key: const ValueKey('protocol-source'),
                            controller: _source,
                            onChanged: (_) => _touch(),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }

  Future<void> _editTags() => showTagSheet(
    context,
    title: 'Tags',
    inputKey: const ValueKey('protocol-tag-input'),
    selected: () => _tags,
    suggestions: ref.read(allTagsProvider),
    hint: 'e.g. kids, travel',
    onAdd: (tag) => setState(() {
      _tags = {..._tags, tag}.toList();
      _changed = true;
    }),
    onRemove: (tag) => setState(() {
      _tags = _tags.where((t) => t != tag).toList();
      _changed = true;
    }),
  );

  /// Other names for the condition: shared by every protocol for it, and
  /// found by search.
  Future<void> _editAlsoCalled() {
    final colors = context.pasColors;
    final first = _condition.text.split(',').first.trim();
    return showTagSheet(
      context,
      title: 'Also called',
      inputKey: const ValueKey('protocol-also-called'),
      selected: () => _alsoCalled,
      label: 'Another name',
      submitTooltip: 'Add name',
      hint: 'e.g. Common cold',
      onAdd: _addAlsoCalled,
      onRemove: (name) => setState(() {
        _alsoCalled = _alsoCalled.where((a) => a != name).toList();
        _changed = true;
      }),
      // Outlined, unlike tags: names for the condition, not labels to sort
      // by.
      chips: ChipTheme.of(context).copyWith(
        backgroundColor: Colors.transparent,
        side: BorderSide(color: colors.primaryAction),
      ),
      footer: (context) => Padding(
        padding: const EdgeInsets.only(top: PasSpacing.compact),
        child: Text(
          first.isEmpty
              ? 'Searchable. Shared by every protocol for this condition.'
              : 'Searchable. Shared by all $first protocols.',
          key: const ValueKey('also-called-hint'),
          style: PasTypography.caption.copyWith(color: colors.conclusionText),
        ),
      ),
    );
  }

  /// Multi-line on or off. Off with more than one line asks first: only
  /// the 1st line stays.
  Future<void> _setMultiLine(bool on) async {
    if (!on && _lines.length > 1) {
      final extra = _lines.length - 1;
      final which = switch (extra) {
        1 => 'The 2nd line',
        2 => 'The 2nd and 3rd lines',
        _ => 'The 2nd to ${ordinal(_lines.length)} lines',
      };
      final remove = await confirm(
        context,
        title: 'Keep only the 1st line?',
        message: '$which will be removed from this protocol.',
        action: extra == 1 ? 'Remove 1 line' : 'Remove $extra lines',
        destructive: true,
      );
      if (!remove || !mounted) return;
      setState(() {
        for (final line in _lines.skip(1)) {
          line.dispose();
        }
        _lines.removeRange(1, _lines.length);
      });
    }
    setState(() {
      _multiLine = on;
      _changed = true;
    });
  }

  /// ⋯ on a line: its name, its place, or remove it.
  Future<void> _lineMenu(int index) async {
    final line = _lines[index];
    final name = orNull(line.label.text) ?? lineName(index);
    final choice = await showPasModalSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('line-rename'),
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Rename…'),
              subtitle: const Text('e.g. Acute'),
              onTap: () => Navigator.pop(context, 'rename'),
            ),
            if (line.label.text.trim().isNotEmpty)
              ListTile(
                key: const ValueKey('line-unname'),
                leading: const Icon(Icons.format_list_numbered),
                title: Text('Call it ${lineName(index)}'),
                onTap: () => Navigator.pop(context, 'unname'),
              ),
            if (index > 0)
              ListTile(
                key: const ValueKey('line-up'),
                leading: const Icon(Icons.arrow_upward),
                title: const Text('Move up'),
                onTap: () => Navigator.pop(context, 'up'),
              ),
            if (index < _lines.length - 1)
              ListTile(
                key: const ValueKey('line-down'),
                leading: const Icon(Icons.arrow_downward),
                title: const Text('Move down'),
                onTap: () => Navigator.pop(context, 'down'),
              ),
            // The only line stays: turn Multi-line off instead.
            if (_lines.length > 1)
              ListTile(
                key: const ValueKey('line-remove'),
                leading: Icon(
                  Icons.delete_outline,
                  color: context.pasColors.error,
                ),
                title: Text(
                  'Remove $name',
                  style: TextStyle(color: context.pasColors.error),
                ),
                onTap: () => Navigator.pop(context, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'rename':
        final typed = await askText(
          context,
          title: 'Name this line',
          initial: line.label.text,
          hint: lineName(index),
        );
        if (typed == null) return;
        setState(() {
          line.label.text = typed.trim();
          _changed = true;
        });
      case 'unname':
        setState(() {
          line.label.clear();
          _changed = true;
        });
      case 'up' || 'down':
        setState(() {
          final to = choice == 'up' ? index - 1 : index + 1;
          _lines.insert(to, _lines.removeAt(index));
          _changed = true;
        });
      case 'remove':
        setState(() {
          _lines.removeAt(index).dispose();
          _changed = true;
        });
    }
  }
}
