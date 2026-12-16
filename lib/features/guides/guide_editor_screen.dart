import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../application/guide_service.dart';
import '../../domain/guide.dart';
import '../../domain/product.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_check.dart';
import '../../domain/remedy_finder.dart';
import '../common/widgets.dart';
import '../paywall/paywall.dart';
import '../protocols/protocol_widgets.dart';
import 'guide_map_screen.dart';
import 'guide_run_screen.dart';
import 'guide_widgets.dart';

/// Makes or changes a guide, as an outline: one question at a time, each
/// answer saying what follows; tapping an answer goes into it. Nothing is
/// saved until Save, so trying things is free.
class GuideEditorScreen extends ConsumerStatefulWidget {
  const GuideEditorScreen({this.guideId, this.newTitle, super.key});

  final String? guideId;

  /// A new guide's title, from the New guide prompt.
  final String? newTitle;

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

  /// The answer that leads to [nodeId] from the node before it on the way
  /// in: (question, answer index).
  (GuideQuestion, int)? _cameFrom(int depth) {
    if (depth == 0) return null;
    final parent = _draft!.node(_stack[depth - 1]);
    if (parent is! GuideQuestion) return null;
    for (final (i, a) in parent.answers.indexed) {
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
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    // A node removed by a change further up: back to what still exists.
    while (_stack.length > 1 && draft.node(_stack.last) == null) {
      _stack.removeLast();
    }
    final node = _node;
    final came = _cameFrom(_stack.length - 1);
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
                : came.$1.answers[came.$2].label,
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
            padding: const EdgeInsets.only(bottom: PasSpacing.section),
            children: [
              if (_stack.length > 1) _crumbs(draft),
              switch (node) {
                final GuideQuestion q => _questionView(draft, q),
                final GuideEnding e => _endingView(draft, e, came),
                null => const SizedBox.shrink(),
              },
            ],
          ),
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
      if (came != null) parts.add((came.$1.answers[came.$2].label, d));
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

  // --------------------------------------------------------------- question

  Widget _questionView(Guide draft, GuideQuestion q) {
    final colors = context.pasColors;
    final isRoot = q.id == draft.rootId;
    final allTags = ref.watch(allTagsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isRoot) ...[
          _field(
            key: const ValueKey('guide-title'),
            label: 'Title',
            initial: draft.title,
            hint: 'e.g. Cough',
            onChanged: (v) => _update((g) => g.copyWith(title: v)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
            child: PasTagInput(
              key: const ValueKey('guide-tags'),
              selected: draft.tags,
              suggestions: [
                for (final t in allTags)
                  if (!draft.tags.contains(t)) t,
              ],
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
            ),
          ),
        ],
        SectionLabel(isRoot ? 'Starts by asking' : 'Then ask'),
        _field(
          key: ValueKey('question-text-${q.id}'),
          label: 'Question',
          initial: q.text,
          hint: 'e.g. What is the cough like?',
          onChanged: (v) => _update((g) => g.withNode(q.copyWith(text: v))),
        ),
        if (q.hint != null || _opened.contains('hint-${q.id}'))
          _field(
            key: ValueKey('question-hint-${q.id}'),
            label: 'Hint (optional)',
            initial: q.hint ?? '',
            onChanged: (v) => _update(
              (g) => g.withNode(
                (g.node(q.id)! as GuideQuestion).copyWith(
                  hint: () => v.trim().isEmpty ? null : v,
                ),
              ),
            ),
          ),
        CardList(
          children: [
            for (final (i, a) in q.answers.indexed)
              _answerRow(draft, (draft.node(q.id)! as GuideQuestion), i, a),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: PasSpacing.compact),
          child: Wrap(
            children: [
              if (q.canAddAnswer)
                TextButton(
                  key: const ValueKey('add-answer'),
                  onPressed: () => _update(
                    (g) => g.withNode(
                      q.copyWith(
                        answers: [
                          ...q.answers,
                          GuideAnswer(label: 'Answer ${q.answers.length + 1}'),
                        ],
                      ),
                    ),
                  ),
                  child: const Text('+ Add an answer'),
                ),
              if (q.canAddAnswer &&
                  !q.answers.any((a) => a.label.toLowerCase() == 'not sure'))
                TextButton(
                  key: const ValueKey('add-not-sure'),
                  onPressed: () => _update(
                    (g) => g.withNode(
                      q.copyWith(
                        answers: [
                          ...q.answers,
                          const GuideAnswer(label: 'Not sure'),
                        ],
                      ),
                    ),
                  ),
                  child: const Text('+ Not sure'),
                ),
              if (q.hint == null && !_opened.contains('hint-${q.id}'))
                TextButton(
                  key: const ValueKey('add-hint'),
                  onPressed: () => setState(() => _opened.add('hint-${q.id}')),
                  child: const Text('+ Add a hint'),
                ),
            ],
          ),
        ),
        if (isRoot && draft.unfinished > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PasSpacing.page,
              0,
              PasSpacing.page,
              PasSpacing.compact,
            ),
            child: Text(
              draft.unfinished == 1
                  ? '1 answer still to fill in'
                  : '${draft.unfinished} answers still to fill in',
              key: const ValueKey('guide-unfinished'),
              style: PasTypography.bodySmall.copyWith(
                color: colors.primaryAction,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            PasSpacing.page,
            PasSpacing.compact,
            PasSpacing.page,
            0,
          ),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const ValueKey('guide-try'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      fullscreenDialog: true,
                      builder: (_) => GuideRunScreen(
                        guideId: draft.id,
                        draft: draft,
                        startAt: q.id,
                      ),
                    ),
                  ),
                  child: const Text('Try it'),
                ),
              ),
              const SizedBox(width: PasSpacing.standard),
              Expanded(
                child: OutlinedButton(
                  key: const ValueKey('guide-map-button'),
                  onPressed: _openMap,
                  child: const Text('Map'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _openMap() async {
    final target = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => GuideMapScreen(guide: _draft!, editing: true),
      ),
    );
    if (target == null || !mounted) return;
    final path = _draft!.pathTo(target);
    if (path == null) return;
    setState(() {
      _stack
        ..clear()
        ..add(_draft!.rootId);
      for (final (q, i) in path) {
        _stack.add(q.answers[i].next!);
      }
    });
  }

  /// What follows an answer, in a few words.
  String _follows(Guide draft, GuideQuestion q, int index) {
    final next = q.answers[index].next;
    if (next == null) return '+ Add what follows';
    return switch (draft.node(next)) {
      final GuideQuestion n =>
        'Then: ${n.text.isEmpty ? 'a question' : n.text}',
      final GuideEnding e => () {
        final uses = draft.usesOf(e.id);
        final first = uses.first;
        if (uses.length > 1 && !(first.$1.id == q.id && first.$2 == index)) {
          return 'Same ending as ${first.$1.answers[first.$2].label}';
        }
        return 'Ends: ${endingName(e)}';
      }(),
      null => '+ Add what follows',
    };
  }

  Widget _answerRow(Guide draft, GuideQuestion q, int i, GuideAnswer a) {
    final colors = context.pasColors;
    final follows = _follows(draft, q, i);
    final empty = a.next == null;
    final shared =
        a.next != null &&
        draft.node(a.next!) is GuideEnding &&
        draft.usesOf(a.next!).length > 1;
    return Padding(
      key: ValueKey('answer-row-$i'),
      padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  key: ValueKey('answer-label-${q.id}-$i-${q.answers.length}'),
                  initialValue: a.label,
                  style: PasTypography.bodyLarge.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colors.evidenceText,
                  ),
                  decoration: const InputDecoration(
                    isDense: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: 4),
                  ),
                  onChanged: (v) => _update(
                    (g) => g.withNode(
                      (g.node(q.id)! as GuideQuestion).withAnswer(
                        i,
                        a.copyWith(label: v.trim()),
                      ),
                    ),
                  ),
                ),
                InkWell(
                  key: ValueKey('answer-follows-$i'),
                  onTap: () => _openAnswer(q, i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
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
                              color: empty
                                  ? colors.primaryAction
                                  : colors.conclusionText,
                              fontWeight: empty
                                  ? FontWeight.w600
                                  : FontWeight.w400,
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
          if (a.next != null || q.canRemoveAnswer)
            IconButton(
              key: ValueKey('answer-menu-$i'),
              tooltip: 'More for ${a.label}',
              icon: Icon(Icons.more_horiz, color: colors.conclusionText),
              onPressed: () => _answerMenu(q, i),
            ),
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

  Future<void> _openAnswer(GuideQuestion q, int i) async {
    final current = (_draft!.node(q.id)! as GuideQuestion).answers[i].next;
    if (current != null) {
      _goInto(current);
      return;
    }
    await _chooseFollows(q, i);
  }

  Future<void> _answerMenu(GuideQuestion q, int i) async {
    final draft = _draft!;
    final current = (draft.node(q.id)! as GuideQuestion).answers[i].next;
    final shared =
        current != null &&
        draft.node(current) is GuideEnding &&
        draft.usesOf(current).length > 1;
    final choice = await showPasModalSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (current != null)
              ListTile(
                key: const ValueKey('answer-change-follows'),
                leading: const Icon(Icons.swap_horiz),
                title: const Text('Change what follows…'),
                onTap: () => Navigator.pop(context, 'change'),
              ),
            if (shared)
              ListTile(
                key: const ValueKey('answer-unlink'),
                leading: const Icon(Icons.link_off),
                title: const Text('Unlink: its own copy'),
                onTap: () => Navigator.pop(context, 'unlink'),
              ),
            if (q.canRemoveAnswer)
              ListTile(
                key: const ValueKey('answer-remove'),
                leading: const Icon(Icons.delete_outline),
                title: const Text('Remove this answer'),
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
        final label = q.answers[i].label;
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
          final now = g.node(q.id)! as GuideQuestion;
          return g
              .withNode(now.copyWith(answers: [...now.answers]..removeAt(i)))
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

  /// What follows answer [i] of [q]: another question, an ending, the same
  /// ending as another answer, or a copy.
  Future<void> _chooseFollows(
    GuideQuestion q,
    int i, {
    bool replacing = false,
  }) async {
    final draft = _draft!;
    final label = q.answers[i].label;
    final endings = draft.endings;
    final choice = await showPasModalSheet<String>(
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
                  'End with remedies',
                  'Checked against your inventory',
                ),
                tile(
                  'follow-protocols',
                  'End with protocols',
                  'Opens a condition’s protocols',
                ),
                tile('follow-note', 'End with a note', 'Text only'),
                if (endings.isNotEmpty) ...[
                  Divider(height: 8, color: colors.divider),
                  tile('follow-same', 'Same ending as…', 'Reuse existing'),
                ],
                tile('follow-copy', 'Copy from…', 'Start from a copy'),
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
        final node = GuideEnding(
          id: _newId(),
          groups: const [
            ProtocolLine(steps: [ProtocolStep(remedies: [])]),
          ],
        );
        _update((g) => g.addAfter(q.id, i, node));
        _goInto(node.id);
      case 'follow-protocols':
        final condition = await pickCondition(context, ref);
        if (condition == null || !mounted) return;
        final node = GuideEnding(id: _newId(), condition: condition);
        _update((g) => g.addAfter(q.id, i, node));
        _goInto(node.id);
      case 'follow-note':
        final node = GuideEnding(id: _newId());
        _update((g) => g.addAfter(q.id, i, node));
        _goInto(node.id);
      case 'follow-same':
        final picked = await _pickEnding(draft, q, i);
        if (picked == null || !mounted) return;
        _update((g) => g.setNext(q.id, i, picked));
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
        : [for (final (q, i) in path) q.answers[i].label].join(' › ');
  }

  Future<String?> _pickEnding(Guide draft, GuideQuestion q, int i) => _pickNode(
    title: 'Same ending as',
    footer:
        'Linked endings are one ending: change it in either place and '
        'both change. To change only one, use Copy from instead.',
    nodes: [
      for (final e in draft.endings)
        if (q.answers[i].next != e.id) e,
    ],
    draft: draft,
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
  }) => showPasModalSheet<String>(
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
                  title: Text(switch (n) {
                    final GuideQuestion q =>
                      q.text.isEmpty ? 'A question' : q.text,
                    final GuideEnding e => endingName(e),
                  }),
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

  Widget _endingView(Guide draft, GuideEnding e, (GuideQuestion, int)? came) {
    final colors = context.pasColors;
    final uses = draft.usesOf(e.id);
    final others = [
      for (final (q, i) in uses)
        if (came == null || !(q.id == came.$1.id && i == came.$2))
          q.answers[i].label,
    ];
    final protocols = ref.watch(protocolsProvider).value ?? const <Protocol>[];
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
                    'Also the ending for ${others.join(', ')}. Changes here '
                    'change ${others.length == 1 ? 'both' : 'all'}.',
                    style: PasTypography.bodySmall.copyWith(
                      color: colors.evidenceText,
                    ),
                  ),
                ),
                TextButton(
                  key: const ValueKey('ending-unlink'),
                  onPressed: () {
                    _update((g) => g.unlink(came.$1.id, came.$2, _newId));
                    final copy = (_draft!.node(came.$1.id)! as GuideQuestion)
                        .answers[came.$2]
                        .next!;
                    setState(() => _stack[_stack.length - 1] = copy);
                  },
                  child: const Text('Unlink'),
                ),
              ],
            ),
          ),
        const SectionLabel('Leads to'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
          child: SegmentedButton<bool>(
            key: const ValueKey('ending-kind'),
            segments: const [
              ButtonSegment(value: true, label: Text('Protocols')),
              ButtonSegment(value: false, label: Text('Remedies')),
            ],
            selected: {e.leadsToProtocols},
            showSelectedIcon: false,
            onSelectionChanged: (value) async {
              if (value.single) {
                final condition = await pickCondition(context, ref);
                if (condition == null || !mounted) return;
                _setEnding(
                  (n) => n.copyWith(
                    condition: () => condition,
                    groups: const [],
                    title: () => null,
                  ),
                );
              } else {
                _setEnding(
                  (n) => n.copyWith(
                    condition: () => null,
                    groups: const [
                      ProtocolLine(steps: [ProtocolStep(remedies: [])]),
                    ],
                  ),
                );
              }
            },
          ),
        ),
        const SizedBox(height: PasSpacing.standard),
        if (e.condition case final condition?)
          CardList(
            children: [
              ListTile(
                key: const ValueKey('ending-condition'),
                title: Text(condition),
                subtitle: Text(() {
                  final n = protocolsFor(condition, protocols).length;
                  return n == 0
                      ? 'No protocols for it yet'
                      : n == 1
                      ? '1 protocol'
                      : '$n protocols';
                }()),
                trailing: const Text('Change ›'),
                onTap: () async {
                  final picked = await pickCondition(context, ref);
                  if (picked == null || !mounted) return;
                  _setEnding((n) => n.copyWith(condition: () => picked));
                },
              ),
            ],
          )
        else ...[
          _field(
            key: ValueKey('ending-title-${e.id}'),
            label: 'Title (optional)',
            initial: e.title ?? '',
            hint: 'e.g. Croupy cough',
            onChanged: (v) =>
                _setEnding((n) => n.copyWith(title: () => _orNull(v))),
          ),
          for (final (g, group) in e.groups.indexed) ...[
            if (g > 0) const OrDivider(),
            _groupEditor(e, g, group),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: PasSpacing.compact),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const ValueKey('add-group'),
                onPressed: () => _setEnding(
                  (n) => n.copyWith(
                    groups: [
                      ...n.groups,
                      const ProtocolLine(steps: [ProtocolStep(remedies: [])]),
                    ],
                  ),
                ),
                child: Text(hasRemedies ? '+ Or instead…' : '+ Add remedies'),
              ),
            ),
          ),
        ],
        const SizedBox(height: PasSpacing.compact),
        _field(
          key: ValueKey('ending-note-${e.id}'),
          label: hasRemedies
              ? 'Note for the whole ending (optional)'
              : e.leadsToProtocols
              ? 'Note (which to start with)'
              : 'Note',
          initial: e.note ?? '',
          maxLines: null,
          onChanged: (v) =>
              _setEnding((n) => n.copyWith(note: () => _orNull(v))),
        ),
      ],
    );
  }

  Widget _groupEditor(GuideEnding e, int g, ProtocolLine group) {
    final colors = context.pasColors;
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final main = group.steps.isEmpty
        ? const ProtocolStep(remedies: [])
        : group.steps.first;
    final ifs = group.steps.skip(1).toList();

    void setGroup(ProtocolLine Function(ProtocolLine) change) => _setEnding(
      (n) => n.copyWith(
        groups: [
          for (final (k, line) in n.groups.indexed)
            k == g ? change(line) : line,
        ],
      ),
    );
    void setStep(int s, ProtocolStep Function(ProtocolStep) change) => setGroup(
      (line) {
        final steps = line.steps.isEmpty
            ? [const ProtocolStep(remedies: [])]
            : line.steps;
        return line.copyWith(
          steps: [
            for (final (k, step) in steps.indexed) k == s ? change(step) : step,
          ],
        );
      },
    );
    List<StepRemedy> read(String text) =>
        findRemedies(text, owned: ownedNames(ref), loose: true);

    Widget chips(int s, ProtocolStep step, {bool joins = false}) => Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final (i, r) in step.remedies.indexed) ...[
          if (joins && i > 0)
            JoinLabel(
              step.taken,
              key: ValueKey('group-$g-join-$i'),
              onTap: () => setStep(
                s,
                (st) => st.copyWith(
                  taken: switch (st.taken) {
                    Taken.together => Taken.mixed,
                    Taken.mixed => Taken.alternately,
                    _ => Taken.together,
                  },
                ),
              ),
            ),
          () {
            final check = checkRemedy(r, products);
            return RemedyChip(
              key: ValueKey('group-$g-step-$s-chip-${r.key}'),
              check: check,
              onTap: () async {
                if (check.holding != Holding.unclear) {
                  await tapGuideRemedy(context, ref, check);
                  return;
                }
                final name = await pickRemedyName(
                  context,
                  ref,
                  written: r.written,
                );
                if (name == null) return;
                setStep(
                  s,
                  (st) => st.copyWith(
                    remedies: [
                      for (final x in st.remedies)
                        x.key == r.key ? x.settle(name) : x,
                    ],
                  ),
                );
              },
            );
          }(),
        ],
      ],
    );

    String written(ProtocolStep step) =>
        step.remedies.map((r) => r.written).join(', ');

    return Container(
      key: ValueKey('group-$g'),
      margin: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      decoration: BoxDecoration(
        color: colors.elevatedSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  g == 0 ? 'Remedies' : 'Or instead',
                  style: PasTypography.caption.copyWith(
                    color: colors.conclusionText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (e.groups.length > 1)
                IconButton(
                  key: ValueKey('group-$g-remove'),
                  tooltip: 'Remove this group',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => _setEnding(
                    (n) => n.copyWith(groups: [...n.groups]..removeAt(g)),
                  ),
                ),
            ],
          ),
          TextFormField(
            key: ValueKey('group-$g-remedies-${e.id}-${e.groups.length}'),
            initialValue: written(main),
            decoration: const InputDecoration(
              hintText: 'e.g. Spongia 30, Aconite 200C',
            ),
            onChanged: (v) =>
                setStep(0, (st) => st.copyWith(remedies: read(v))),
          ),
          if (main.remedies.isNotEmpty) ...[
            const SizedBox(height: PasSpacing.compact),
            chips(0, main, joins: true),
          ],
          for (final (k, step) in ifs.indexed) ...[
            const SizedBox(height: PasSpacing.compact),
            Container(
              key: ValueKey('group-$g-if-$k'),
              padding: const EdgeInsets.all(PasSpacing.compact),
              decoration: BoxDecoration(
                color: colors.pageGround,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const IfTag(''),
                      const SizedBox(width: PasSpacing.compact),
                      Expanded(
                        child: TextFormField(
                          key: ValueKey(
                            'group-$g-if-$k-when-${e.id}-${group.steps.length}',
                          ),
                          initialValue: step.onlyIf ?? '',
                          decoration: const InputDecoration(
                            hintText: 'e.g. pain',
                            isDense: true,
                          ),
                          onChanged: (v) => setStep(
                            k + 1,
                            (st) => st.copyWith(onlyIf: () => v.trim()),
                          ),
                        ),
                      ),
                      IconButton(
                        key: ValueKey('group-$g-if-$k-remove'),
                        tooltip: 'Remove',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setGroup(
                          (line) => line.copyWith(
                            steps: [...line.steps]..removeAt(k + 1),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    key: ValueKey(
                      'group-$g-if-$k-remedies-${e.id}-${group.steps.length}',
                    ),
                    initialValue: written(step),
                    decoration: const InputDecoration(
                      hintText: 'e.g. Bell 30',
                      isDense: true,
                    ),
                    onChanged: (v) =>
                        setStep(k + 1, (st) => st.copyWith(remedies: read(v))),
                  ),
                  if (step.remedies.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    chips(k + 1, step),
                  ],
                ],
              ),
            ),
          ],
          if (group.note != null || _opened.contains('${e.id}-note-$g'))
            Padding(
              padding: const EdgeInsets.only(top: PasSpacing.compact),
              child: TextFormField(
                key: ValueKey(
                  'group-$g-instructions-${e.id}-${e.groups.length}',
                ),
                initialValue: group.note ?? '',
                maxLines: null,
                decoration: const InputDecoration(
                  hintText: 'How to take these',
                ),
                onChanged: (v) =>
                    setGroup((line) => line.copyWith(note: () => _orNull(v))),
              ),
            ),
          Wrap(
            children: [
              TextButton(
                key: ValueKey('group-$g-add-if'),
                onPressed: () => setGroup(
                  (line) => line.copyWith(
                    steps: [
                      if (line.steps.isEmpty) const ProtocolStep(remedies: []),
                      ...line.steps,
                      const ProtocolStep(remedies: [], onlyIf: ''),
                    ],
                  ),
                ),
                child: const Text('+ If…'),
              ),
              if (group.note == null && !_opened.contains('${e.id}-note-$g'))
                TextButton(
                  key: ValueKey('group-$g-add-instructions'),
                  onPressed: () =>
                      setState(() => _opened.add('${e.id}-note-$g')),
                  child: const Text('+ Add instructions'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _field({
    required Key key,
    required String label,
    required String initial,
    required ValueChanged<String> onChanged,
    String? hint,
    int? maxLines = 1,
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(
      PasSpacing.page,
      0,
      PasSpacing.page,
      PasSpacing.standard,
    ),
    child: TextFormField(
      key: key,
      initialValue: initial,
      maxLines: maxLines,
      decoration: InputDecoration(labelText: label, hintText: hint),
      onChanged: onChanged,
    ),
  );
}

String? _orNull(String v) => v.trim().isEmpty ? null : v.trim();

/// Asks which condition's protocols an ending opens: one the user has
/// protocols for, or another typed.
Future<String?> pickCondition(BuildContext context, WidgetRef ref) {
  final protocols = ref.read(protocolsProvider).value ?? const <Protocol>[];
  final counts = <String, int>{};
  final shown = <String, String>{};
  for (final p in protocols) {
    for (final c in p.conditions) {
      final key = c.toLowerCase();
      shown.putIfAbsent(key, () => c);
      counts[key] = (counts[key] ?? 0) + 1;
    }
  }
  final keys = counts.keys.toList()..sort();
  return showPasModalSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(PasSpacing.comfortable),
              child: Text(
                'Protocols for',
                style: PasTypography.title.copyWith(
                  color: context.pasColors.evidenceText,
                ),
              ),
            ),
            for (final key in keys)
              ListTile(
                key: ValueKey('condition-${shown[key]}'),
                title: Text(shown[key]!),
                subtitle: Text(
                  counts[key] == 1 ? '1 protocol' : '${counts[key]} protocols',
                ),
                onTap: () => Navigator.pop(context, shown[key]),
              ),
            ListTile(
              key: const ValueKey('condition-other'),
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Another condition…'),
              onTap: () async {
                final typed = await askText(
                  context,
                  title: 'Protocols for',
                  hint: 'e.g. Chest cold',
                  action: 'Done',
                );
                if (!context.mounted) return;
                Navigator.pop(context, _orNull(typed ?? ''));
              },
            ),
          ],
        ),
      ),
    ),
  );
}
