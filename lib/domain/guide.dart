import 'package:meta/meta.dart';

import 'condition_type.dart';
import 'protocol.dart';

/// A guide the user writes: their own questions, each answer leading to
/// another question or to an ending, so anyone on the inventory can walk it
/// quickly when it matters. Aurum ships none and never suggests one; it
/// stores what the user wrote, runs it, and checks its remedies against
/// their inventory.
///
/// It starts at [rootId]: a question, or a step (remedies, protocols or a
/// note) whose follow-ups lead on.
///
/// [nodes] from [rootId], kept by id rather than nested: any node may be
/// reached from several places (Go to a step), and a path may loop back
/// ("No better" back to an earlier step). Each node's exits ([GuideNode.exits]:
/// a question's answers, a step's follow-ups) lead on. A node's home is
/// the first way to it from the root ([pathTo]); the editor and the map show
/// it there, and a link to it everywhere else.
@immutable
class Guide {
  const Guide({
    required this.id,
    required this.title,
    required this.rootId,
    required this.nodes,
    required this.createdAt,
    required this.updatedAt,
    this.source,
    this.reference,
    this.tags = const [],
    this.favorite = false,
  });

  /// A new guide for [title]: one question, answered Yes or No, with
  /// nothing after either yet.
  factory Guide.start({
    required String id,
    required String title,
    required String Function() newId,
    required DateTime now,
    String question = '',
  }) {
    final root = GuideQuestion.yesNo(newId(), question);
    return Guide(
      id: id,
      title: title,
      rootId: root.id,
      nodes: {root.id: root},
      createdAt: now,
      updatedAt: now,
    );
  }

  final String id;

  /// What it is for ("Cough"). Search and the list use it.
  final String title;
  final String rootId;
  final Map<String, GuideNode> nodes;

  /// Who or what it came from: an author, a book, a course.
  final String? source;

  /// Exactly where in [source]: a page, a chart, a web address.
  final String? reference;
  final List<String> tags;
  final bool favorite;
  final DateTime createdAt;
  final DateTime updatedAt;

  GuideNode? node(String id) => nodes[id];
  GuideQuestion? get root => switch (nodes[rootId]) {
    final GuideQuestion q => q,
    _ => null,
  };

  /// What it opens with: a question or a step.
  GuideNode? get start => nodes[rootId];

  /// This guide opening with [node] (a question or a step). What it opened
  /// with follows [node]'s first exit, so nothing is lost; one with nothing
  /// in it yet is replaced.
  Guide startingWith(GuideNode node) {
    final old = start;
    if (old == null || old.isBlank) {
      return copyWith(
        rootId: node.id,
        nodes: {...nodes, node.id: node},
      ).tidied();
    }
    final exits = node.exits.isEmpty
        ? [GuideAnswer(label: 'Next', next: old.id)]
        : [node.exits.first.copyWith(next: old.id), ...node.exits.skip(1)];
    return copyWith(
      rootId: node.id,
      nodes: {...nodes, node.id: node.withExits(exits)},
    );
  }

  /// What it could open with instead, were its start removed: the one
  /// question or step that follows it. Null when more than one does, or
  /// none, as removing it would then lose a path.
  GuideNode? get afterStart {
    final next = {
      for (final a in start?.exits ?? const <GuideAnswer>[]) ?a.next,
    };
    if (next.length != 1) return null;
    final node = nodes[next.single];
    return node == null || node is GuideLink || node.id == rootId ? null : node;
  }

  /// Without its start: it opens with [afterStart].
  Guide withoutStart() {
    final next = afterStart;
    return next == null ? this : copyWith(rootId: next.id).tidied();
  }

  /// Every node reachable from the root, root first, each once.
  List<GuideNode> get reachable {
    final seen = <String>{};
    final out = <GuideNode>[];
    void visit(String? id) {
      if (id == null || !seen.add(id)) return;
      final node = nodes[id];
      if (node == null) return;
      out.add(node);
      for (final exit in node.exits) {
        visit(exit.next);
      }
    }

    visit(rootId);
    return out;
  }

