import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../application/guide_service.dart';
import '../../domain/guide.dart';
import '../../domain/protocol.dart';
import '../common/form_rows.dart';
import '../common/widgets.dart';
import '../paywall/paywall.dart';
import '../protocols/line_editor.dart';
import 'guide_map_screen.dart';
import 'guide_run_screen.dart';
import 'guide_widgets.dart';
import 'protocol_picker.dart';

/// Makes or changes a guide, as an outline: one question at a time, each
/// answer saying what follows; tapping an answer goes into it. Nothing is
/// saved until Save, so trying things is free.
class GuideEditorScreen extends ConsumerStatefulWidget {
  const GuideEditorScreen({
    this.guideId,
    this.newTitle,
    this.copyOf,
    super.key,
  });

  final String? guideId;

  /// A new guide's title, from the New guide prompt.
  final String? newTitle;

  /// A new guide starting as a copy of this one, saved only on Save.
  final String? copyOf;

  @override
  ConsumerState<GuideEditorScreen> createState() => _GuideEditorScreenState();
}

class _GuideEditorScreenState extends ConsumerState<GuideEditorScreen> {
  Guide? _draft;

  /// The way in: node ids from the root to the one shown.
  final _stack = <String>[];
  bool _changed = false;
  bool _existing = false;

  /// Hints, instructions and the like opened for typing though empty.
  final _opened = <String>{};

  /// Each ending's remedy groups while edited, by ending id.
  final _groups = <String, List<LineDraft>>{};

  @override
  void dispose() {
    for (final drafts in _groups.values) {
      for (final d in drafts) {
        d.dispose();
      }
    }
    super.dispose();
  }

  List<LineDraft> _draftsFor(GuideEnding e) =>
      _groups.putIfAbsent(e.id, () => [for (final g in e.groups) LineDraft(g)]);

  /// Writes an ending's edited groups back into the guide.
  void _syncGroups(String endingId) => _update((g) {
    final e = g.node(endingId);
    if (e is! GuideEnding) return g;
    return g.withNode(
      e.copyWith(groups: [for (final d in _groups[endingId]!) d.build()]),
    );
  });

  void _setGroups(String endingId, List<LineDraft> drafts) {
    for (final d in _groups[endingId] ?? const <LineDraft>[]) {
      if (!drafts.contains(d)) d.dispose();
    }
    _groups[endingId] = drafts;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final service = ref.read(guideServiceProvider);
    Guide? guide;
    if (widget.guideId case final id?) {
      guide = await ref.read(repositoryProvider).guide(id);
      _existing = guide != null;
    }
    if (widget.copyOf case final from? when guide == null) {
      final source = await ref.read(repositoryProvider).guide(from);
      if (source != null) {
        final now = ref.read(clockProvider)().toUtc();
        // Everything but its id: a new guide, titled as a copy.
        guide = Guide(
          id: service.newId(),
          title: '${source.title} (copy)',
          rootId: source.rootId,
          nodes: source.nodes,
          tags: source.tags,
          createdAt: now,
          updatedAt: now,
        );
      }
    }
    guide ??= Guide.start(
      id: service.newId(),
      title: widget.newTitle ?? '',
      newId: service.newId,
      now: ref.read(clockProvider)().toUtc(),
    );
    if (!mounted) return;
    setState(() {
      _draft = guide;
      _stack
        ..clear()
        ..add(guide!.rootId);
    });
  }

  String _newId() => ref.read(guideServiceProvider).newId();

  void _update(Guide Function(Guide) change) => setState(() {
    _draft = change(_draft!);
    _changed = true;
  });

  GuideNode? get _node => _draft?.node(_stack.last);

