import 'package:meta/meta.dart';

import 'protocol.dart';

/// What importing a protocol would do, given the protocols already kept.
enum ImportKind {
  /// Not in Aurum yet: added.
  add,

  /// In Aurum, with other text: the file's version replaces it.
  update,

  /// Already in Aurum just as the file has it: skipped.
  same,
}

@immutable
class MatchedProtocol {
  const MatchedProtocol(this.kind, this.protocol, [this.existing]);

  final ImportKind kind;

  /// What would be saved: for an update, the kept protocol (its id, tags,
  /// and remedies already confirmed) with the file's text.
  final Protocol protocol;

  /// The protocol it replaces or repeats.
  final Protocol? existing;
}

/// Matches each of [incoming] (a file's protocols) with [existing] ones,
/// so importing a file again never makes copies.
///
/// A protocol whose text is already kept, word for word, is [ImportKind.same].
/// One for the same condition and name as exactly one kept protocol (and the
/// only one in the file) is an [ImportKind.update]. Anything less certain is
/// added, never written over: two protocols are never merged on a guess.
List<MatchedProtocol> matchExisting(
  List<Protocol> incoming,
  List<Protocol> existing,
) {
  final byContent = <String, Protocol>{
    for (final p in existing) contentKey(p): p,
  };
  int countOf(Iterable<Protocol> ps, String key) =>
      ps.where((p) => identityKey(p) == key).length;
  return [
    for (final p in incoming)
      if (byContent[contentKey(p)] case final same?)
        MatchedProtocol(ImportKind.same, p, same)
      else if (countOf(existing, identityKey(p)) == 1 &&
          countOf(incoming, identityKey(p)) == 1)
        _updateOrSame(
          existing.firstWhere((e) => identityKey(e) == identityKey(p)),
          p,
        )
      else
        MatchedProtocol(ImportKind.add, p),
  ];
}

/// An update that would change nothing the file holds (the user's own
/// additions are kept either way) is the same.
MatchedProtocol _updateOrSame(Protocol kept, Protocol file) {
  final update = _update(kept, file);
  return contentKey(update.protocol) == contentKey(kept)
      ? MatchedProtocol(ImportKind.same, file, kept)
      : update;
}

MatchedProtocol _update(Protocol kept, Protocol file) {
  // A step whose text is unchanged keeps its remedies as the user left
  // them (confirmed, changed or removed); in a changed step, remedies the
  // user confirmed are reused by what was written, so nothing is asked
  // twice.
  final keptSteps = <String, ProtocolStep>{
    for (final line in kept.lines)
      for (final step in line.steps)
        if (step.asWritten) _norm(step.text ?? ''): step,
  };
  final confirmed = <String, StepRemedy>{
    for (final line in kept.lines)
      for (final r in line.remedies)
        if (!r.needsConfirming && r.written.isNotEmpty)
          r.written.toLowerCase(): r,
  };
  StepRemedy reuse(StepRemedy r) =>
      r.needsConfirming ? (confirmed[r.written.toLowerCase()] ?? r) : r;
  ProtocolStep stepFor(ProtocolStep step) {
    if (step.asWritten) {
      if (keptSteps[_norm(step.text ?? '')] case final same?) {
        return step.copyWith(remedies: same.remedies);
      }
    }
    return step.copyWith(remedies: step.remedies.map(reuse).toList());
  }

  return MatchedProtocol(
    ImportKind.update,
    kept.copyWith(
      conditions: file.conditions,
      name: () => file.name,
      source: () => file.source ?? kept.source,
      tags: {...kept.tags, ...file.tags}.toList(),
      notes: () => file.notes ?? kept.notes,
      chooseOne: kept.chooseOne || file.chooseOne,
      lines: [
        for (final (i, line) in file.lines.indexed)
          line.copyWith(
            label: () => line.label ?? kept.lines.elementAtOrNull(i)?.label,
            note: () => line.note ?? kept.lines.elementAtOrNull(i)?.note,
            steps: [
              ...line.steps.map(stepFor),
              // Remedies the user added by hand stay.
              if (kept.lines.elementAtOrNull(i) case final keptLine?)
                ...keptLine.steps.where(_isHandAdded),
            ],
          ),
      ],
    ),
    kept,
  );
}

/// A step that only holds remedies added by hand to a written line.
bool _isHandAdded(ProtocolStep step) =>
    !step.asWritten &&
    step.note == null &&
    step.frequency == null &&
    step.dose == null &&
    step.onlyIf == null;

/// What a protocol is for and its name: the same pair names the same
/// protocol.
String identityKey(Protocol p) =>
    [...p.conditions.map(_norm), _norm(p.name ?? '')].join('|');

/// A protocol's text, ignoring case and spacing. What the user added in
/// Aurum (tags, line headings and notes, remedies added by hand) is left
/// out, so a file imported again reads as the same.
String contentKey(Protocol p) {
  final isWritten = p.lines.any((l) => l.steps.any((s) => s.asWritten));
  return _norm(
    [
      ...p.conditions,
      ?p.name,
      ?p.notes,
      for (final line in p.lines)
        for (final step in line.steps)
          if (step.asWritten)
            step.text ?? ''
          else if (!isWritten || !_isHandAdded(step))
            [
              for (final r in step.remedies) r.written,
              ?step.frequency,
              ?step.dose,
              ?step.onlyIf,
              ?step.note,
            ].join(' '),
      '${p.lines.length}',
    ].join('\n'),
  );
}

String _norm(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