  List<GuideQuestion> get questions => [
    for (final n in reachable)
      if (n is GuideQuestion) n,
  ];

  List<GuideEnding> get endings => [
    for (final n in reachable)
      if (n is GuideEnding) n,
  ];

  /// Its links to other guides.
  List<GuideLink> get links => [
    for (final n in reachable)
      if (n is GuideLink) n,
  ];

  /// The other guides it goes to, each once.
  Set<String> get linkedGuideIds => {for (final l in links) l.guideId};

  /// Answers and follow-ups with nothing after them yet: what is left to
  /// fill in.
  int get unfinished => [
    for (final n in reachable)
      for (final a in n.exits)
        if (a.next == null) a,
  ].length;

  /// Every remedy in its endings, each once.
  List<StepRemedy> get remedies {
    final seen = <String>{};
    return [
      for (final ending in endings)
        for (final line in ending.groups)
          for (final step in line.steps)
            for (final remedy in step.remedies)
              if (seen.add(remedy.key)) remedy,
    ];
  }

  /// The conditions whose protocols its endings open ("Chest cold").
  /// How many questions deep the guide goes from [id], counting it: 0 at
  /// an ending or nothing.
  /// Through steps' follow-ups too; a way back to a node already on the
  /// path counts nothing more, so a loop is never followed round.
  int depthFrom(String? id) {
    final memo = <String, int>{};
    final onPath = <String>{};
    int depth(String? id) {
      if (id == null || onPath.contains(id)) return 0;
      final node = nodes[id];
      if (node == null) return 0;
      if (memo[id] case final known?) return known;
      onPath.add(id);
      var most = 0;
      for (final a in node.exits) {
        final d = depth(a.next);
        if (d > most) most = d;
      }
      onPath.remove(id);
      return memo[id] = (node is GuideQuestion ? 1 : 0) + most;
    }

    return depth(id);
  }

  /// The conditions its endings open whole, each once.
  List<String> get linkedConditions {
    final seen = <String>{};
    return [
      for (final ending in endings)
        for (final c in ending.conditions)
          if (seen.add(c.toLowerCase())) c,
    ];
  }

  /// The protocols its endings open one by one, each once.
  Set<String> get linkedProtocolIds => {
    for (final ending in endings) ...ending.protocolIds,
  };

  /// Where [nodeId] is reached from: each (node, exit index) whose answer
  /// or follow-up leads to it, its home first.
  List<(GuideNode, int)> usesOf(String nodeId) {
    final home = homeOf(nodeId);
    final uses = [
      for (final n in reachable)
        for (final (i, a) in n.exits.indexed)
          if (a.next == nodeId) (n, i),
    ];
    if (home == null) return uses;
    return [
      home,
      for (final u in uses)
        if (!(u.$1.id == home.$1.id && u.$2 == home.$2)) u,
    ];
  }

  /// The exit that is [nodeId]'s home: the last of [pathTo]. Null for the
  /// root, or a node not in the guide.
  (GuideNode, int)? homeOf(String nodeId) => pathTo(nodeId)?.lastOrNull;

  /// Whether exit [index] of [ownerId] is where its node lives, rather
  /// than a Go to it.
  bool isHome(String ownerId, int index) {
    final owner = nodes[ownerId];
    if (owner == null || index >= owner.exits.length) return false;
    final next = owner.exits[index].next;
    if (next == null) return false;
    final home = homeOf(next);
    return home != null && home.$1.id == ownerId && home.$2 == index;
  }

