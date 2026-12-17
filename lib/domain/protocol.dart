import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import 'potency.dart';
import 'remedy_catalog.dart';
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
    this.alsoCalled = const [],
    this.source,
    this.tags = const [],
    this.notes,
    this.multiLine = false,
    this.legacyOptions = false,
    this.favorite = false,
  });

  final String id;

  /// What it is for, as the user words it ("Fever"). At least one; the list
  /// is grouped by these.
  final List<String> conditions;

  /// Tells protocols for one condition apart ("Banerji", "Dr. Lee").
  final String? name;

  /// Other names for what it is for ("Common cold", "Coryza"), so search
  /// finds it by them too. Never headings of their own.
  final List<String> alsoCalled;

  /// Where it came from ("The Banerji Protocols, p. 60").
  final String? source;
  final List<String> tags;
  final String? notes;

  /// At least one. A single line shows no "1st line" heading.
  final List<ProtocolLine> lines;

  /// Lines tried in order (1st line, 2nd line…), as in Banerji, even
  /// while it has only one. Two lines or more are always multi-line.
  final bool multiLine;

  /// Stored by an earlier version as options to choose between ("Choose
  /// one"). Read, never written: [splitOptions] makes each option its own
  /// protocol.
  final bool legacyOptions;

  /// Whether it shows line headings and can take more lines.
  bool get isMultiLine => multiLine || lines.length > 1;

  /// Starred by the user: listed first, under Favorites.
  final bool favorite;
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
    if (!isMultiLine) return null;
    return lineName(index);
  }

  Protocol copyWith({
    List<String>? conditions,
    String? Function()? name,
    List<String>? alsoCalled,
    String? Function()? source,
    List<String>? tags,
    String? Function()? notes,
    List<ProtocolLine>? lines,
    bool? multiLine,
    bool? favorite,
    DateTime? updatedAt,
  }) => Protocol(
    id: id,
    conditions: conditions ?? this.conditions,
    name: name == null ? this.name : name(),
    alsoCalled: alsoCalled ?? this.alsoCalled,
    source: source == null ? this.source : source(),
    tags: tags ?? this.tags,
    notes: notes == null ? this.notes : notes(),
    lines: lines ?? this.lines,
    multiLine: multiLine ?? this.multiLine,
    legacyOptions: legacyOptions,
    favorite: favorite ?? this.favorite,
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
    if (alsoCalled.isNotEmpty) 'alsoCalled': alsoCalled,
    'source': source,
    'tags': tags,
    'notes': notes,
    'lines': [for (final line in lines) line.toJson()],
    if (isMultiLine) 'multiLine': true,
    if (favorite) 'favorite': true,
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
      alsoCalled: _strings(json['alsoCalled']),
      source: _text(json['source']),
      tags: _strings(json['tags']),
      notes: _text(json['notes']),
      lines: lines.isEmpty ? const [ProtocolLine(steps: [])] : lines,
      multiLine: json['multiLine'] == true,
      legacyOptions: json['chooseOne'] == true && lines.length > 1,
      favorite: json['favorite'] == true,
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

  /// Whether it holds the user's own text (imported): shown as that text,
  /// with its remedies together at the end.
  bool get isWritten => steps.any((step) => step.asWritten);

  /// Every remedy in it, in order, each once.
  List<StepRemedy> get remedies {
    final seen = <String>{};
    return [
      for (final step in steps)
        for (final remedy in step.remedies)
          if (seen.add(remedy.key)) remedy,
    ];
  }

  /// This line with [remedy] added by hand: kept apart from the written
  /// text, so finding remedies in the text again never drops it.
  ProtocolLine withRemedy(StepRemedy remedy) {
    final last = steps.isEmpty ? null : steps.last;
    final handAdded =
        last != null &&
        !last.asWritten &&
        last.note == null &&
        last.frequency == null &&
        last.dose == null &&
        last.onlyIf == null;
    return copyWith(
      steps: handAdded
          ? [
              ...steps.take(steps.length - 1),
              last.copyWith(remedies: [...last.remedies, remedy]),
            ]
          : [
              ...steps,
              ProtocolStep(remedies: [remedy]),
            ],
    );
  }

  /// This line without [remedy] (same remedy and potency): "Not a remedy".
  /// Its text is unchanged.
  ProtocolLine withoutRemedy(StepRemedy remedy) => copyWith(
    steps: [
      for (final step in steps)
        if (!(step.remedies.length == 1 &&
            step.remedies.single.key == remedy.key &&
            !step.asWritten &&
            step.note == null &&
            step.frequency == null &&
            step.dose == null &&
            step.onlyIf == null))
          step.copyWith(
            remedies: [
              for (final r in step.remedies)
                if (r.key != remedy.key) r,
            ],
          ),
    ],
  );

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

/// How the remedies of one step are taken: both ([together], shown "and"),
/// combined in one dose ([mixed]), one then the other ([alternately]), or
/// any one of them will do ([either], shown "or": "Apis 6 or Urtica 30").
/// [unstated] when a source lists several without saying ("Bry 30, Rhus
/// tox 30"): Aurum does not guess. An older version reads [mixed] and
/// [either] as [together].
enum Taken { together, mixed, alternately, either, unstated }

/// What shows between two remedies of a step: "and", "mixed",
/// "alternate", or a dot when the source did not say.
String takenJoin(Taken taken) => switch (taken) {
  Taken.together => 'and',
  Taken.mixed => 'mixed',
  Taken.alternately => '⇄ alternate',
  Taken.either => 'or',
  Taken.unstated => '·',
};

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
    this.after,
    this.note,
    this.asWritten = false,
  });

  /// A step of the user's own text, exactly as written (imported), kept in
  /// [note], with the remedies found in it. Shown as text, never split into
  /// fields. An older version reads it as a step with a note, so nothing
  /// is lost either way.
  const ProtocolStep.written(String text, {this.remedies = const []})
    : note = text,
      asWritten = true,
      taken = Taken.together,
      frequency = null,
      dose = null,
      onlyIf = null,
      after = null;

  final List<StepRemedy> remedies;

  /// Whether [note] is the user's text as written: see [ProtocolStep.written].
  final bool asWritten;

  /// The text as written, for a written step.
  String? get text => asWritten ? note : null;

  /// Only matters with two remedies or more.
  final Taken taken;

  /// "Every 15 minutes, then hourly as it eases".
  final String? frequency;

  /// "2 pellets", "in water".
  final String? dose;

  /// "If restless and anxious".
  final String? onlyIf;

  /// When a later step starts: "After 6–8 weeks", "Once it eases". Only for
  /// a step after the first that is not an If. An older version drops it on
  /// saving; the step itself stays.
  final String? after;
  final String? note;

  /// [frequency] for [remedy]: its own, else the step's.
  String? frequencyOf(StepRemedy remedy) => remedy.frequency ?? frequency;

  /// Whether any remedy has a How often of its own.
  bool get hasOwnFrequencies => remedies.any((r) => r.frequency != null);

  ProtocolStep copyWith({
    List<StepRemedy>? remedies,
    Taken? taken,
    String? Function()? frequency,
    String? Function()? dose,
    String? Function()? onlyIf,
    String? Function()? after,
    String? Function()? note,
  }) => ProtocolStep(
    remedies: remedies ?? this.remedies,
    taken: taken ?? this.taken,
    frequency: frequency == null ? this.frequency : frequency(),
    dose: dose == null ? this.dose : dose(),
    onlyIf: onlyIf == null ? this.onlyIf : onlyIf(),
    after: after == null ? this.after : after(),
    note: note == null ? this.note : note(),
    asWritten: asWritten,
  );

  Map<String, Object?> toJson() => {
    'remedies': [for (final remedy in remedies) remedy.toJson()],
    'taken': taken.name,
    'frequency': frequency,
    'dose': dose,
    'onlyIf': onlyIf,
    if (after != null) 'after': after,
    'note': note,
    if (asWritten) 'asWritten': true,
  };

  static ProtocolStep fromJson(Map<String, Object?> json) => ProtocolStep(
    remedies: [
      for (final remedy in _maps(json['remedies'])) StepRemedy.fromJson(remedy),
    ],
    taken: switch (json['taken']) {
      'alternately' => Taken.alternately,
      'mixed' => Taken.mixed,
      'either' => Taken.either,
      'unstated' => Taken.unstated,
      _ => Taken.together,
    },
    frequency: _text(json['frequency']),
    dose: _text(json['dose']),
    onlyIf: _text(json['onlyIf']),
    after: _text(json['after']),
    note: _text(json['note']),
    asWritten: json['asWritten'] == true && _text(json['note']) != null,
  );
}

