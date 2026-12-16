import 'package:meta/meta.dart';

import 'potency.dart';
import 'remedy_matcher.dart';
import 'text_normalize.dart';

/// A protocol the user keeps: their own record of remedies to take, in
/// order, for a condition. Aurum ships none and never suggests one; it only
/// stores what the user enters and checks it against their inventory.
///
/// Deliberately holds no person, symptoms, dates taken, doses logged or
/// results: a protocol is a reference card, not a health record.
@immutable
class Protocol {
  const Protocol({
    required this.id,
    required this.conditions,
    required this.lines,
    required this.createdAt,
    required this.updatedAt,
    this.name,
    this.source,
    this.tags = const [],
    this.notes,
  });

  final String id;

  /// What it is for, as the user words it ("Fever"). At least one; the list
  /// is grouped by these.
  final List<String> conditions;

  /// Tells protocols for one condition apart ("Banerji", "Dr. Lee").
  final String? name;

  /// Where it came from ("The Banerji Protocols, p. 60").
  final String? source;
  final List<String> tags;
  final String? notes;

  /// At least one. A single line shows no "1st line" heading.
  final List<ProtocolLine> lines;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// The condition it is listed under first.
  String get condition => conditions.isEmpty ? '' : conditions.first;

  /// Every remedy in it, in order, each once.
  List<StepRemedy> get remedies {
    final seen = <String>{};
    return [
      for (final line in lines)
        for (final step in line.steps)
          for (final remedy in step.remedies)
            if (seen.add(remedy.key)) remedy,
    ];
  }

  /// The heading of line [index]: its own label, else "1st line", "2nd
  /// line"…, or null when there is only one line and it has no label.
  String? lineHeading(int index) {
    final label = lines[index].label;
    if (label != null && label.isNotEmpty) return label;
    if (lines.length == 1) return null;
    return '${ordinal(index + 1)} line';
  }

