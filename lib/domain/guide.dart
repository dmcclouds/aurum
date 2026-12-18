import 'package:meta/meta.dart';

import 'protocol.dart';

/// A guide the user writes: their own questions, each answer leading to
/// another question or to an ending, so anyone on the inventory can walk it
/// quickly when it matters. Aurum ships none and never suggests one; it
/// stores what the user wrote, runs it, and checks its remedies against
/// their inventory.
///
/// A tree of [nodes] from [rootId]. Each question is reached from one place
/// only; an ending may be reached from several ("Same ending as"), which is
/// why nodes are kept by id rather than nested. Only endings are shared, so
/// a guide can never loop.
@immutable
class Guide {
  const Guide({
    required this.id,
    required this.title,
    required this.rootId,
    required this.nodes,
    required this.createdAt,
    required this.updatedAt,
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
  final List<String> tags;
  final bool favorite;
  final DateTime createdAt;
  final DateTime updatedAt;

  GuideNode? node(String id) => nodes[id];
  GuideQuestion? get root => switch (nodes[rootId]) {
    final GuideQuestion q => q,
    _ => null,
  };

  /// Every node reachable from the root, root first, each once.
  List<GuideNode> get reachable {
    final seen = <String>{};
    final out = <GuideNode>[];
    void visit(String? id) {
      if (id == null || !seen.add(id)) return;
      final node = nodes[id];
      if (node == null) return;
      out.add(node);
      if (node is GuideQuestion) {
        for (final answer in node.answers) {
          visit(answer.next);
        }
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

  /// Answers with nothing after them yet: what is left to fill in.
  int get unfinished => [
    for (final q in questions)
      for (final a in q.answers)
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
  int depthFrom(String? id, [int guard = 0]) {
    final node = id == null ? null : this.node(id);
    if (node is! GuideQuestion || guard > 64) return 0;
    var most = 0;
    for (final a in node.answers) {
      final d = depthFrom(a.next, guard + 1);
      if (d > most) most = d;
    }
    return 1 + most;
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

  /// Where [nodeId] is reached from: each (question, answer index) whose
  /// answer leads to it. One for a question; one or more for an ending.
  List<(GuideQuestion, int)> usesOf(String nodeId) => [
    for (final q in questions)
      for (final (i, a) in q.answers.indexed)
        if (a.next == nodeId) (q, i),
  ];

  /// The answers that lead from the root to [nodeId], in order: the trail
  /// shown above it ("Dry and barking › Yes"). The first way there, for an
  /// ending reached several ways. Empty for the root, null when [nodeId]
  /// is not in the guide.
  List<(GuideQuestion, int)>? pathTo(String nodeId) {
    if (nodeId == rootId) return const [];
    List<(GuideQuestion, int)>? search(String id, Set<String> seen) {
      if (!seen.add(id)) return null;
      final node = nodes[id];
      if (node is! GuideQuestion) return null;
      for (final (i, a) in node.answers.indexed) {
        final next = a.next;
        if (next == null) continue;
        if (next == nodeId) return [(node, i)];
        final rest = search(next, seen);
        if (rest != null) return [(node, i), ...rest];
      }
      return null;
    }

    return search(rootId, {});
  }

  /// This guide with [node] in place of the node of the same id, or added.
  Guide withNode(GuideNode node) => copyWith(nodes: {...nodes, node.id: node});

  /// Answer [index] of [questionId] leading to [next] (null: nothing yet).
  /// What it led to before, if nothing else reaches it, is removed.
  Guide setNext(String questionId, int index, String? next) {
    final q = nodes[questionId];
    if (q is! GuideQuestion) return this;
    return withNode(
      q.withAnswer(index, q.answers[index].copyWith(next: next)),
    ).tidied();
  }

  /// Answer [index] of [questionId] leading to a new [node] of its own.
  Guide addAfter(String questionId, int index, GuideNode node) =>
      withNode(node).setNext(questionId, index, node.id);

  /// A copy of [nodeId] and everything after it, with new ids, and the id
  /// of the copy. Endings it reaches are copied too, so the copy is its
  /// own: changing it changes nothing else.
  (Guide, String) copyOf(String nodeId, String Function() newId) {
    final ids = <String, String>{};
    final added = <String, GuideNode>{};
    String copy(String id) {
      final done = ids[id];
      if (done != null) return done;
      final node = nodes[id]!;
      final fresh = newId();
      ids[id] = fresh;
      added[fresh] = switch (node) {
        final GuideQuestion q => q.copyWith(
          id: fresh,
          answers: [
            for (final a in q.answers)
              a.next == null || nodes[a.next] == null
                  ? a
                  : a.copyWith(next: copy(a.next!)),
          ],
        ),
        final GuideEnding e => e.copyWith(id: fresh),
      };
      return fresh;
    }

    final top = copy(nodeId);
    return (copyWith(nodes: {...nodes, ...added}), top);
  }

  /// Answer [index] of [questionId] given its own copy of the ending it
  /// shares with other answers ("Unlink").
  Guide unlink(String questionId, int index, String Function() newId) {
    final q = nodes[questionId];
    if (q is! GuideQuestion) return this;
    final next = q.answers[index].next;
    if (next == null || nodes[next] is! GuideEnding) return this;
    final (copied, id) = copyOf(next, newId);
    return copied.setNext(questionId, index, id);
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
    List<String>? tags,
    bool? favorite,
    DateTime? updatedAt,
  }) => Guide(
    id: id,
    title: title ?? this.title,
    rootId: rootId ?? this.rootId,
    nodes: nodes ?? this.nodes,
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

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'rootId': rootId,
    'nodes': [for (final n in reachable) n.toJson()],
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
    if (nodes[rootId] is! GuideQuestion) {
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
          e.key: switch (e.value) {
            final GuideQuestion q => q.copyWith(
              answers: [
                for (final a in q.answers)
                  a.next != null && !nodes.containsKey(a.next)
                      ? a.copyWith(next: null)
                      : a,
              ],
            ),
            final GuideEnding end => end,
          },
      },
      tags: _strings(json['tags']),
      favorite: json['favorite'] == true,
      createdAt: created,
      updatedAt: _date(json['updatedAt']) ?? created,
    );
  }
}

/// A question or an ending.
@immutable
sealed class GuideNode {
  const GuideNode(this.id);

  final String id;

  Map<String, Object?> toJson();

  static GuideNode? fromJson(Map<String, Object?> json) {
    final id = _text(json['id']);
    if (id == null) return null;
    return switch (json['type']) {
      'question' => GuideQuestion.fromJson(id, json),
      'ending' => GuideEnding.fromJson(id, json),
      _ => null,
    };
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

/// Where a guide leads: a condition's protocols, or remedies, never both;
/// with a note either way. Neither is a note alone ("Call the doctor").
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
    this.olderCondition,
    this.groups = const [],
    this.note,
  }) : super(id);

  /// "Croupy cough".
  final String? title;

  /// Conditions whose protocols it opens, all of them, kept current: one
  /// added later is opened too. "Chest cold".
  final List<String> conditions;

  /// Protocols it opens by id, chosen one by one, from any condition.
  final List<String> protocolIds;

  /// The one condition the previous version (which knew only one, and
  /// opened all of its protocols) opens: the first of [conditions], else
  /// that of the first protocol chosen. Kept only for writing.
  final String? olderCondition;
  final List<ProtocolLine> groups;

  /// For the whole ending: "Steam in the bathroom helps either way."
  final String? note;

  bool get leadsToProtocols => conditions.isNotEmpty || protocolIds.isNotEmpty;

  /// Every remedy, each once.
  List<StepRemedy> get remedies {
    final seen = <String>{};
    return [
      for (final line in groups)
        for (final step in line.steps)
          for (final remedy in step.remedies)
            if (seen.add(remedy.key)) remedy,
    ];
  }

  GuideEnding copyWith({
    String? id,
    String? Function()? title,
    List<String>? conditions,
    List<String>? protocolIds,
    String? Function()? olderCondition,
    List<ProtocolLine>? groups,
    String? Function()? note,
  }) => GuideEnding(
    id: id ?? this.id,
    title: title == null ? this.title : title(),
    conditions: conditions ?? this.conditions,
    protocolIds: protocolIds ?? this.protocolIds,
    olderCondition: olderCondition == null
        ? this.olderCondition
        : olderCondition(),
    groups: groups ?? this.groups,
    note: note == null ? this.note : note(),
  );

  @override
  Map<String, Object?> toJson() => {
    'type': 'ending',
    'id': id,
    'title': title,
    // What the previous version reads: one condition, all its protocols.
    'condition': leadsToProtocols
        ? (conditions.firstOrNull ?? olderCondition)
        : null,
    if (leadsToProtocols) ...{
      'conditions': conditions,
      'protocols': protocolIds,
    },
    'groups': [for (final g in groups) g.toJson()],
    'note': note,
  };

  static GuideEnding fromJson(String id, Map<String, Object?> json) {
    final condition = _text(json['condition']);
    // Written before more than one condition: that one, all of it.
    final newer = json['conditions'] is List;
    final conditions = newer ? _strings(json['conditions']) : [?condition];
    final protocolIds = newer ? _strings(json['protocols']) : const <String>[];
    final protocols = conditions.isNotEmpty || protocolIds.isNotEmpty;
    return GuideEnding(
      id: id,
      title: _text(json['title']),
      conditions: conditions,
      protocolIds: protocolIds,
      olderCondition: newer && protocols ? condition : null,
      groups: protocols
          ? const []
          : [for (final g in _maps(json['groups'])) ProtocolLine.fromJson(g)],
      note: _text(json['note']),
    );
  }
}

/// The protocols for [condition]: those with it among their conditions,
/// any case.
List<Protocol> protocolsForCondition(
  String condition,
  Iterable<Protocol> protocols,
) {
  final key = condition.trim().toLowerCase();
  return [
    for (final p in protocols)
      if (p.conditions.any((c) => c.trim().toLowerCase() == key)) p,
  ];
}

/// Whether [ending] opens [p]: chosen, or of a condition it opens whole.
bool endingOpens(GuideEnding ending, Protocol p) {
  if (ending.protocolIds.contains(p.id)) return true;
  final whole = {for (final c in ending.conditions) c.trim().toLowerCase()};
  return p.conditions.any((c) => whole.contains(c.trim().toLowerCase()));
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