/// One remedy in a step, as written and, once settled, as the full name.
///
/// Reading never guesses: a name or potency Aurum is not sure of is left
/// for the user to confirm, and what was written is always kept.
@immutable
class StepRemedy {
  const StepRemedy({
    required this.written,
    this.name,
    this.potency,
    this.potencyToConfirm = false,
    this.eitherPotency = false,
    this.note,
    this.frequency,
  });

  /// Reads what the user typed or a sheet held ("Ars 30", "Rhus tox 30C").
  ///
  /// The name is filled in only when what was written is the remedy's name,
  /// the start of its words ("Rhus tox", "bry"), a standard abbreviation or
  /// another name it is sold under. A name that could be several remedies,
  /// a spelling Aurum would have to correct ("Brionia"), or extra words
  /// leave it unsettled ([name] null) with the likely remedies offered.
  ///
  /// One potency is read, a number alone as C ("200" is 200C, marked by
  /// [potencyFromNumber]). Potencies joined by "or" or a slash ("30C or
  /// 200C", "30/200") are the protocol saying either will do:
  /// [eitherPotency], nothing to ask. Any others ("30C, 200C") are not
  /// chosen between: [potencyToConfirm] asks the user. [owned] are names
  /// the user has, which count as clear.
  factory StepRemedy.read(
    String text, {
    Iterable<String> owned = const [],
    PotencyScale? numbersAs = PotencyScale.centesimal,
  }) {
    final written = tidy(text);
    // Exactly the name of something the user owns ("Vitamin D3", a
    // combination's brand): that, whole, with no potency read out of it.
    final lower = written.toLowerCase();
    final ownedName = owned.firstWhereOrNull((n) => n.toLowerCase() == lower);
    if (ownedName != null) return StepRemedy(written: written, name: ownedName);
    final potencies = potenciesIn(
      written,
      numbersAs: numbersAs ?? PotencyScale.centesimal,
    );
    // A number alone ("200") is not read as any scale when asked not to,
    // nor ever when it is 3, 6 or 12: those are as often X as C.
    final numbers = written.split(RegExp(r'[\s,;/]+')).where(_isNumber);
    final askScale =
        potencies.length == 1 &&
        numbers.isNotEmpty &&
        (numbersAs == null || numbers.any(_eitherScale.contains));
    final typedName = _nameIn(written);
    String? name;
    if (typedName.isNotEmpty) {
      final match = matchRemedyLine(typedName, owned: owned);
      final found = match?.name;
      if (found != null && _sureOf(typedName, found, owned)) name = found;
    }
    final either =
        potencies.length > 1 &&
        !(numbersAs == null &&
            written.split(RegExp(r'[\s,;/]+')).any(_isNumber)) &&
        _onlyOrBetween(written);
    return StepRemedy(
      written: written,
      name: name,
      potency: potencies.length == 1 && !askScale ? potencies.single : null,
      potencyToConfirm: (potencies.length > 1 && !either) || askScale,
      eitherPotency: either,
    );
  }

