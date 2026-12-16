import 'package:meta/meta.dart';

import 'protocol.dart';

/// What importing a protocol would do, given the protocols already kept.
enum ImportKind {
  /// No protocol of the user's has its title: added.
  add,

  /// One of the user's protocols has the same title: the file's version
  /// replaces it, once the user confirms.
  replace,
}

@immutable
class MatchedProtocol {
  const MatchedProtocol(this.kind, this.protocol, [this.existing]);

  final ImportKind kind;

  /// What would be saved: for a replacement, the file's protocol under the
  /// kept one's id, with the user's tags.
  final Protocol protocol;

  /// The protocol it replaces.
  final Protocol? existing;
}

/// Matches each of [incoming] (a file's protocols) with [existing] ones by
/// title: what it is for, and its name if it has one ("Fever · Banerji").
///
/// Exactly one kept protocol with the title (and only one in the file):
/// [ImportKind.replace]. Otherwise it is added; Aurum never picks which of
/// two protocols to replace.
List<MatchedProtocol> matchExisting(
  List<Protocol> incoming,
  List<Protocol> existing,
) {
  int countOf(Iterable<Protocol> ps, String key) =>
      ps.where((p) => titleKey(p) == key).length;
  return [
    for (final p in incoming)
      if (countOf(existing, titleKey(p)) == 1 &&
          countOf(incoming, titleKey(p)) == 1)
        _replace(existing.firstWhere((e) => titleKey(e) == titleKey(p)), p)
      else
        MatchedProtocol(ImportKind.add, p),
  ];
}

/// The file's version in place of [kept]: its text, lines, remedies and
/// Notes. The user's tags stay (the file's are added), Notes stay when the
/// file has none, and a name the user already confirmed ("Ars" is
/// Arsenicum album) is not asked again.
MatchedProtocol _replace(Protocol kept, Protocol file) {
  final confirmed = <String, StepRemedy>{
    for (final line in kept.lines)
      for (final r in line.remedies)
        if (!r.needsConfirming && r.written.isNotEmpty)
          r.written.toLowerCase(): r,
  };
  StepRemedy reuse(StepRemedy r) =>
      r.needsConfirming ? (confirmed[r.written.toLowerCase()] ?? r) : r;
  return MatchedProtocol(
    ImportKind.replace,
    kept.copyWith(
      conditions: file.conditions,
      name: () => file.name,
      source: () => file.source,
      tags: {...kept.tags, ...file.tags}.toList(),
      notes: () => file.notes ?? kept.notes,
      chooseOne: file.chooseOne,
      lines: [
        for (final line in file.lines)
          line.copyWith(
            steps: [
              for (final step in line.steps)
                step.copyWith(remedies: step.remedies.map(reuse).toList()),
            ],
          ),
      ],
    ),
    kept,
  );
}

/// A protocol's title, ignoring case and spacing: the same title names
/// the same protocol.
String titleKey(Protocol p) =>
    [...p.conditions.map(_norm), _norm(p.name ?? '')].join('|');

String _norm(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
