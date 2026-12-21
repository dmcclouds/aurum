import 'package:meta/meta.dart';

import 'protocol.dart';

/// The names the user settled in earlier imports ("Arsenicum" means
/// Arsenicum album), as JSON: their own choices, used again.
const nameChoicesKey = 'protocols.importNames';

/// A remedy name Aurum would not decide alone, and how often it is
/// written.
@immutable
class NameToConfirm {
  const NameToConfirm(this.written, this.rows);

  /// The name as written ("Arsenicum").
  final String written;

  /// How many remedies were written so.
  final int rows;
}

/// Each name in [written] once, with how often it is written, most first.
/// Case is ignored ("Arsenicum", "arsenicum"): the first spelling shows.
List<NameToConfirm> countNames(Iterable<String> written) {
  final counts = <String, int>{};
  final shown = <String, String>{};
  for (final w in written) {
    final key = w.toLowerCase();
    shown.putIfAbsent(key, () => w);
    counts[key] = (counts[key] ?? 0) + 1;
  }
  return [for (final e in counts.entries) NameToConfirm(shown[e.key]!, e.value)]
    ..sort((a, b) => b.rows.compareTo(a.rows));
}

/// Applies the user's choices for unsure names ("Arsenicum" means
/// Arsenicum album) to every remedy written so. A name with no choice stays
/// as it is.
List<Protocol> applyNameChoices(
  List<Protocol> protocols,
  Map<String, String> choices,
) {
  final byName = {
    for (final e in choices.entries) e.key.toLowerCase(): e.value,
  };
  return _applyNameChoices(protocols, byName);
}

List<Protocol> _applyNameChoices(
  List<Protocol> protocols,
  Map<String, String> choices,
) => [
  for (final protocol in protocols)
    protocol.copyWith(
      lines: [
        for (final line in protocol.lines)
          line.copyWith(
            steps: [
              for (final step in line.steps)
                step.copyWith(
                  remedies: [
                    for (final r in step.remedies) _settled(r, choices),
                  ],
                ),
            ],
          ),
      ],
    ),
];

/// [r] with its name settled by [choices], inside a mix too.
StepRemedy _settled(StepRemedy r, Map<String, String> choices) {
  StepRemedy one(StepRemedy part) =>
      !part.isSettled && choices[part.writtenName.toLowerCase()] != null
      ? part.settle(choices[part.writtenName.toLowerCase()]!)
      : part;
  if (!r.isGroup) return one(r);
  // Each keeps its own How often, and the group its own.
  return StepRemedy.group(
    [for (final p in r.parts) p.isGroup ? _settled(p, choices) : one(p)],
    r.groupTaken,
    frequency: r.frequency,
  );
}