  /// Exactly as typed or imported, kept so an unsettled name or potency can
  /// still be shown and settled later.
  final String written;

  /// The full remedy name ("Arsenicum album"); null until settled.
  final String? name;

  /// Null when the protocol gives none (any potency will do), or while
  /// [potencyToConfirm].
  final Potency? potency;

  /// More than one potency was written ("30C, 200C"): the user chooses.
  final bool potencyToConfirm;

  /// Potencies written as alternatives ("30C or 200C"): any of
  /// [potencyChoices] will do, and having one counts as on hand.
  final bool eitherPotency;

  /// "drop dose".
  final String? note;

  /// Its own How often, when it differs from the rest of its step ("e3D"
  /// beside "2D"); null takes the step's. An older version drops it on
  /// saving.
  final String? frequency;

  /// The same remedy with its own How often, or the step's when null.
  StepRemedy withFrequency(String? value) => StepRemedy(
    written: written,
    name: name,
    potency: potency,
    potencyToConfirm: potencyToConfirm,
    eitherPotency: eitherPotency,
    note: note,
    frequency: value,
  );

  /// Its name is known.
  bool get isSettled => name != null;

  /// Something about it is waiting for the user: which remedy, or which
  /// potency.
  bool get needsConfirming => name == null || potencyToConfirm;

