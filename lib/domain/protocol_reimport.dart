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

  /// For [ImportKind.same]: the user's protocol saying the same, which
  /// anything pointing at the file's one (a guide) points at instead.
  Protocol? get same {
    if (kind != ImportKind.same) return null;
    final notes = protocol.notes != null;
    final alsoCalled = protocol.alsoCalled.isNotEmpty;
    final key = contentKey(protocol, notes: notes, alsoCalled: alsoCalled);
    for (final e in existing) {
      if (contentKey(e, notes: notes, alsoCalled: alsoCalled) == key) return e;
    }
    return null;
  }

  /// The heading it goes under, as the user wrote it ("Colds").
  String get heading {
    final names = {
      for (final c in [...protocol.conditions, ...protocol.alsoCalled])
        _norm(c),
    };
    for (final e in existing) {
      for (final c in e.conditions) {
        if (names.contains(_norm(c))) return c;
      }
    }
    // Found by another name only: under the user's own first condition.
    return existing.isEmpty ? protocol.condition : existing.first.condition;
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
  final alsoCalled = p.alsoCalled.isNotEmpty;
  final key = contentKey(p, notes: notes, alsoCalled: alsoCalled);
  if (under.any(
    (e) => contentKey(e, notes: notes, alsoCalled: alsoCalled) == key,
  )) {
    return MatchedProtocol(ImportKind.same, p, under);
  }
  return MatchedProtocol(
    under.isEmpty ? ImportKind.add : ImportKind.addsTo,
    p,
    under,
  );
}

/// Whether [a] and [b] are for the same thing: a condition or another
/// name either goes by ("Colds" also called "Common cold").
bool _shareCondition(Protocol a, Protocol b) {
  final mine = {
    for (final c in [...b.conditions, ...b.alsoCalled]) _norm(c),
  };
  return [...a.conditions, ...a.alsoCalled].any((c) => mine.contains(_norm(c)));
}

/// What a protocol says, ignoring case and spacing, and ignoring what only
/// the user adds in Aurum (tags, favorites, Multi-line) and how a remedy
/// was written: "bry 30" is Bryonia alba 30C. Names settled while
/// importing are settled before comparing, so a file imported again
/// matches. Notes and other names count when [notes]
/// and [alsoCalled] are true: a file without them says nothing about the
/// user's own.
String contentKey(Protocol p, {bool notes = true, bool alsoCalled = true}) => [
  ([for (final c in p.conditions) _norm(c)]..sort()).join(','),
  if (alsoCalled) ([for (final c in p.alsoCalled) _norm(c)]..sort()).join(','),
  _norm(p.source ?? ''),
  _norm(p.reference ?? ''),
  if (notes) _norm(p.notes ?? ''),
  for (final line in p.lines)
    [
      _norm(line.note ?? ''),
      for (final step in line.steps)
        [
          for (final r in step.remedies)
            // Its remedy and potency; a group's, with how they are taken.
            '${_norm(r.key)}@${_norm(r.frequency ?? '')}'
                '${r.partsTimed ? '@${[for (final p in r.parts) _norm(p.frequency ?? '')].join('/')}' : ''}',
          step.taken.name,
          _norm(step.frequency ?? ''),
          _norm(step.onlyIf ?? ''),
          _norm(step.after ?? ''),
        ].join('~'),
    ].join(';'),
].join('|');

String _norm(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
