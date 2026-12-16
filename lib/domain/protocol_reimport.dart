import 'package:meta/meta.dart';

import 'protocol.dart';

/// What importing a protocol would do, given the protocols already kept.
/// Importing only ever adds: nothing of the user's is replaced or merged.
enum ImportKind {
  /// Nothing of the user's is for what it is for: a new entry.
  add,

  /// The user already has protocols for what it is for ("Colds"): it is
  /// added under the same heading, beside them.
  addsTo,

  /// One of the user's protocols says exactly the same, word for word:
  /// offered unticked, since importing it would make a copy.
  same,
}

@immutable
class MatchedProtocol {
  const MatchedProtocol(this.kind, this.protocol, [this.existing = const []]);

  final ImportKind kind;

  /// The file's protocol, as it would be added.
  final Protocol protocol;

  /// The user's protocols under the same heading, to show beside it.
  final List<Protocol> existing;

  /// The heading it goes under, as the user wrote it ("Colds").
  String get heading {
    for (final e in existing) {
      for (final c in e.conditions) {
        if (protocol.conditions.any((p) => _norm(p) == _norm(c))) return c;
      }
    }
    return protocol.condition;
  }
}

/// Matches each of [incoming] (a file's protocols) with the [existing] ones
/// for the same condition, ignoring case and spacing.
List<MatchedProtocol> matchExisting(
  List<Protocol> incoming,
  List<Protocol> existing,
) => [
  for (final p in incoming)
    _match(p, [
      for (final e in existing)
        if (_shareCondition(p, e)) e,
    ]),
];

MatchedProtocol _match(Protocol p, List<Protocol> under) {
  final notes = p.notes != null;
  final key = contentKey(p, notes: notes);
  if (under.any((e) => contentKey(e, notes: notes) == key)) {
    return MatchedProtocol(ImportKind.same, p, under);
  }
  return MatchedProtocol(
    under.isEmpty ? ImportKind.add : ImportKind.addsTo,
    p,
    under,
  );
}

bool _shareCondition(Protocol a, Protocol b) {
  final mine = {for (final c in b.conditions) _norm(c)};
  return a.conditions.any((c) => mine.contains(_norm(c)));
}

/// What a protocol says, ignoring case and spacing, and ignoring what only
/// the user adds in Aurum (tags, favorites, In order or Choose one) and how
/// a written name was settled. Notes count when [notes] is true: a file with no Notes says
/// nothing about the user's own.
String contentKey(Protocol p, {bool notes = true}) => [
  ([for (final c in p.conditions) _norm(c)]..sort()).join(','),
  _norm(p.name ?? ''),
  _norm(p.source ?? ''),
  if (notes) _norm(p.notes ?? ''),
  for (final line in p.lines)
    [
      _norm(line.label ?? ''),
      _norm(line.note ?? ''),
      for (final step in line.steps)
        step.asWritten
            ? _norm(step.note ?? '')
            : [
                for (final r in step.remedies) _norm(r.written),
                step.taken.name,
                _norm(step.frequency ?? ''),
                _norm(step.dose ?? ''),
                _norm(step.onlyIf ?? ''),
                _norm(step.note ?? ''),
              ].join('~'),
    ].join(';'),
].join('|');

String _norm(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