  /// What was written, without the potencies: what an unsettled name shows.
  String get writtenName {
    final shown = _nameIn(written);
    return shown.isEmpty ? written : shown;
  }

  /// The potencies written, in order: the choices when [potencyToConfirm]
  /// or [eitherPotency].
  List<Potency> get potencyChoices {
    final written = potenciesIn(this.written);
    // A number alone left to confirm: C or X.
    if (written.length == 1 &&
        this.written.split(RegExp(r'[\s,;/]+')).any(_isNumber)) {
      final n = written.single.value;
      return [
        Potency(PotencyScale.centesimal, n),
        Potency(PotencyScale.decimal, n),
      ];
    }
    return written;
  }

  /// "Arsenicum album 30C"; "Arnica montana 30C / 200C" while the potency is
  /// to confirm; what was written while the name is unsettled.
  String get label {
    final shown = name ?? writtenName;
    if (potencyToConfirm) {
      return '$shown ${potencyChoices.map((p) => p.label).join(' / ')}';
    }
    return potencyText == null ? shown : '$shown $potencyText';
  }

  /// "30C", "30C or 200C"; null when none is given.
  String? get potencyText => eitherPotency
      ? potencyChoices.map((p) => p.label).join(' or ')
      : potency?.label;

  /// One remedy at one potency, for counting each once.
  String get key => potencyToConfirm
      ? '${(name ?? writtenName).toLowerCase()}|?${written.toLowerCase()}'
      : '${(name ?? writtenName).toLowerCase()}|$potencyText';

  /// Whether a potency was written as a number alone ("200"), read as C or
  /// left to confirm.
  bool get writtenWithNumberAlone =>
      written.split(RegExp(r'[\s,;/]+')).any(_isNumber) &&
      (potency != null || potencyToConfirm || eitherPotency);

  /// Whether the potency was written as a number alone ("200"), which is
  /// read as C. Shown so the user can change it when the protocol meant
  /// another scale.
  bool get potencyFromNumber =>
      potency != null && written.split(RegExp(r'[\s,;/]+')).any(_isNumber);

  /// The remedies an unsettled name could be, best first; empty when it
  /// matches none. A spelling Aurum would correct offers that one remedy.
  List<String> choices({Iterable<String> owned = const []}) {
    final match = matchRemedyLine(writtenName, owned: owned);
    if (match == null) return const [];
    final found = match.name;
    return found != null ? [found] : match.choices;
  }

  /// The same remedy at [newPotency] (none when null), confirmed; what was
  /// written is kept.
  StepRemedy withPotency(Potency? newPotency) => StepRemedy(
    written: written,
    name: name,
    potency: newPotency,
    note: note,
    frequency: frequency,
  );

  /// Settles the name: a remedy chosen from [choices], or the name exactly
  /// as written.
  StepRemedy settle(String chosen) => StepRemedy(
    written: written,
    name: tidy(chosen),
    potency: potency,
    potencyToConfirm: potencyToConfirm,
    eitherPotency: eitherPotency,
    note: note,
    frequency: frequency,
  );

  Map<String, Object?> toJson() => {
    'written': written,
    'name': name,
    'potency': potency?.label,
    if (potencyToConfirm) 'potencyToConfirm': true,
    if (eitherPotency) 'eitherPotency': true,
    'note': note,
    if (frequency != null) 'frequency': frequency,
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
      potencyToConfirm: json['potencyToConfirm'] == true,
      eitherPotency: json['eitherPotency'] == true,
      note: _text(json['note']),
      frequency: _text(json['frequency']),
    );
  }
}

bool _isNumber(String word) => RegExp(r'^\d{1,6}$').hasMatch(word);

/// Potencies written as a number alone that are as often X as C: always
/// asked, never read as C.
const _eitherScale = {'3', '6', '12'};