  /// The exits that lead from the root to [nodeId], in order: the trail
  /// shown above it ("Dry and barking › Yes"). For a node reached several
  /// ways, its home: the shortest way, then the first answer's, so a Go to
  /// added further down never moves a step from where it was. Empty for
  /// the root, null when [nodeId] is not in the guide.
  List<(GuideNode, int)>? pathTo(String nodeId) {
    if (nodeId == rootId) return const [];
    // Breadth first: each node's way in is fixed the first time it is met.
    final cameBy = <String, (GuideNode, int)>{};
    final queue = [rootId];
    final seen = {rootId};
    for (var at = 0; at < queue.length && !cameBy.containsKey(nodeId); at++) {
      final node = nodes[queue[at]];
      if (node == null) continue;
      for (final (i, a) in node.exits.indexed) {
        final next = a.next;
        if (next == null || !nodes.containsKey(next) || !seen.add(next)) {
          continue;
        }
        cameBy[next] = (node, i);
        queue.add(next);
      }
    }
    if (!cameBy.containsKey(nodeId)) return null;
    final path = <(GuideNode, int)>[];
    for (var id = nodeId; id != rootId; id = cameBy[id]!.$1.id) {
      path.add(cameBy[id]!);
    }
    return path.reversed.toList();
  }

  /// This guide with [node] in place of the node of the same id, or added.
  Guide withNode(GuideNode node) => copyWith(nodes: {...nodes, node.id: node});

  /// Exit [index] of [ownerId] (an answer, or a follow-up) leading to
  /// [next] (null: nothing yet). What it led to before, if nothing else
  /// reaches it, is removed.
  Guide setNext(String ownerId, int index, String? next) {
    final owner = nodes[ownerId];
    if (owner == null || index >= owner.exits.length) return this;
    return withNode(
      owner.withExit(index, owner.exits[index].copyWith(next: next)),
    ).tidied();
  }

  /// Exit [index] of [ownerId] leading to a new [node] of its own.
  Guide addAfter(String ownerId, int index, GuideNode node) =>
      withNode(node).setNext(ownerId, index, node.id);

  /// The nodes that live under [nodeId]: it, and each node whose home path
  /// passes through it. What a copy of it copies.
  Set<String> ownedBy(String nodeId) {
    final owned = {nodeId};
    for (final n in reachable) {
      final path = pathTo(n.id);
      if (path == null) continue;
      if (path.any((step) => step.$1.id == nodeId)) owned.add(n.id);
    }
    return owned;
  }

  /// A copy of [nodeId] and what lives under it ([ownedBy]), with new ids,
  /// and the id of the copy: changing it changes nothing else. A Go to
  /// from inside it to a step elsewhere still goes there.
  (Guide, String) copyOf(String nodeId, String Function() newId) {
    final owned = ownedBy(nodeId);
    final ids = {for (final id in owned) id: newId()};
    final added = <String, GuideNode>{
      for (final id in owned)
        if (nodes[id] case final node?)
          ids[id]!: node
              .withExits([
                for (final a in node.exits)
                  a.next != null && ids.containsKey(a.next)
                      ? a.copyWith(next: ids[a.next])
                      : a,
              ])
              .withId(ids[id]!),
    };
    return (copyWith(nodes: {...nodes, ...added}), ids[nodeId]!);
  }

  /// Exit [index] of [ownerId] given its own copy of the step it shares
  /// with other answers ("Unlink").
  Guide unlink(String ownerId, int index, String Function() newId) {
    final owner = nodes[ownerId];
    if (owner == null || index >= owner.exits.length) return this;
    final next = owner.exits[index].next;
    if (next == null || nodes[next] == null) return this;
    final (copied, id) = copyOf(next, newId);
    return copied.setNext(ownerId, index, id);
  }

  /// Without nodes nothing reaches any more.
  Guide tidied() {
    final keep = {for (final n in reachable) n.id};
    if (keep.length == nodes.length) return this;
    return copyWith(
      nodes: {
        for (final e in nodes.entries)
          if (keep.contains(e.key)) e.key: e.value,
      },
    );
  }