  Future<void> _save() async {
    final draft = _draft!;
    if (draft.title.trim().isEmpty) {
      showMessage(context, 'Give the guide a title.');
      return;
    }
    // Only endings still in the guide: one left behind cannot stop a save.
    final live = {for (final e in draft.endings) e.id};
    for (final MapEntry(:key, :value) in _groups.entries) {
      if (!live.contains(key)) continue;
      if (value.any((d) => d.problem != null)) {
        // Opens that ending, where the If box says what it lacks.
        _showNode(key);
        setState(() {
          for (final d in value) {
            d.checked = true;
          }
        });
        return;
      }
    }
    final service = ref.read(guideServiceProvider);
    final ready = draft.copyWith(title: draft.title.trim()).tidied();
    try {
      await service.save(ready);
    } on GuideLimitReached {
      if (!mounted) return;
      final choice = await showPaywall(context);
      if (choice != PaywallResult.unlocked || !mounted) return;
      await service.save(ready);
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    if (!_existing) {
      showMessage(context, 'Saved ${draft.title.trim()}');
    }
  }

  Future<void> _close() async {
    if (_changed) {
      final discard = await confirm(
        context,
        title: 'Discard changes?',
        action: 'Discard',
        destructive: true,
        cancelLabel: 'Keep editing',
      );
      if (!discard || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  /// The answer or follow-up that leads to the node at [depth] from the
  /// one before it on the way in: (node, exit index).
  (GuideNode, int)? _cameFrom(int depth) {
    if (depth == 0) return null;
    final parent = _draft!.node(_stack[depth - 1]);
    if (parent == null) return null;
    for (final (i, a) in parent.exits.indexed) {
      if (a.next == _stack[depth]) return (parent, i);
    }
    return null;
  }

  void _goInto(String nodeId) => setState(() => _stack.add(nodeId));

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final draft = _draft;
    if (draft == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator.adaptive()),
      );
    }
    // A node removed by a change further up: back to what still exists.
    while (_stack.length > 1 && draft.node(_stack.last) == null) {
      _stack.removeLast();
    }
    final node = _node;
    final came = _cameFrom(_stack.length - 1);
    final isStart = node != null && node.id == draft.rootId;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_stack.length > 1) {
          setState(_stack.removeLast);
        } else {
          _close();
        }
      },
      child: Scaffold(
        backgroundColor: colors.pageGround,
        appBar: AppBar(
          leading: _stack.length > 1
              ? IconButton(
                  key: const ValueKey('guide-edit-up'),
                  tooltip: 'Back',
                  icon: const Icon(Icons.arrow_back_ios_new),
                  onPressed: () => setState(_stack.removeLast),
                )
              : TextButton(
                  key: const ValueKey('guide-edit-cancel'),
                  onPressed: _close,
                  child: const Text('Cancel'),
                ),
          leadingWidth: _stack.length > 1 ? null : 88,
          title: Text(
            came == null
                ? (_existing ? 'Edit guide' : 'New guide')
                : came.$1.exits[came.$2].label,
          ),
          actions: [
            TextButton(
              key: const ValueKey('guide-save'),
              onPressed: _save,
              child: const Text('Save'),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            key: ValueKey('guide-editor-${_stack.last}'),
            padding: const EdgeInsets.only(
              top: PasSpacing.compact,
              bottom: PasSpacing.section,
            ),
            children: [
              if (draft.questions.isNotEmpty) _depthBar(draft),
              if (_stack.length > 1) _crumbs(draft),
              if (isStart) _startSection(draft, node),
              switch (node) {
                final GuideQuestion q => _questionView(draft, q),
                final GuideEnding e => _endingView(draft, e, came),
                final GuideLink l => _linkView(l),
                null => const SizedBox.shrink(),
              },
              if (isStart) _aboutSection(draft),
              if (node is GuideQuestion || isStart) _tryAndMap(draft, node!),
            ],
          ),
        ),
      ),
    );
  }

  /// A bar of segments, one per question of the deepest path, filled to
  /// the question shown: how deep this is, at a glance.
  Widget _depthBar(Guide draft) {
    final level = [
      for (final id in _stack)
        if (draft.node(id) is GuideQuestion) id,
    ].length;
    final total = [
      draft.depthFrom(draft.rootId),
      level,
      1,
    ].reduce((a, b) => a > b ? a : b);
    final colors = context.pasColors;
    return Semantics(
      label: 'Question $level of $total deep',
      excludeSemantics: true,
      child: Padding(
        key: const ValueKey('guide-depth'),
        padding: const EdgeInsets.fromLTRB(
          PasSpacing.page,
          2,
          PasSpacing.page,
          PasSpacing.compact,
        ),
        child: Row(
          children: [
            for (var i = 0; i < total; i++) ...[
              if (i > 0) const SizedBox(width: 5),
              Expanded(
                child: Container(
                  height: 5,
                  decoration: BoxDecoration(
                    color: i < level ? mapQuestionFill : colors.divider,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// "Cough › Dry and barking › Yes": where this is; each part goes there.
  Widget _crumbs(Guide draft) {
    final colors = context.pasColors;
    final parts = <(String, int)>[(draft.title, 0)];
    for (var d = 1; d < _stack.length; d++) {
      final came = _cameFrom(d);
      if (came != null) parts.add((came.$1.exits[came.$2].label, d));
    }
    return Padding(
      key: const ValueKey('guide-crumbs'),
      padding: const EdgeInsets.fromLTRB(
        PasSpacing.page,
        0,
        PasSpacing.page,
        PasSpacing.compact,
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final (i, (label, depth)) in parts.indexed) ...[
            if (i > 0)
              Text(
                ' › ',
                style: PasTypography.bodySmall.copyWith(
                  color: colors.conclusionText,
                ),
              ),
            InkWell(
              onTap: i == parts.length - 1
                  ? null
                  : () => setState(
                      () => _stack.removeRange(depth + 1, _stack.length),
                    ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  label.isEmpty ? 'Untitled' : label,
                  style: PasTypography.bodySmall.copyWith(
                    color: colors.evidenceText,
                    fontWeight: i == parts.length - 1
                        ? FontWeight.w700
                        : FontWeight.w400,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ start

  /// The guide's title, and what it starts with: on its first screen.
  Widget _startSection(Guide draft, GuideNode start) => FormSection(
    // On a question, its answers say this.
    footer: start is GuideEnding ? _unfinished(draft) : null,
    rows: [
      FormRow(
        label: 'Title',
        child: _RowField(
          key: const ValueKey('guide-title'),
          initial: draft.title,
          placeholder: 'e.g. Cough',
          onChanged: (v) => _update((g) => g.copyWith(title: v)),
        ),
      ),
      FormRow(
        key: const ValueKey('guide-starts-with'),
        label: 'Starts with',
        onTap: _changeStart,
        child: RowValue(switch (start) {
          final GuideEnding e when e.leadsToProtocols => 'Protocols',
          final GuideEnding e when e.groups.isNotEmpty => 'Remedies',
          GuideEnding() => 'A note',
          _ => 'A question',
        }),
      ),
    ],
  );

  /// "2 answers still to fill in", or nothing.
  Widget? _unfinished(Guide draft) => draft.unfinished == 0
      ? null
      : Text(
          draft.unfinished == 1
              ? '1 answer still to fill in'
              : '${draft.unfinished} answers still to fill in',
          key: const ValueKey('guide-unfinished'),
          style: PasTypography.bodySmall.copyWith(
            color: context.pasColors.primaryAction,
            fontWeight: FontWeight.w600,
          ),
        );

  /// Puts a question or a step first. What the guide starts with now
  /// follows it, unless it is still empty; or, when only one thing follows
  /// the start, takes the start away.
  Future<void> _changeStart() async {
    final draft = _draft!;
    final start = draft.start!;
    final after = draft.afterStart;
    final choice = await showSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final colors = context.pasColors;
        ListTile tile(String key, String title, [String? sub]) => ListTile(
          key: ValueKey(key),
          title: Text(title),
          subtitle: sub == null ? null : Text(sub),
          onTap: () => Navigator.pop(context, key),
        );
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
                  child: Text(
                    start.isBlank
                        ? 'Start with'
                        : 'Add at the start. What is there now follows it.',
                    style: PasTypography.bodySmall.copyWith(
                      color: colors.conclusionText,
                    ),
                  ),
                ),
                tile('start-question', 'A question'),
                tile(
                  'start-remedies',
                  'Remedies',
                  'Checked against your inventory',
                ),
                tile(
                  'start-protocols',
                  'Protocols',
                  'Opens a condition’s protocols',
                ),
                tile('start-note', 'A note', 'Text only'),
                if (after != null) ...[
                  Divider(height: 8, color: colors.divider),
                  tile(
                    'start-remove',
                    start is GuideQuestion
                        ? 'Remove the first question'
                        : 'Remove the first step',
                    'Starts with “${_nodeName(after)}”',
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
    if (!mounted || choice == null) return;
    final GuideNode node;
    switch (choice) {
      case 'start-question':
        // Already an empty question: nothing to change.
        if (start is GuideQuestion && start.isBlank) return;
        node = GuideQuestion.yesNo(_newId(), '');
      case 'start-remedies':
        node = _emptyRemedies();
      case 'start-protocols':
        final picked = await pickProtocols(context, protocols: _protocols);
        if (picked == null || !mounted) return;
        node = withProtocols(GuideEnding(id: _newId()), picked);
      case 'start-note':
        node = GuideEnding(id: _newId());
      default:
        final ok = await confirm(
          context,
          title: start is GuideQuestion
              ? 'Remove the first question?'
              : 'Remove the first step?',
          message: 'What follows it stays.',
          action: 'Remove',
          destructive: true,
        );
        if (!ok || !mounted) return;
        _restart((g) => g.withoutStart());
        return;
    }
    _restart((g) => g.startingWith(node));
  }

  /// Changes what the guide starts with, and shows it.
  void _restart(Guide Function(Guide) change) {
    _update(change);
    setState(
      () => _stack
        ..clear()
        ..add(_draft!.rootId),
    );
  }

  /// A new step for remedies, one set to fill in.
  GuideEnding _emptyRemedies() => GuideEnding(
    id: _newId(),
    groups: const [
      ProtocolLine(steps: [ProtocolStep(remedies: [])]),
    ],
  );

  /// Where it came from, and tags last, in a sheet as on protocols: the
  /// questions are what this screen is for.
  Widget _aboutSection(Guide draft) {
    final allTags = ref.watch(allTagsProvider);
    return FormSection(
      rows: [
        FormRow(
          label: 'Source',
          child: _RowField(
            key: const ValueKey('guide-source'),
            initial: draft.source ?? '',
            placeholder: 'Optional, e.g. a book or course',
            onChanged: (v) =>
                _update((g) => g.copyWith(source: () => _orNull(v))),
          ),
        ),
        FormRow(
          label: 'Reference',
          child: _RowField(
            key: const ValueKey('guide-reference'),
            initial: draft.reference ?? '',
            placeholder: 'Optional, e.g. p. 60 or a link',
            onChanged: (v) =>
                _update((g) => g.copyWith(reference: () => _orNull(v))),
          ),
        ),
        FormRow(
          key: const ValueKey('guide-tags'),
          label: 'Tags',
          onTap: () => _editTags(allTags),
          child: RowValue(draft.tags.isEmpty ? null : draft.tags.join(', ')),
        ),
      ],
    );
  }

  /// Runs it from [node], or shows the whole of it.
  Widget _tryAndMap(Guide draft, GuideNode node) => Padding(
    padding: const EdgeInsets.fromLTRB(
      PasSpacing.page,
      PasSpacing.generous,
      PasSpacing.page,
      0,
    ),
    child: Row(
      children: [
        Expanded(
          child: PasOutlinedButton.icon(
            key: const ValueKey('guide-try'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                fullscreenDialog: true,
                builder: (_) => GuideRunScreen(
                  guideId: draft.id,
                  draft: draft,
                  startAt: node.id,
                ),
              ),
            ),
            icon: Icons.play_arrow_rounded,
            label: 'Try it',
          ),
        ),
        const SizedBox(width: PasSpacing.standard),
        Expanded(
          child: PasOutlinedButton.icon(
            key: const ValueKey('guide-map-button'),
            onPressed: _openMap,
            icon: Icons.account_tree_outlined,
            label: 'Map',
          ),
        ),
      ],
    ),
  );

  // --------------------------------------------------------------- question

  Widget _questionView(Guide draft, GuideQuestion q) {
    final isRoot = q.id == draft.rootId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormSection(
          title: isRoot
              ? 'Starts by asking'
              : 'Question ${_stack.where((id) => draft.node(id) is GuideQuestion).length}',
          footer: isRoot ? _unfinished(draft) : null,
          rows: [
            FormRow(
              label: 'Question',
              child: _RowField(
                key: ValueKey('question-text-${q.id}'),
                initial: q.text,
                placeholder: 'e.g. What is the cough like?',
                maxLines: 4,
                onChanged: (v) =>
                    _update((g) => g.withNode(q.copyWith(text: v))),
              ),
            ),
            if (q.hint != null || _opened.contains('hint-${q.id}'))
              FormRow(
                label: 'Hint',
                child: _RowField(
                  key: ValueKey('question-hint-${q.id}'),
                  initial: q.hint ?? '',
                  placeholder: 'Optional',
                  maxLines: 4,
                  autofocus: q.hint == null,
                  onChanged: (v) => _update(
                    (g) => g.withNode(
                      (g.node(q.id)! as GuideQuestion).copyWith(
                        hint: () => v.trim().isEmpty ? null : v,
                      ),
                    ),
                  ),
                ),
              ),
            for (final (i, a) in q.answers.indexed)
              _answerRow(draft, (draft.node(q.id)! as GuideQuestion), i, a),
            if (q.canAddAnswer)
              AddRow(
                key: const ValueKey('add-answer'),
                label: 'Add an answer',
                onTap: () => _update(
                  (g) => g.withNode(
                    q.copyWith(
                      answers: [
                        ...q.answers,
                        GuideAnswer(label: 'Answer ${q.answers.length + 1}'),
                      ],
                    ),
                  ),
                ),
              ),
            if (q.hint == null && !_opened.contains('hint-${q.id}'))
              AddRow(
                key: const ValueKey('add-hint'),
                label: 'Add a hint',
                onTap: () => setState(() => _opened.add('hint-${q.id}')),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _editTags(List<String> allTags) => showTagSheet(
    context,
    title: 'Tags',
    inputKey: const ValueKey('guide-tag-input'),
    selected: () => _draft!.tags,
    suggestions: allTags,
    hint: 'e.g. kids, travel',
    onAdd: (tag) => _update(
      (g) => g.copyWith(
        tags: {
          ...g.tags,
          for (final t in tag.split(RegExp('[,;]')))
            if (t.trim().isNotEmpty) t.trim(),
        }.toList(),
      ),
    ),
    onRemove: (tag) =>
        _update((g) => g.copyWith(tags: [...g.tags]..remove(tag))),
  );

  Future<void> _openMap() async {
    final target = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => GuideMapScreen(guide: _draft!, editing: true),
      ),
    );
    if (target == null || !mounted) return;
    _showNode(target);
  }

  /// Opens [target] in the editor, by the first way to it.
  void _showNode(String target) {
    final path = _draft!.pathTo(target);
    if (path == null) return;
    setState(() {
      _stack
        ..clear()
        ..add(_draft!.rootId);
      for (final (n, i) in path) {
        _stack.add(n.exits[i].next!);
      }
    });
  }

  /// What a node is called in a list: a question's words, a step's name,
  /// the guide a link goes to.
  String _nodeName(GuideNode node) => switch (node) {
    final GuideQuestion q => q.text.isEmpty ? 'A question' : q.text,
    final GuideEnding e => endingName(e, _protocols),
    final GuideLink l => _guideTitle(l.guideId) ?? 'A deleted guide',
  };

  /// The title of the guide [id], or null when it is gone.
  String? _guideTitle(String id) {
    for (final g in ref.watch(guidesProvider).value ?? const <Guide>[]) {
      if (g.id == id) return g.title;
    }
    return null;
  }

  /// What follows an answer or follow-up, in a few words.
  String _follows(Guide draft, GuideNode owner, int index) {
    final next = owner.exits[index].next;
    final node = next == null ? null : draft.node(next);
    if (node == null) return 'Not filled in yet';
    if (node is GuideLink) return 'Go to guide: ${_nodeName(node)}';
    // A Go to: the step lives elsewhere, under its first way in.
    if (!draft.isHome(owner.id, index)) return 'Go to: ${_nodeName(node)}';
    return switch (node) {
      GuideQuestion() => 'Then: ${_nodeName(node)}',
      _ => 'Step: ${_nodeName(node)}',
    };
  }

  /// Whether exit [i] of [owner] can go: a question keeps two answers at
  /// least; a step's follow-ups can all go.
  bool _canRemove(GuideNode owner) => switch (owner) {
    final GuideQuestion q => q.canRemoveAnswer,
    _ => true,
  };

  /// An answer of a question, or a follow-up of a step: its words, and
  /// what follows it.
  Widget _answerRow(Guide draft, GuideNode q, int i, GuideAnswer a) {
    final colors = context.pasColors;
    final follows = _follows(draft, q, i);
    final empty = a.next == null;
    final next = a.next == null ? null : draft.node(a.next!);
    // A Go to, or a link to another guide: it continues elsewhere.
    final shared =
        next is GuideLink || (next != null && !draft.isHome(q.id, i));
    final (kindIcon, kindFill) = switch (next) {
      GuideLink() => (Icons.north_east, MapKind.guide.fill),
      GuideQuestion() => (Icons.help_outline, MapKind.question.fill),
      final GuideEnding e when e.leadsToProtocols => (
        Icons.menu_book_outlined,
        MapKind.protocols.fill,
      ),
      final GuideEnding e when e.remedies.isEmpty => (
        Icons.notes,
        MapKind.note.fill,
      ),
      GuideEnding() => (Icons.medication_outlined, MapKind.remedies.fill),
      _ => (Icons.add, colors.divider),
    };
    return Padding(
      key: ValueKey('answer-row-$i'),
      padding: const EdgeInsets.fromLTRB(PasSpacing.comfortable, 4, 0, 4),
      child: Row(
        children: [
          // Where it leads, by icon and colour, as on the map.
          Container(
            width: 30,
            height: 30,
            margin: const EdgeInsets.only(right: 10),
            decoration: BoxDecoration(
              color: kindFill,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              kindIcon,
              size: 18,
              color: next == null ? colors.conclusionText : Colors.white,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The answer's words, renamed in place by tapping them, as
                // a row's value is in a form.
                _RowField(
                  key: ValueKey('answer-label-${q.id}-$i-${q.exits.length}'),
                  initial: a.label,
                  placeholder: q is GuideQuestion ? 'Answer' : 'Follow-up',
                  onChanged: (v) => _update(
                    (g) => g.withNode(
                      g.node(q.id)!.withExit(i, a.copyWith(label: v.trim())),
                    ),
                  ),
                ),
                InkWell(
                  key: ValueKey('answer-follows-$i'),
                  onTap: () => _openAnswer(q, i),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        if (shared)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Icon(
                              Icons.link,
                              size: 16,
                              color: colors.conclusionText,
                            ),
                          ),
                        Flexible(
                          child: Text(
                            follows,
                            style: PasTypography.bodySmall.copyWith(
                              // A state, not a link: › opens it.
                              color: colors.conclusionText,
                              fontStyle: empty
                                  ? FontStyle.italic
                                  : FontStyle.normal,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Only when it has something to offer: what follows to change,
          // or an answer that can go.
          if (a.next != null || _canRemove(q))
            IconButton(
              key: ValueKey('answer-menu-$i'),
              tooltip: 'More for ${a.label}',
              icon: Icon(Icons.more_horiz, color: colors.conclusionText),
              onPressed: () => _answerMenu(q, i),
            )
          else
            // Keeps every answer field the same width.
            const SizedBox(width: kMinInteractiveDimension),
          IconButton(
            key: ValueKey('answer-open-$i'),
            tooltip: 'Open ${a.label}',
            icon: Icon(Icons.chevron_right, color: colors.conclusionText),
            onPressed: () => _openAnswer(q, i),
          ),
        ],
      ),
    );
  }

  Future<void> _openAnswer(GuideNode q, int i) async {
    final current = _draft!.node(q.id)!.exits[i].next;
    if (current != null) {
      // A Go to opens the step where it lives, with its own path above.
      if (_draft!.isHome(q.id, i) || _draft!.node(current) is GuideLink) {
        _goInto(current);
      } else {
        _showNode(current);
      }
      return;
    }
    await _chooseFollows(q, i);
  }

  Future<void> _answerMenu(GuideNode q, int i) async {
    final draft = _draft!;
    final current = draft.node(q.id)!.exits[i].next;
    final shared =
        current != null &&
        draft.node(current) is! GuideLink &&
        draft.usesOf(current).length > 1;
    final follow = q is GuideEnding;
    final choice = await showSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (current != null)
              ListTile(
                key: const ValueKey('answer-change-follows'),
                leading: const Icon(Icons.swap_horiz),
                title: const Text('Change what follows'),
                onTap: () => Navigator.pop(context, 'change'),
              ),
            if (shared)
              ListTile(
                key: const ValueKey('answer-unlink'),
                leading: const Icon(Icons.link_off),
                title: const Text('Unlink: its own copy'),
                onTap: () => Navigator.pop(context, 'unlink'),
              ),
            if (_canRemove(q))
              ListTile(
                key: const ValueKey('answer-remove'),
                leading: const Icon(Icons.delete_outline),
                title: Text(
                  follow ? 'Remove this follow-up' : 'Remove this answer',
                ),
                onTap: () => Navigator.pop(context, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'change':
        final ok = await _confirmReplace(current!);
        if (!ok || !mounted) return;
        await _chooseFollows(q, i, replacing: true);
      case 'unlink':
        _update((g) => g.unlink(q.id, i, _newId));
      case 'remove':
        final label = q.exits[i].label;
        if (current != null && _draft!.usesOf(current).length == 1) {
          final ok = await confirm(
            context,
            title: 'Remove $label?',
            message: 'What follows it goes too.',
            action: 'Remove',
            destructive: true,
          );
          if (!ok || !mounted) return;
        }
        _update((g) {
          final now = g.node(q.id)!;
          return g
              .withNode(now.withExits([...now.exits]..removeAt(i)))
              .tidied();
        });
    }
  }

  /// Asks before replacing what follows an answer, when it is the only way
  /// to it (it would go).
  Future<bool> _confirmReplace(String current) async {
    if (_draft!.usesOf(current).length > 1) return true;
    return confirm(
      context,
      title: 'Replace what follows?',
      message: 'What follows this answer now goes.',
      action: 'Replace',
      destructive: true,
    );
  }

  /// What follows answer or follow-up [i] of [q]: a question, a step, a Go
  /// to a step already in the guide or to another guide, or a copy.
  Future<void> _chooseFollows(
    GuideNode q,
    int i, {
    bool replacing = false,
  }) async {
    final draft = _draft!;
    final label = q.exits[i].label;
    final targets = _goToTargets(draft, q, i);
    final guides = _otherGuides(draft);
    final choice = await showSheet<String>(
      context: context,
      builder: (context) {
        final colors = context.pasColors;
        ListTile tile(String key, String title, String sub) => ListTile(
          key: ValueKey(key),
          title: Text(title),
          subtitle: Text(sub),
          onTap: () => Navigator.pop(context, key),
        );
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
                  child: Text(
                    'After “$label”',
                    style: PasTypography.bodySmall.copyWith(
                      color: colors.conclusionText,
                    ),
                  ),
                ),
                tile(
                  'follow-question',
                  'Ask another question',
                  'Branch further',
                ),
                tile(
                  'follow-remedies',
                  'Remedies',
                  'Checked against your inventory',
                ),
                tile(
                  'follow-protocols',
                  'Protocols',
                  'Opens a condition’s protocols',
                ),
                tile('follow-note', 'A note', 'Text only'),
                if (targets.isNotEmpty || guides.isNotEmpty)
                  Divider(height: 8, color: colors.divider),
                if (targets.isNotEmpty)
                  tile(
                    'follow-goto-step',
                    'Go to a step in this guide',
                    'Join another path, or go back to one',
                  ),
                if (guides.isNotEmpty)
                  tile(
                    'follow-goto-guide',
                    'Go to another guide',
                    'Carries on from its start',
                  ),
                Divider(height: 8, color: colors.divider),
                tile('follow-copy', 'Copy from', 'Start from a copy'),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'follow-question':
        final node = GuideQuestion.yesNo(_newId(), '');
        _update((g) => g.addAfter(q.id, i, node));
        _goInto(node.id);
      case 'follow-remedies':
        final node = _emptyRemedies();
        _update((g) => g.addAfter(q.id, i, node));
        _goInto(node.id);
      case 'follow-protocols':
        final choice = await pickProtocols(context, protocols: _protocols);
        if (choice == null || !mounted) return;
        final node = withProtocols(GuideEnding(id: _newId()), choice);
        _update((g) => g.addAfter(q.id, i, node));
        _goInto(node.id);
      case 'follow-note':
        final node = GuideEnding(id: _newId());
        _update((g) => g.addAfter(q.id, i, node));
        _goInto(node.id);
      case 'follow-goto-step':
        final picked = await _pickNode(
          title: 'Go to a step',
          footer:
              'It goes to that step itself, not a copy: change it and it '
              'changes for every way to it. To change only one, use Copy '
              'from instead.',
          nodes: targets,
          draft: draft,
        );
        if (picked == null || !mounted) return;
        _update((g) => g.setNext(q.id, i, picked));
      case 'follow-goto-guide':
        final picked = await _pickGuide(guides);
        if (picked == null || !mounted) return;
        _update(
          (g) => g.addAfter(q.id, i, GuideLink(id: _newId(), guideId: picked)),
        );
      case 'follow-copy':
        final picked = await _pickToCopy(draft);
        if (picked == null || !mounted) return;
        _update((g) {
          final (copied, top) = g.copyOf(picked, _newId);
          return copied.setNext(q.id, i, top);
        });
    }
  }

  /// The way to [nodeId], in answers: "Dry and barking › Yes".
  String _pathLabel(Guide draft, String nodeId) {
    final path = draft.pathTo(nodeId) ?? const [];
    return path.isEmpty
        ? 'The start'
        : [for (final (n, i) in path) n.exits[i].label].join(' › ');
  }

  /// The steps and questions exit [i] of [q] can go to: any in the guide
  /// but [q] itself, what it already leads to, and links to other guides
  /// (Go to another guide says those).
  List<GuideNode> _goToTargets(Guide draft, GuideNode q, int i) => [
    for (final n in draft.reachable)
      if (n.id != q.id && n.id != q.exits[i].next && n is! GuideLink) n,
  ];

  /// The user's other guides, A to Z: where a Go to another guide can go.
  List<Guide> _otherGuides(Guide draft) => [
    for (final g in ref.read(guidesProvider).value ?? const <Guide>[])
      if (g.id != draft.id) g,
  ]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

  Future<String?> _pickGuide(List<Guide> guides) => showSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      final colors = context.pasColors;
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(PasSpacing.comfortable),
                child: Text(
                  'Go to another guide',
                  style: PasTypography.title.copyWith(
                    color: colors.evidenceText,
                  ),
                ),
              ),
              for (final g in guides)
                ListTile(
                  key: ValueKey('pick-guide-${g.id}'),
                  leading: const Icon(guideIcon),
                  title: Text(g.title),
                  onTap: () => Navigator.pop(context, g.id),
                ),
              Padding(
                padding: const EdgeInsets.all(PasSpacing.comfortable),
                child: Text(
                  'It carries on from that guide’s start. Back returns here.',
                  style: PasTypography.bodySmall.copyWith(
                    color: colors.conclusionText,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Future<String?> _pickToCopy(Guide draft) => _pickNode(
    title: 'Copy from',
    footer:
        'A question is copied with all that follows it. The copy is its '
        'own: changing it changes nothing else.',
    nodes: draft.reachable,
    draft: draft,
  );

  Future<String?> _pickNode({
    required String title,
    required String footer,
    required List<GuideNode> nodes,
    required Guide draft,
  }) => showSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      final colors = context.pasColors;
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(PasSpacing.comfortable),
                child: Text(
                  title,
                  style: PasTypography.title.copyWith(
                    color: colors.evidenceText,
                  ),
                ),
              ),
              for (final n in nodes)
                ListTile(
                  key: ValueKey('pick-${n.id}'),
                  leading: Icon(
                    n is GuideQuestion
                        ? Icons.help_outline
                        : Icons.flag_outlined,
                  ),
                  title: Text(_nodeName(n)),
                  subtitle: Text(_pathLabel(draft, n.id)),
                  onTap: () => Navigator.pop(context, n.id),
                ),
              Padding(
                padding: const EdgeInsets.all(PasSpacing.comfortable),
                child: Text(
                  footer,
                  style: PasTypography.bodySmall.copyWith(
                    color: colors.conclusionText,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  // ----------------------------------------------------------------- ending

  void _setEnding(GuideEnding Function(GuideEnding) change) {
    _update((g) => g.withNode(change(g.node(_stack.last)! as GuideEnding)));
  }

  Widget _endingView(Guide draft, GuideEnding e, (GuideNode, int)? came) {
    final colors = context.pasColors;
    final uses = draft.usesOf(e.id);
    final others = [
      for (final (q, i) in uses)
        if (came == null || !(q.id == came.$1.id && i == came.$2))
          q.exits[i].label,
    ];
    final hasRemedies = e.groups.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (others.isNotEmpty && came != null)
          Container(
            key: const ValueKey('ending-linked'),
            margin: const EdgeInsets.fromLTRB(
              PasSpacing.page,
              0,
              PasSpacing.page,
              PasSpacing.standard,
            ),
            padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
            decoration: BoxDecoration(
              color: colors.systemTint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.link, size: 18, color: colors.evidenceText),
                const SizedBox(width: PasSpacing.compact),
                Expanded(
                  child: Text(
                    'Also reached from ${others.join(', ')}. Changes here '
                    'change it there too.',
                    style: PasTypography.bodySmall.copyWith(
                      color: colors.evidenceText,
                    ),
                  ),
                ),
                TextButton(
                  key: const ValueKey('ending-unlink'),
                  onPressed: () {
                    _update((g) => g.unlink(came.$1.id, came.$2, _newId));
                    final copy = _draft!.node(came.$1.id)!.exits[came.$2].next!;
                    setState(() => _stack[_stack.length - 1] = copy);
                  },
                  child: const Text('Unlink'),
                ),
              ],
            ),
          ),
        FormSection(
          title: e.id == draft.rootId ? 'Starts with' : 'Leads to',
          rows: [
            Padding(
              padding: const EdgeInsets.all(PasSpacing.compact),
              child: SizedBox(
                width: double.infinity,
                child: CupertinoSlidingSegmentedControl<bool>(
                  key: const ValueKey('ending-kind'),
                  children: const {
                    true: Text(
                      'Protocols',
                      key: ValueKey('ending-kind-protocols'),
                    ),
                    false: Text(
                      'Remedies',
                      key: ValueKey('ending-kind-remedies'),
                    ),
                  },
                  groupValue: e.leadsToProtocols,
                  onValueChanged: (value) async {
                    if (value == null || value == e.leadsToProtocols) return;
                    if (value) {
                      await _chooseProtocols(e);
                    } else {
                      _setGroups(e.id, [LineDraft()]);
                      _setEnding(
                        (n) => n.copyWith(
                          conditions: const [],
                          protocolIds: const [],
                          chooseOne: false,
                        ),
                      );
                      _syncGroups(e.id);
                    }
                  },
                ),
              ),
            ),
            FormRow(
              label: 'Title',
              child: _RowField(
                key: ValueKey('ending-title-${e.id}'),
                initial: e.title ?? '',
                placeholder: 'Optional, e.g. Croupy cough',
                onChanged: (v) =>
                    _setEnding((n) => n.copyWith(title: () => _orNull(v))),
              ),
            ),
          ],
        ),
        if (e.leadsToProtocols) ...[
          // Its protocols under a heading, Change beside it.
          FormCaption(
            () {
              final n = endingProtocols(e, _protocols).length;
              final name = endingName(
                e.copyWith(title: () => null),
                _protocols,
              );
              return n == 0 ? 'No protocols yet' : '$name · $n';
            }(),
            trailing: TextButton(
              key: const ValueKey('ending-protocols'),
              onPressed: () => _chooseProtocols(e),
              child: Text(
                endingProtocols(e, _protocols).isEmpty ? 'Choose' : 'Change',
              ),
            ),
          ),
          EndingProtocolCards(
            ending: e,
            protocols: _protocols,
            keyPrefix: 'ending-protocol',
          ),
          // Only with a choice to make; kept on if a protocol goes later.
          if (e.chooseOne || endingProtocols(e, _protocols).length > 1)
            FormSection(
              rows: [
                // Its own surface, so a tap shows on the card.
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile.adaptive(
                    key: const ValueKey('ending-choose-one'),
                    title: const Text('Choose one'),
                    subtitle: const Text('Says so above the protocols'),
                    value: e.chooseOne,
                    onChanged: (v) =>
                        _setEnding((n) => n.copyWith(chooseOne: v)),
                  ),
                ),
              ],
            ),
        ] else ...[
          for (final (g, draft) in _draftsFor(e).indexed) ...[
            if (g > 0) const OrDivider(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
              child: LineEditor(
                key: ObjectKey(draft),
                line: draft,
                id: 'g$g',
                onChanged: () => _syncGroups(e.id),
                // The "or" between them says they are alternatives.
                heading: _draftsFor(e).length > 1 ? 'Remedies' : null,
                // One set: the ending's own note covers it.
                allowNote: _draftsFor(e).length > 1,
                onMenu: _draftsFor(e).length > 1
                    ? () => _groupMenu(e.id, g)
                    : null,
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: PasSpacing.compact),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const ValueKey('add-group'),
                onPressed: () {
                  _draftsFor(e).add(LineDraft());
                  _syncGroups(e.id);
                },
                child: Text(hasRemedies ? '+ Or' : '+ Add remedies'),
              ),
            ),
          ),
        ],
        FormSection(
          // Named for its level: remedies can have a note of their own.
          title: 'Note for this step',
          rows: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: PasSpacing.comfortable,
              ),
              child: _RowField(
                key: ValueKey('ending-note-${e.id}'),
                initial: e.note ?? '',
                placeholder: hasRemedies
                    ? 'Optional, for the whole step'
                    : e.leadsToProtocols
                    ? 'Optional, e.g. which to start with'
                    : 'What to do',
                maxLines: 8,
                onChanged: (v) =>
                    _setEnding((n) => n.copyWith(note: () => _orNull(v))),
              ),
            ),
          ],
        ),
        FormSection(
          title: 'Follow-ups',
          footer: Text(
            'Shown under the step, by name. None: the guide ends here.',
            style: PasTypography.bodySmall.copyWith(
              color: colors.conclusionText,
            ),
          ),
          rows: [
            for (final (i, a) in e.followUps.indexed)
              _answerRow(draft, e, i, a),
            if (e.canAddFollowUp)
              AddRow(
                key: const ValueKey('add-follow-up'),
                label: 'Add a follow-up',
                onTap: () => _setEnding(
                  (n) => n.copyWith(
                    followUps: [
                      ...n.followUps,
                      GuideAnswer(
                        label: n.followUps.isEmpty
                            ? 'No better'
                            : 'Follow-up ${n.followUps.length + 1}',
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  /// A link to another guide: which, and a way to choose another.
  Widget _linkView(GuideLink l) {
    final colors = context.pasColors;
    final title = _guideTitle(l.guideId);
    return FormSection(
      title: 'Goes to',
      footer: Text(
        'It carries on from that guide’s start. Back returns here.',
        style: PasTypography.bodySmall.copyWith(color: colors.conclusionText),
      ),
      rows: [
        FormRow(
          key: const ValueKey('link-guide'),
          label: 'Guide',
          onTap: () async {
            final picked = await _pickGuide(_otherGuides(_draft!));
            if (picked == null || !mounted) return;
            _update((g) => g.withNode(GuideLink(id: l.id, guideId: picked)));
          },
          child: RowValue(title ?? 'A deleted guide'),
        ),
      ],
    );
  }

  Future<void> _groupMenu(String endingId, int g) async {
    final remove = await showSheet<bool>(
      context: context,
      builder: (context) => SafeArea(
        child: ListTile(
          key: const ValueKey('group-remove'),
          leading: Icon(Icons.delete_outline, color: context.pasColors.error),
          title: Text(
            'Remove this group',
            style: TextStyle(color: context.pasColors.error),
          ),
          onTap: () => Navigator.pop(context, true),
        ),
      ),
    );
    if (remove != true || !mounted) return;
    _groups[endingId]!.removeAt(g).dispose();
    _syncGroups(endingId);
  }

  List<Protocol> get _protocols =>
      ref.watch(protocolsProvider).value ?? const <Protocol>[];

  /// Asks which protocols [e] opens, and makes it a protocols ending.
  Future<void> _chooseProtocols(GuideEnding e) async {
    final choice = await pickProtocols(
      context,
      protocols: _protocols,
      conditions: e.conditions,
      protocolIds: e.protocolIds,
    );
    if (choice == null || !mounted) return;
    _setGroups(e.id, []);
    _setEnding((n) => withProtocols(n, choice));
  }
}

/// A [RowTextField] that keeps its own controller, from [initial]: the
/// editor holds the guide, not the controllers. Keyed by what it edits,
/// so it starts afresh for another node.
class _RowField extends StatefulWidget {
  const _RowField({
    required this.initial,
    required this.onChanged,
    this.placeholder,
    this.maxLines = 1,
    this.autofocus = false,
    super.key,
  });

  final String initial;
  final ValueChanged<String> onChanged;
  final String? placeholder;
  final int maxLines;
  final bool autofocus;

  @override
  State<_RowField> createState() => _RowFieldState();
}

class _RowFieldState extends State<_RowField> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RowTextField(
      controller: _controller,
      placeholder: widget.placeholder,
      minLines: 1,
      maxLines: widget.maxLines,
      autofocus: widget.autofocus,
      textCapitalization: TextCapitalization.sentences,
      clearable: widget.maxLines > 1,
      onChanged: widget.onChanged,
    );
  }
}

String? _orNull(String v) => v.trim().isEmpty ? null : v.trim();