/// Whether every gap between the potencies written is "or" or a slash:
/// "30C or 200C", "30/200"; not "6C, 30C or 200C" (a list).
bool _onlyOrBetween(String written) {
  final tokens = [
    for (final m in RegExp(r'[^\s,;/]+|[,;/]').allMatches(written)) m.group(0)!,
  ];
  bool isPotency(String t) => Potency.tryParse(t) != null || _isNumber(t);
  final first = tokens.indexWhere(isPotency);
  final last = tokens.lastIndexWhere(isPotency);
  if (first < 0 || first == last) return false;
  for (final t in tokens.sublist(first + 1, last)) {
    if (!isPotency(t) && t.toLowerCase() != 'or' && t != '/') return false;
  }
  return true;
}

/// Words that join potencies ("30C or 200C") rather than name anything.
const _joining = {'or', 'and', '&', '-', 'to', '/'};

/// Every potency written in [text], in order, each once: "30C", "200"
/// (read as C), "30/200", "6C, 30C".
List<Potency> potenciesIn(
  String text, {
  PotencyScale numbersAs = PotencyScale.centesimal,
}) {
  final found = <Potency>[];
  for (final word in text.split(RegExp(r'\s+'))) {
    for (final part in word.split(RegExp('[,;/]'))) {
      final potency =
          Potency.tryParse(part) ??
          (_isNumber(part) && int.parse(part) > 0
              ? Potency(numbersAs, int.parse(part))
              : null);
      if (potency != null && !found.contains(potency)) found.add(potency);
    }
  }
  return found;
}

/// [text] without its potencies and the words joining them.
String _nameIn(String text) => [
  for (final word in text.split(RegExp(r'\s+')))
    if (word.isNotEmpty &&
        !_joining.contains(word.toLowerCase()) &&
        !word
            .split(RegExp('[,;/]'))
            .where((part) => part.isNotEmpty)
            .every((part) => Potency.tryParse(part) != null || _isNumber(part)))
      word,
].join(' ');

/// Whether [typed] plainly names [name]: the name itself, one the user has,
/// the start of its words in order, a standard abbreviation, or another
/// name it is sold under. Not a corrected spelling, and no extra words.
bool _sureOf(String typed, String name, Iterable<String> owned) {
  final key = compactKey(typed);
  if (key == compactKey(name)) return true;
  if (owned.any((o) => compactKey(o) == key && o == name)) return true;
  if (remedyAbbreviations[key] == name || remedyOtherNames[key] == name) {
    return true;
  }
  final typedWords = wordsOf(typed);
  final nameWords = wordsOf(name);
  if (typedWords.isEmpty || typedWords.length > nameWords.length) return false;
  for (var i = 0; i < typedWords.length; i++) {
    if (!nameWords[i].startsWith(typedWords[i])) return false;
  }
  return true;
}

/// "2nd line".
String lineName(int index) => '${ordinal(index + 1)} line';

/// [protocol] as it is kept now: one stored as options to choose between
/// (an earlier version's Choose one) becomes one protocol per option, for
/// the same condition, each with the options' shared details. The first
/// keeps the id; [newId] names the rest. Any other comes back as it is.
List<Protocol> splitOptions(Protocol protocol, String Function() newId) =>
    protocol.legacyOptions ? splitLines(protocol, newId) : [protocol];

/// Each line of [protocol] as a protocol of its own, for the same
/// condition: for lines written as options ("Option 1:"), not tried in
/// order. The first keeps the id.
List<Protocol> splitLines(Protocol protocol, String Function() newId) {
  if (protocol.lines.length < 2) return [protocol];
  return [
    for (final (i, line) in protocol.lines.indexed)
      Protocol(
        id: i == 0 ? protocol.id : newId(),
        conditions: protocol.conditions,
        // A named option ("Acute") keeps its name.
        name: line.label ?? protocol.name,
        alsoCalled: protocol.alsoCalled,
        source: protocol.source,
        tags: protocol.tags,
        notes: [?protocol.notes, ?line.note].join('\n\n').nullIfEmpty,
        lines: [ProtocolLine(steps: line.steps)],
        favorite: protocol.favorite,
        createdAt: protocol.createdAt,
        updatedAt: protocol.updatedAt,
      ),
  ];
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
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