  Guide copyWith({
    String? title,
    String? rootId,
    Map<String, GuideNode>? nodes,
    String? Function()? source,
    String? Function()? reference,
    List<String>? tags,
    bool? favorite,
    DateTime? updatedAt,
  }) => Guide(
    id: id,
    title: title ?? this.title,
    rootId: rootId ?? this.rootId,
    nodes: nodes ?? this.nodes,
    source: source == null ? this.source : source(),
    reference: reference == null ? this.reference : reference(),
    tags: tags ?? this.tags,
    favorite: favorite ?? this.favorite,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  /// The same guide with its endings' protocols renamed by [ids] (a
  /// protocol's id in a file → the one it was saved as). Others are kept
  /// as they are, or with [keepOthers] false left out.
  Guide withProtocolIds(Map<String, String> ids, {bool keepOthers = true}) =>
      copyWith(
        nodes: {
          for (final e in nodes.entries)
            e.key: switch (e.value) {
              final GuideEnding end => end.copyWith(
                protocolIds: [
                  for (final id in end.protocolIds)
                    ?(ids[id] ?? (keepOthers ? id : null)),
                ],
              ),
              final node => node,
            },
        },
      );

  /// The same guide with its links to other guides renamed by [ids] (a
  /// guide's id in a file → the one it was saved as). Others are kept.
  Guide withGuideIds(Map<String, String> ids) => copyWith(
    nodes: {
      for (final e in nodes.entries)
        e.key: switch (e.value) {
          final GuideLink link when ids.containsKey(link.guideId) => GuideLink(
            id: link.id,
            guideId: ids[link.guideId]!,
          ),
          final node => node,
        },
    },
  );

  /// Versions before a guide could start with a step need a question first:
  /// they put an empty one in place of anything else, and lose the step.
  /// So a starting step is stored behind one, which they show and
  /// [fromJson] takes away again.
  static const _leadInText = 'Ready to start?';
  static String _leadInId(String stepId) => 'start-$stepId';

  GuideQuestion? get _leadIn => start is GuideEnding
      ? GuideQuestion.yesNo(
          _leadInId(rootId),
          _leadInText,
        ).withAnswer(0, GuideAnswer(label: 'Yes', next: rootId))
      : null;

  /// The step behind [root], when it is a stored lead-in that nobody has
  /// changed and nothing goes back to; else null.
  static String? _stepBehind(GuideNode? root, Map<String, GuideNode> nodes) {
    if (root is! GuideQuestion || root.answers.length != 2) return null;
    final [yes, no] = root.answers;
    final step = yes.next;
    if (step == null ||
        nodes[step] is! GuideEnding ||
        root.id != _leadInId(step) ||
        root.text != _leadInText ||
        root.hint != null ||
        yes.label != 'Yes' ||
        no.label != 'No' ||
        no.next != null) {
      return null;
    }
    final goneBackTo = nodes.values.any(
      (n) => n.exits.any((a) => a.next == root.id),
    );
    return goneBackTo ? null : step;
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'rootId': _leadIn?.id ?? rootId,
    'nodes': [?_leadIn?.toJson(), for (final n in reachable) n.toJson()],
    if (source != null) 'source': source,
    if (reference != null) 'reference': reference,
    'tags': tags,
    if (favorite) 'favorite': true,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  /// Reads a stored guide. Lenient: unknown fields are ignored, a node that
  /// does not read is left out, and an answer leading to a missing node
  /// shows as not filled in yet.
  static Guide fromJson(Map<String, Object?> json) {
    final created = _date(json['createdAt']) ?? DateTime.utc(2026);
    final nodes = <String, GuideNode>{};
    for (final raw in _maps(json['nodes'])) {
      final node = GuideNode.fromJson(raw);
      if (node != null) nodes[node.id] = node;
    }
    var rootId = _text(json['rootId']) ?? '';
    if (_stepBehind(nodes[rootId], nodes) case final step?) {
      nodes.remove(rootId);
      rootId = step;
    }
    if (nodes[rootId] is! GuideQuestion && nodes[rootId] is! GuideEnding) {
      final root = GuideQuestion.yesNo(rootId.isEmpty ? 'root' : rootId, '');
      rootId = root.id;
      nodes[rootId] = root;
    }
    return Guide(
      id: json['id']! as String,
      title: _text(json['title']) ?? '',
      rootId: rootId,
      nodes: {
        for (final e in nodes.entries)
          e.key: e.value.withExits([
            for (final a in e.value.exits)
              a.next != null && !nodes.containsKey(a.next)
                  ? a.copyWith(next: null)
                  : a,
          ]),
      },
      source: _text(json['source']),
      reference: _text(json['reference']),
      tags: _strings(json['tags']),
      favorite: json['favorite'] == true,
      createdAt: created,
      updatedAt: _date(json['updatedAt']) ?? created,
    );
  }
}

/// A question, a step (remedies, protocols or a note) or a link to another
/// guide.
@immutable
sealed class GuideNode {
  const GuideNode(this.id);

  final String id;

  /// Where it can lead: a question's answers, a step's follow-ups; none
  /// for a link, which carries on in its guide.
  List<GuideAnswer> get exits;

  /// Whether nothing has been written in it yet.
  bool get isBlank;

  /// The same node with [exits] in place of its own.
  GuideNode withExits(List<GuideAnswer> exits);

  /// The same node under another id.
  GuideNode withId(String id);

  /// Exit [index] replaced by [exit].
  GuideNode withExit(int index, GuideAnswer exit) =>
      withExits([for (final (i, a) in exits.indexed) i == index ? exit : a]);

  Map<String, Object?> toJson();

  static GuideNode? fromJson(Map<String, Object?> json) {
    final id = _text(json['id']);
    if (id == null) return null;
    return switch (json['type']) {
      'question' => GuideQuestion.fromJson(id, json),
      'ending' => GuideEnding.fromJson(id, json),
      'guide' => GuideLink.fromJson(id, json),
      _ => null,
    };
  }
}

/// Goes to another guide, which carries on from its start.
@immutable
class GuideLink extends GuideNode {
  const GuideLink({required String id, required this.guideId}) : super(id);

  final String guideId;

  @override
  List<GuideAnswer> get exits => const [];

  @override
  bool get isBlank => false;

  @override
  GuideLink withExits(List<GuideAnswer> exits) => this;

  @override
  GuideLink withId(String id) => GuideLink(id: id, guideId: guideId);

  @override
  Map<String, Object?> toJson() => {
    'type': 'guide',
    'id': id,
    'guide': guideId,
  };

  static GuideLink? fromJson(String id, Map<String, Object?> json) {
    final guide = _text(json['guide']);
    return guide == null ? null : GuideLink(id: id, guideId: guide);
  }
}

/// Answers a question can have: two at least, five at most, so each stays
/// a big button.
const minAnswers = 2;
const maxAnswers = 5;

/// One question and its answers, in the author's words.
@immutable
class GuideQuestion extends GuideNode {
  const GuideQuestion({
    required String id,
    required this.text,
    required this.answers,
    this.hint,
  }) : super(id);

  /// A new question answered Yes or No, nothing after either yet.
  const GuideQuestion.yesNo(String id, String text)
    : this(
        id: id,
        text: text,
        answers: const [
          GuideAnswer(label: 'Yes'),
          GuideAnswer(label: 'No'),
        ],
      );

  /// "What is the cough like?"
  final String text;

  /// "Listen for a moment before choosing."
  final String? hint;
  final List<GuideAnswer> answers;

  bool get canAddAnswer => answers.length < maxAnswers;
  bool get canRemoveAnswer => answers.length > minAnswers;

  @override
  List<GuideAnswer> get exits => answers;

  @override
  bool get isBlank =>
      text.trim().isEmpty &&
      hint == null &&
      answers.length == 2 &&
      answers[0].label == 'Yes' &&
      answers[1].label == 'No' &&
      answers.every((a) => a.next == null);

  @override
  GuideQuestion withExits(List<GuideAnswer> exits) => copyWith(answers: exits);

  @override
  GuideQuestion withId(String id) => copyWith(id: id);

  GuideQuestion withAnswer(int index, GuideAnswer answer) => copyWith(
    answers: [for (final (i, a) in answers.indexed) i == index ? answer : a],
  );

  GuideQuestion copyWith({
    String? id,
    String? text,
    String? Function()? hint,
    List<GuideAnswer>? answers,
  }) => GuideQuestion(
    id: id ?? this.id,
    text: text ?? this.text,
    hint: hint == null ? this.hint : hint(),
    answers: answers ?? this.answers,
  );

  @override
  Map<String, Object?> toJson() => {
    'type': 'question',
    'id': id,
    'text': text,
    'hint': hint,
    'answers': [for (final a in answers) a.toJson()],
  };

  static GuideQuestion fromJson(String id, Map<String, Object?> json) {
    final answers = [
      for (final a in _maps(json['answers'])) GuideAnswer.fromJson(a),
    ];
    return GuideQuestion(
      id: id,
      text: _text(json['text']) ?? '',
      hint: _text(json['hint']),
      answers: answers.length >= minAnswers
          ? answers
          : [
              ...answers,
              for (var i = answers.length; i < minAnswers; i++)
                GuideAnswer(label: i == 0 ? 'Yes' : 'No'),
            ],
    );
  }
}

/// One answer: its words, and the node it leads to (null: nothing yet).
@immutable
class GuideAnswer {
  const GuideAnswer({required this.label, this.next});

  final String label;
  final String? next;

  GuideAnswer copyWith({String? label, Object? next = _keep}) => GuideAnswer(
    label: label ?? this.label,
    next: identical(next, _keep) ? this.next : next as String?,
  );

  Map<String, Object?> toJson() => {'label': label, 'next': next};

  static GuideAnswer fromJson(Map<String, Object?> json) =>
      GuideAnswer(label: _text(json['label']) ?? '', next: _text(json['next']));
}

const _keep = Object();

/// A step a guide leads to: a condition's protocols, or remedies, never
/// both; with a note either way. Neither is a note alone ("Call the
/// doctor"). Its [followUps] lead on from it ("No better"); with none, the
/// guide ends there. (Stored as an "ending", its name before follow-ups.)
///
/// Remedies come in [groups], each an alternative ("or instead"): one
/// protocol line each, its first step the remedies taken (and, mixed or
/// alternately), any further steps remedies taken only "If" something
/// applies, and its note how to take the group.
@immutable
class GuideEnding extends GuideNode {
  const GuideEnding({
    required String id,
    this.title,
    this.conditions = const [],
    this.protocolIds = const [],
    this.chooseOne = false,
    this.groups = const [],
    this.note,
    this.followUps = const [],
  }) : super(id);

  /// "Croupy cough".
  final String? title;

  /// Conditions whose protocols it opens, all of them, kept current: one
  /// added later is opened too. "Chest cold".
  final List<String> conditions;

  /// Protocols it opens by id, chosen one by one, from any condition.
  final List<String> protocolIds;

  /// Whether its protocols are alternatives: "Choose one" shows above them.
  final bool chooseOne;

  final List<ProtocolLine> groups;

  /// For the whole step: "Steam in the bathroom helps either way."
  final String? note;

  /// What may come after it, each named as the author wants ("No better",
  /// "Next"): none to [maxAnswers].
  final List<GuideAnswer> followUps;

  bool get canAddFollowUp => followUps.length < maxAnswers;

  @override
  List<GuideAnswer> get exits => followUps;

  @override
  GuideEnding withExits(List<GuideAnswer> exits) => copyWith(followUps: exits);

  @override
  GuideEnding withId(String id) => copyWith(id: id);

  @override
  bool get isBlank =>
      title == null &&
      note == null &&
      !leadsToProtocols &&
      followUps.isEmpty &&
      groups.every(
        (g) => g.note == null && g.steps.every((s) => s.allRemedies.isEmpty),
      );

  /// Text only: no remedies, no protocols.
  bool get isNote => !leadsToProtocols && remedies.isEmpty;

  bool get leadsToProtocols => conditions.isNotEmpty || protocolIds.isNotEmpty;

  /// Every remedy, each once.
  List<StepRemedy> get remedies {
    final seen = <String>{};
    return [
      for (final line in groups)
        for (final step in line.steps)
          for (final remedy in step.allRemedies)
            if (seen.add(remedy.key)) remedy,
    ];
  }

  GuideEnding copyWith({
    String? id,
    String? Function()? title,
    List<String>? conditions,
    List<String>? protocolIds,
    bool? chooseOne,
    List<ProtocolLine>? groups,
    String? Function()? note,
    List<GuideAnswer>? followUps,
  }) => GuideEnding(
    id: id ?? this.id,
    title: title == null ? this.title : title(),
    conditions: conditions ?? this.conditions,
    protocolIds: protocolIds ?? this.protocolIds,
    chooseOne: chooseOne ?? this.chooseOne,
    groups: groups ?? this.groups,
    note: note == null ? this.note : note(),
    followUps: followUps ?? this.followUps,
  );

  @override
  Map<String, Object?> toJson() => {
    'type': 'ending',
    'id': id,
    'title': title,
    if (leadsToProtocols) ...{
      'conditions': conditions,
      'protocols': protocolIds,
      if (chooseOne) 'chooseOne': true,
    },
    'groups': [for (final g in groups) g.toJson()],
    'note': note,
    if (followUps.isNotEmpty)
      'followUps': [for (final a in followUps) a.toJson()],
  };

  static GuideEnding fromJson(String id, Map<String, Object?> json) {
    final conditions = _strings(json['conditions']);
    final protocolIds = _strings(json['protocols']);
    final protocols = conditions.isNotEmpty || protocolIds.isNotEmpty;
    return GuideEnding(
      id: id,
      title: _text(json['title']),
      conditions: conditions,
      protocolIds: protocolIds,
      chooseOne: protocols && json['chooseOne'] == true,
      groups: protocols
          ? const []
          : [for (final g in _maps(json['groups'])) ProtocolLine.fromJson(g)],
      note: _text(json['note']),
      followUps: [
        for (final a in _maps(json['followUps']).take(maxAnswers))
          GuideAnswer.fromJson(a),
      ],
    );
  }
}

/// Whether [ending] opens [p]: chosen, or of a condition it opens whole,
/// with its types (Cough opens Cough › Gagging too, new ones included).
bool endingOpens(GuideEnding ending, Protocol p) {
  if (ending.protocolIds.contains(p.id)) return true;
  return p.conditions.any(
    (c) => ending.conditions.any((whole) => isUnderCondition(c, whole)),
  );
}

/// The protocols [ending] opens, from [all], under their conditions: each
/// condition once, A to Z, its protocols in the order of [all], each
/// protocol once (under the first of its conditions the ending opens
/// whole, else its first). A condition opened whole with none yet is
/// there, empty.
List<(String condition, List<Protocol> protocols)> endingSections(
  GuideEnding ending,
  Iterable<Protocol> all,
) {
  final whole = {for (final c in ending.conditions) c.trim().toLowerCase(): c};
  final named = <String, String>{...whole};
  final under = <String, List<Protocol>>{for (final k in whole.keys) k: []};
  for (final p in all) {
    if (!endingOpens(ending, p)) continue;
    final keys = [for (final c in p.conditions) c.trim().toLowerCase()];
    final key =
        keys.where(whole.containsKey).firstOrNull ?? keys.firstOrNull ?? '';
    named.putIfAbsent(key, () => key.isEmpty ? '' : p.conditions.first);
    (under[key] ??= []).add(p);
  }
  final keys = under.keys.toList()..sort();
  return [for (final k in keys) (named[k]!, under[k]!)];
}

/// The protocols [ending] opens, in [endingSections] order.
List<Protocol> endingProtocols(GuideEnding ending, Iterable<Protocol> all) => [
  for (final (_, protocols) in endingSections(ending, all)) ...protocols,
];

String? _text(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

List<String> _strings(Object? value) => value is List
    ? [
        for (final item in value)
          if (_text(item) case final String text) text,
      ]
    : const [];

List<Map<String, Object?>> _maps(Object? value) => value is List
    ? [
        for (final item in value)
          if (item is Map) item.cast<String, Object?>(),
      ]
    : const [];

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toUtc() : null;