  Protocol copyWith({
    List<String>? conditions,
    String? Function()? name,
    String? Function()? source,
    List<String>? tags,
    String? Function()? notes,
    List<ProtocolLine>? lines,
    DateTime? updatedAt,
  }) => Protocol(
    id: id,
    conditions: conditions ?? this.conditions,
    name: name == null ? this.name : name(),
    source: source == null ? this.source : source(),
    tags: tags ?? this.tags,
    notes: notes == null ? this.notes : notes(),
    lines: lines ?? this.lines,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  /// This protocol with every [from] (same remedy and potency, settled or
  /// not, as [onlyUnsettled] says) replaced by [to].
  Protocol replaceRemedy(
    StepRemedy from,
    StepRemedy to, {
    bool onlyUnsettled = false,
  }) => copyWith(
    lines: [
      for (final line in lines)
        line.copyWith(
          steps: [
            for (final step in line.steps)
              step.copyWith(
                remedies: [
                  for (final r in step.remedies)
                    r.key == from.key && (!onlyUnsettled || !r.isSettled)
                        ? to
                        : r,
                ],
              ),
          ],
        ),
    ],
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'conditions': conditions,
    'name': name,
    'source': source,
    'tags': tags,
    'notes': notes,
    'lines': [for (final line in lines) line.toJson()],
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  /// Reads a stored protocol. Lenient: a field it does not know is ignored
  /// and a missing one takes its default, so a protocol a newer version
  /// wrote still reads.
  static Protocol fromJson(Map<String, Object?> json) {
    final created = _date(json['createdAt']) ?? DateTime.utc(2026);
    final lines = [
      for (final line in _maps(json['lines'])) ProtocolLine.fromJson(line),
    ];
    return Protocol(
      id: json['id']! as String,
      conditions: _strings(json['conditions']),
      name: _text(json['name']),
      source: _text(json['source']),
      tags: _strings(json['tags']),
      notes: _text(json['notes']),
      lines: lines.isEmpty ? const [ProtocolLine(steps: [])] : lines,
      createdAt: created,
      updatedAt: _date(json['updatedAt']) ?? created,
    );
  }
}

/// One line of a protocol: the steps to try together, before moving to the
/// next line.
@immutable
class ProtocolLine {
  const ProtocolLine({required this.steps, this.label, this.note});

  /// Its own heading ("For fever"); null for "1st line", "2nd line"….
  final String? label;

  /// "Next line if no change in 2 days".
  final String? note;
  final List<ProtocolStep> steps;

  ProtocolLine copyWith({
    String? Function()? label,
    String? Function()? note,
    List<ProtocolStep>? steps,
  }) => ProtocolLine(
    label: label == null ? this.label : label(),
    note: note == null ? this.note : note(),
    steps: steps ?? this.steps,
  );

  Map<String, Object?> toJson() => {
    'label': label,
    'note': note,
    'steps': [for (final step in steps) step.toJson()],
  };

  static ProtocolLine fromJson(Map<String, Object?> json) => ProtocolLine(
    label: _text(json['label']),
    note: _text(json['note']),
    steps: [
      for (final step in _maps(json['steps'])) ProtocolStep.fromJson(step),
    ],
  );
}

/// How the remedies of one step are taken.
enum Taken { together, alternately }

/// One step: one remedy, or several taken together or alternately, with how
/// often. How often, the dose and when are the user's own words: protocols
/// word them too many ways to structure, and Aurum only shows them.
@immutable
class ProtocolStep {
  const ProtocolStep({
    required this.remedies,
    this.taken = Taken.together,
    this.frequency,
    this.dose,
    this.onlyIf,
    this.note,
  });

  final List<StepRemedy> remedies;

  /// Only matters with two remedies or more.
  final Taken taken;

  /// "Every 15 minutes, then hourly as it eases".
  final String? frequency;

  /// "2 pellets", "in water".
  final String? dose;

  /// "If restless and anxious".
  final String? onlyIf;
  final String? note;

  ProtocolStep copyWith({
    List<StepRemedy>? remedies,
    Taken? taken,
    String? Function()? frequency,
    String? Function()? dose,
    String? Function()? onlyIf,
    String? Function()? note,
  }) => ProtocolStep(
    remedies: remedies ?? this.remedies,
    taken: taken ?? this.taken,
    frequency: frequency == null ? this.frequency : frequency(),
    dose: dose == null ? this.dose : dose(),
    onlyIf: onlyIf == null ? this.onlyIf : onlyIf(),
    note: note == null ? this.note : note(),
  );

  Map<String, Object?> toJson() => {
    'remedies': [for (final remedy in remedies) remedy.toJson()],
    'taken': taken.name,
    'frequency': frequency,
    'dose': dose,
    'onlyIf': onlyIf,
    'note': note,
  };

  static ProtocolStep fromJson(Map<String, Object?> json) => ProtocolStep(
    remedies: [
      for (final remedy in _maps(json['remedies'])) StepRemedy.fromJson(remedy),
    ],
    taken: json['taken'] == Taken.alternately.name
        ? Taken.alternately
        : Taken.together,
    frequency: _text(json['frequency']),
    dose: _text(json['dose']),
    onlyIf: _text(json['onlyIf']),
    note: _text(json['note']),
  );
}

/// One remedy in a step, as written and, once settled, as the full name.
@immutable
class StepRemedy {
  const StepRemedy({required this.written, this.name, this.potency, this.note});

  /// Reads what the user typed or a sheet held ("Ars 30", "Rhus tox 30C").
  /// A clear name is filled in; one that could be several remedies, or
  /// matches none, is left unsettled ([name] null) for the user to choose.
  /// [owned] are names the user has, which count as clear.
  factory StepRemedy.read(String text, {Iterable<String> owned = const []}) {
    final written = tidy(text);
    Potency? potency;
    final nameWords = <String>[];
    for (final word in written.split(' ')) {
      if (potency == null && word.isNotEmpty) {
        final parsed =
            Potency.tryParse(word) ??
            (RegExp(r'^\d{1,6}$').hasMatch(word)
                ? Potency(PotencyScale.centesimal, int.parse(word))
                : null);
        if (parsed != null && parsed.value > 0) {
          potency = parsed;
          continue;
        }
      }
      nameWords.add(word);
    }
    final typedName = nameWords.join(' ');
    final match = typedName.isEmpty
        ? null
        : matchRemedyLine(typedName, owned: owned);
    return StepRemedy(written: written, name: match?.name, potency: potency);
  }

  /// Exactly as typed or imported, kept so an unsettled name can still be
  /// shown and settled later.
  final String written;

  /// The full remedy name ("Arsenicum album"); null until settled.
  final String? name;
  final Potency? potency;

  /// "drop dose".
  final String? note;

  bool get isSettled => name != null;

  /// What was written, without the potency: what an unsettled name shows.
  String get writtenName {
    final words = written.split(' ').where((word) {
      final parsed = Potency.tryParse(word);
      return parsed == null && !RegExp(r'^\d{1,6}$').hasMatch(word);
    });
    final joined = words.join(' ');
    return joined.isEmpty ? written : joined;
  }

  /// "Arsenicum album 30C", or what was written when unsettled.
  String get label {
    final shown = name ?? writtenName;
    return potency == null ? shown : '$shown ${potency!.label}';
  }

  /// One remedy at one potency, for counting each once.
  String get key => '${(name ?? writtenName).toLowerCase()}|${potency?.label}';

  /// The remedies an unsettled name could be, best first; empty when it
  /// matches none.
  List<String> choices({Iterable<String> owned = const []}) =>
      matchRemedyLine(writtenName, owned: owned)?.choices ?? const [];

  /// Whether the potency was written as a number alone ("200"), which is
  /// read as C. Shown so the user can change it when the protocol meant
  /// another scale.
  bool get potencyFromNumber =>
      potency != null &&
      written.split(' ').any((word) => RegExp(r'^\d{1,6}$').hasMatch(word));

  /// The same remedy at [newPotency] (none when null); what was written is
  /// kept.
  StepRemedy withPotency(Potency? newPotency) =>
      StepRemedy(written: written, name: name, potency: newPotency, note: note);

  /// Settles the name: a remedy chosen from [choices], or the name exactly
  /// as written.
  StepRemedy settle(String chosen) => StepRemedy(
    written: written,
    name: tidy(chosen),
    potency: potency,
    note: note,
  );

  Map<String, Object?> toJson() => {
    'written': written,
    'name': name,
    'potency': potency?.label,
    'note': note,
  };

  static StepRemedy fromJson(Map<String, Object?> json) {
    final name = _text(json['name']);
    final written = _text(json['written']) ?? name ?? '';
    return StepRemedy(
      written: written,
      name: name,
      potency: switch (json['potency']) {
        final String label => Potency.tryParse(label),
        _ => null,
      },
      note: _text(json['note']),
    );
  }
}

/// 1st, 2nd, 3rd, 4th… 11th, 12th, 13th, 21st.
String ordinal(int n) {
  final teen = n % 100 >= 11 && n % 100 <= 13;
  final suffix = teen
      ? 'th'
      : switch (n % 10) {
          1 => 'st',
          2 => 'nd',
          3 => 'rd',
          _ => 'th',
        };
  return '$n$suffix';
}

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
