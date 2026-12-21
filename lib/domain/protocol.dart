import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import 'combination_directory.dart';
import 'potency.dart';
import 'product.dart' show productForms;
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
    this.source,
    this.alsoCalled = const [],
    this.reference,
    this.tags = const [],
    this.notes,
    this.multiLine = false,
    this.favorite = false,
  });

  final String id;

  /// What it is for, as the user words it ("Fever"). At least one; the list
  /// is grouped by these.
  final List<String> conditions;

  /// Who or what it came from: an author, a book, a course ("Banerji",
  /// "Dr. Lee"). Tells protocols for one condition apart.
  final String? source;

  /// Other names for what it is for ("Common cold", "Coryza"), so search
  /// finds it by them too. Never headings of their own.
  final List<String> alsoCalled;

  /// Exactly where in [source]: a page, a lesson, a web address ("p. 60").
  final String? reference;
  final List<String> tags;
  final String? notes;

  /// At least one. A single line shows no "1st line" heading.
  final List<ProtocolLine> lines;

  /// Lines tried in order (1st line, 2nd line…), as in Banerji, even
  /// while it has only one. Two lines or more are always multi-line.
  final bool multiLine;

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
          for (final remedy in step.allRemedies)
            if (seen.add(remedy.key)) remedy,
    ];
  }

  /// The heading of line [index]: "1st line", "2nd line"…, or null for a
  /// single-line protocol.
  String? lineHeading(int index) => isMultiLine ? lineName(index) : null;

  Protocol copyWith({
    List<String>? conditions,
    String? Function()? source,
    List<String>? alsoCalled,
    String? Function()? reference,
    List<String>? tags,
    String? Function()? notes,
    List<ProtocolLine>? lines,
    bool? multiLine,
    bool? favorite,
    DateTime? updatedAt,
  }) => Protocol(
    id: id,
    conditions: conditions ?? this.conditions,
    source: source == null ? this.source : source(),
    alsoCalled: alsoCalled ?? this.alsoCalled,
    reference: reference == null ? this.reference : reference(),
    tags: tags ?? this.tags,
    notes: notes == null ? this.notes : notes(),
    lines: lines ?? this.lines,
    multiLine: multiLine ?? this.multiLine,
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
                    r.replacing(from, to, onlyUnsettled: onlyUnsettled),
                ],
              ),
          ],
        ),
    ],
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'conditions': conditions,
    'source': source,
    if (alsoCalled.isNotEmpty) 'alsoCalled': alsoCalled,
    if (reference != null) 'reference': reference,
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
      source: _text(json['source']),
      alsoCalled: _strings(json['alsoCalled']),
      reference: _text(json['reference']),
      tags: _strings(json['tags']),
      notes: _text(json['notes']),
      lines: lines.isEmpty ? const [ProtocolLine(steps: [])] : lines,
      multiLine: json['multiLine'] == true,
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
  const ProtocolLine({required this.steps, this.note});

  /// "Next line if no change in 2 days".
  final String? note;
  final List<ProtocolStep> steps;

  /// Every remedy in it, mixes taken apart, in order, each once.
  List<StepRemedy> get remedies {
    final seen = <String>{};
    return [
      for (final step in steps)
        for (final remedy in step.allRemedies)
          if (seen.add(remedy.key)) remedy,
    ];
  }

  ProtocolLine copyWith({
    String? Function()? note,
    List<ProtocolStep>? steps,
  }) => ProtocolLine(
    note: note == null ? this.note : note(),
    steps: steps ?? this.steps,
  );

  Map<String, Object?> toJson() => {
    'note': note,
    'steps': [for (final step in steps) step.toJson()],
  };

  static ProtocolLine fromJson(Map<String, Object?> json) => ProtocolLine(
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

/// What shows between the remedies of a group in its label: "+", "and",
/// "or", "⇄".
String groupJoin(Taken taken) => switch (taken) {
  Taken.mixed => ' + ',
  Taken.together => ' and ',
  Taken.either => ' or ',
  Taken.alternately => ' ⇄ ',
  Taken.unstated => ' · ',
};

/// The word for how remedies are taken, as the joins between them show it:
/// "and", "mixed", "alternate", "or".
String takenWord(Taken taken) => switch (taken) {
  Taken.together || Taken.unstated => 'and',
  Taken.mixed => 'mixed',
  Taken.alternately => 'alternate',
  Taken.either => 'or',
};

/// What shows between two remedies of a step: "and", "mixed",
/// "alternate", or a dot when the source did not say.
String takenJoin(Taken taken) => switch (taken) {
  Taken.together => 'and',
  Taken.mixed => 'mixed',
  Taken.alternately => '⇄ alternate',
  Taken.either => 'or',
  Taken.unstated => '·',
};

/// One step: one remedy, or several taken together, mixed, alternately or
/// any one of them, with how often. How often and when are the user's own
/// words: protocols word them too many ways to structure, and Aurum only
/// shows them.
@immutable
class ProtocolStep {
  const ProtocolStep({
    required this.remedies,
    this.taken = Taken.together,
    this.frequency,
    this.onlyIf,
    this.after,
  });

  /// Each a remedy, or a group of remedies ([StepRemedy.grouped]).
  final List<StepRemedy> remedies;

  /// Only matters with two remedies or more.
  final Taken taken;

  /// "Every 15 minutes, then hourly as it eases".
  final String? frequency;

  /// "If restless and anxious".
  final String? onlyIf;

  /// When a later step starts: "After 6–8 weeks", "Once it eases". Only for
  /// a step after the first that is not an If.
  final String? after;

  /// Every remedy, a group's (and a mix's in it) taken apart, in order.
  List<StepRemedy> get allRemedies => [for (final r in remedies) ...r.leaves];

  /// [frequency] for [remedy]: its own, else the step's.
  String? frequencyOf(StepRemedy remedy) => remedy.frequency ?? frequency;

  /// How often for [part] of the group [group]: its own, else the
  /// group's, else the step's.
  String? frequencyOfPart(StepRemedy group, StepRemedy part) =>
      part.frequency ?? group.frequency ?? frequency;

  /// Whether any remedy, or a remedy of a group, has a How often of its own.
  bool get hasOwnFrequencies => remedies.any((r) => r.hasOwnFrequency);

  /// The step as it is kept: a group alone is its remedies, taken as the
  /// group was; a group taken mixed, together or either, as its step is,
  /// joins the others (A and (B and C) is A and B and C). Groups taken
  /// alternately inside a step taken alternately are never made: they mean
  /// something else, and the editor and the text format refuse them.
  ProtocolStep get tidied {
    if (remedies.length == 1 && remedies.single.isGroup) {
      final group = remedies.single;
      return copyWith(remedies: group.ungroup(), taken: group.groupTaken);
    }
    bool joins(StepRemedy r) =>
        r.isGroup && r.groupTaken == taken && taken != Taken.alternately;
    if (remedies.any(joins)) {
      return copyWith(
        remedies: [
          for (final r in remedies)
            if (joins(r)) ...r.ungroup() else r,
        ],
      );
    }
    return this;
  }

  /// The ways the step itself can be taken: never as one of its groups is
  /// (alternately inside alternately is refused; the others would merge).
  Set<Taken> get takenChoices =>
      {Taken.together, Taken.alternately, Taken.mixed, Taken.either}.difference(
        {
          for (final r in remedies)
            if (r.isGroup) r.groupTaken,
        },
      );

  ProtocolStep copyWith({
    List<StepRemedy>? remedies,
    Taken? taken,
    String? Function()? frequency,
    String? Function()? onlyIf,
    String? Function()? after,
  }) => ProtocolStep(
    remedies: remedies ?? this.remedies,
    taken: taken ?? this.taken,
    frequency: frequency == null ? this.frequency : frequency(),
    onlyIf: onlyIf == null ? this.onlyIf : onlyIf(),
    after: after == null ? this.after : after(),
  );

  Map<String, Object?> toJson() => {
    'remedies': [for (final remedy in remedies) remedy.toJson()],
    'taken': taken.name,
    'frequency': frequency,
    'onlyIf': onlyIf,
    if (after != null) 'after': after,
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
    onlyIf: _text(json['onlyIf']),
    after: _text(json['after']),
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
    this.frequency,
    this.grouped = const [],
    this.groupTaken = Taken.mixed,
    this.firstFrequency,
    this.firstGrouped = const [],
    this.form,
    this.dose,
  });

  /// [parts] as one group taken as [taken], each keeping its own How often
  /// where a group taken so allows it ([timesEach]); else [frequency], the
  /// group's. Never both: once one has its own, the others take
  /// [frequency] as theirs.
  ///
  /// A part may be a mix ([isMix]) when the group is not one itself: in
  /// "Crataegus θ ⇄ (Hamamelis 200C + Arnica 3C)", the mix is one side of
  /// the alternation, taken as one dose. Any other group among [parts] is
  /// taken apart into it: a mix in a mix is one mix, and nothing goes
  /// deeper.
  factory StepRemedy.group(
    List<StepRemedy> parts,
    Taken taken, {
    String? frequency,
  }) {
    final each = _timesEach(taken);
    bool keeps(StepRemedy p) => p.isMix && taken != Taken.mixed;
    final flat = [
      for (final p in parts)
        if (p.isGroup && !keeps(p)) ...p.leaves else p,
    ];
    final own = each && flat.any((p) => p.frequency != null);
    final list = [
      for (final p in flat)
        p
            ._copy(
              grouped: keeps(p)
                  ? [for (final m in p.grouped) m.withFrequency(null)]
                  : const [],
              groupTaken: keeps(p) ? Taken.mixed : null,
              firstFrequency: () => null,
              firstGrouped: const [],
            )
            .withFrequency(
              !each
                  ? null
                  : own
                  ? p.frequency ?? frequency
                  : null,
            ),
    ];
    final first = list.first;
    return first._copy(
      frequency: () => own ? null : frequency,
      firstFrequency: () => first.frequency,
      firstGrouped: first.isGroup ? first.grouped : const [],
      grouped: list.skip(1).toList(),
      groupTaken: taken,
    );
  }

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
    // A combination Aurum knows, by its name ("ColdCalm", "Boiron
    // ColdCalm"): that product, whole. Before potencies, as some names
    // hold a number ("Cold 'n Cough 4 Kids").
    if (knownCombinationWritten(written) case final known?) {
      return StepRemedy(written: written, name: known.name);
    }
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

  /// Whether it names a combination product Aurum knows ("ColdCalm"),
  /// rather than a remedy: it has no potency of its own, and any of the
  /// user's products of that name counts. Worked out from the name, never
  /// stored.
  bool get isCombination =>
      !isGroup &&
      potency == null &&
      !potencyToConfirm &&
      !eitherPotency &&
      name != null &&
      knownCombinationFormulas(name!).isNotEmpty;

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

  /// The form the protocol says to take it in ("Liquid"), one of
  /// [productForms]; null when it says none. Shown with the remedy, and
  /// never part of whether it is on hand.
  final String? form;

  /// How much to take each time, in the protocol's words ("two drops",
  /// "five tablets"); null when it does not say. Not part of [key]: it
  /// never changes what is on hand.
  final String? dose;

  /// Its own How often, when it differs from the rest of its step ("e3D"
  /// beside "2D"); null takes the step's. For a group, the whole group's.
  final String? frequency;

  /// In a group, its first remedy's own How often (see [parts]); the
  /// others keep theirs in [grouped].
  final String? firstFrequency;

  /// In a group, the remedies mixed with its first remedy, when its first
  /// part is a mix (see [parts]); the others keep theirs in [grouped].
  final List<StepRemedy> firstGrouped;

  /// The remedies grouped with this one, taken as [groupTaken]: in
  /// "Thuja # (Cantharis 200C + Arsenicum album 200C)", Cantharis with
  /// Arsenicum, mixed. One may be a mix of its own when this group is not
  /// a mix ([StepRemedy.group]); nothing goes deeper. In a group taken
  /// together or either, each may have its own How often ([timesEach]).
  final List<StepRemedy> grouped;

  /// How the remedies of a group are taken: mixed, together (And), either
  /// (Or) or alternately. Never the same as its step's, which would make it
  /// no group at all.
  final Taken groupTaken;

  /// Whether it is a group of remedies.
  bool get isGroup => grouped.isNotEmpty;

  /// Whether it is a group mixed together, taken as one dose.
  bool get isMix => isGroup && groupTaken == Taken.mixed;

  /// Every remedy in it, each on its own: itself, or its group's, a mix
  /// among them taken apart too.
  List<StepRemedy> get leaves =>
      isGroup ? [for (final p in parts) ...p.leaves] : [this];

  /// Whether each remedy of this group can have its own How often: taken
  /// together or either. Mixed is one dose; remedies that alternate take
  /// turns, on one How often.
  bool get timesEach => isGroup && _timesEach(groupTaken);

  static bool _timesEach(Taken taken) =>
      taken == Taken.together ||
      taken == Taken.unstated ||
      taken == Taken.either;

  /// Whether remedies of this group have How often of their own.
  bool get partsTimed => isGroup && parts.any((p) => p.frequency != null);

  /// Whether it, or a remedy of its group, has a How often of its own.
  bool get hasOwnFrequency => frequency != null || partsTimed;

  /// Its own How often, or each of its group's, in order and once each.
  List<String> get ownFrequencies => {
    ?frequency,
    if (isGroup)
      for (final p in parts) ?p.frequency,
  }.toList();

  /// The same with no How often of its own, nor any in its group.
  StepRemedy withoutFrequencies() => isGroup
      ? StepRemedy.group([
          for (final p in parts) p.withFrequency(null),
        ], groupTaken)
      : withFrequency(null);

  /// The same, with [value] as How often wherever it has none: its own, or,
  /// once its group's remedies have their own, theirs.
  StepRemedy withFrequencyWhereNone(String? value) {
    if (value == null || frequency != null) return this;
    if (!partsTimed) return withFrequency(value);
    return StepRemedy.group([
      for (final p in parts) p.withFrequency(p.frequency ?? value),
    ], groupTaken);
  }

  /// The remedies it is: itself, or each one of its group, with its own How
  /// often. In a group, one may be a mix ([isMix]).
  List<StepRemedy> get parts => isGroup
      ? [
          _copy(
            grouped: firstGrouped,
            groupTaken: Taken.mixed,
            frequency: () => firstFrequency,
            firstFrequency: () => null,
            firstGrouped: const [],
          ),
          ...grouped,
        ]
      : [this];

  StepRemedy _copy({
    String? name,
    Potency? Function()? potency,
    bool? potencyToConfirm,
    bool? eitherPotency,
    String? Function()? frequency,
    List<StepRemedy>? grouped,
    Taken? groupTaken,
    String? Function()? firstFrequency,
    List<StepRemedy>? firstGrouped,
    String? Function()? form,
    String? Function()? dose,
  }) => StepRemedy(
    written: written,
    form: form == null ? this.form : form(),
    dose: dose == null ? this.dose : dose(),
    name: name ?? this.name,
    potency: potency == null ? this.potency : potency(),
    potencyToConfirm: potencyToConfirm ?? this.potencyToConfirm,
    eitherPotency: eitherPotency ?? this.eitherPotency,
    frequency: frequency == null ? this.frequency : frequency(),
    grouped: grouped ?? this.grouped,
    groupTaken: groupTaken ?? this.groupTaken,
    firstFrequency: firstFrequency == null
        ? this.firstFrequency
        : firstFrequency(),
    firstGrouped: firstGrouped ?? this.firstGrouped,
  );

  /// The same remedy with its own How often, or the step's when null.
  StepRemedy withFrequency(String? value) => _copy(frequency: () => value);

  /// This remedy grouped with [others], taken as [taken]; each keeps no How
  /// often or group of its own.
  StepRemedy groupWith(List<StepRemedy> others, [Taken? taken]) => _copy(
    groupTaken: taken,
    grouped: [
      ...grouped,
      for (final o in others)
        for (final part in o.parts) part.withFrequency(null),
    ],
  );

  /// This group with its remedy [p] (as [parts] counts) replaced by [to],
  /// which keeps its own How often where the group allows ([timesEach]).
  StepRemedy withPart(int p, StepRemedy to) => _regroup([...parts]..[p] = to);

  /// This group without its remedy [p]. One remedy left is no group: it is
  /// that remedy, with its own How often or else the group's.
  StepRemedy withoutPart(int p) => _regroup([...parts]..removeAt(p));

  StepRemedy _regroup(List<StepRemedy> list) => list.length == 1
      ? list.single.withFrequency(list.single.frequency ?? frequency)
      : StepRemedy.group(list, groupTaken, frequency: frequency);

  /// The remedies of this group, apart again: each with its own How often,
  /// or else the group's.
  List<StepRemedy> ungroup() => [
    for (final p in parts) p.withFrequency(p.frequency ?? frequency),
  ];

  /// This with [from] (same remedy and potency, settled or not, as
  /// [onlyUnsettled] says) replaced by [to], inside a mix too.
  StepRemedy replacing(
    StepRemedy from,
    StepRemedy to, {
    bool onlyUnsettled = false,
  }) {
    bool hit(StepRemedy r) =>
        r.key == from.key && (!onlyUnsettled || !r.isSettled);
    if (!isGroup) {
      return hit(this) ? to._copy(frequency: () => frequency) : this;
    }
    return StepRemedy.group(
      [
        for (final r in parts)
          hit(r)
              ? to.withFrequency(r.frequency)
              : r.isGroup
              ? r.replacing(from, to, onlyUnsettled: onlyUnsettled)
              : r,
      ],
      groupTaken,
      frequency: frequency,
    );
  }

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
  /// to confirm; what was written while the name is unsettled. A group:
  /// "Cantharis 200C + Arsenicum album 200C", "… and …", "… or …",
  /// "… ⇄ …"; a mix inside one in brackets: "Crataegus θ ⇄ (Hamamelis
  /// 200C + Arnica 3C)".
  String get label {
    if (isGroup) {
      return parts
          .map((p) => p.isGroup ? '(${p.label})' : p.label)
          .join(groupJoin(groupTaken));
    }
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

  /// One remedy at one potency, for counting each once; a group, its parts
  /// and how they are taken.
  String get key => isGroup
      ? parts
            .map((p) => p.isGroup ? '(${p.key})' : p.key)
            .join(groupJoin(groupTaken))
      : potencyToConfirm
      ? '${(name ?? writtenName).toLowerCase()}|?${written.toLowerCase()}'
      // The form is no part of it: the same remedy and potency is one
      // remedy, to have on hand or settle a name for, whatever its form.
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
  StepRemedy withPotency(Potency? newPotency) => _copy(
    potency: () => newPotency,
    potencyToConfirm: false,
    eitherPotency: false,
  );

  /// The potencies that would do: each of "30C or 200C", otherwise its
  /// own (none when it has none).
  List<Potency?> get potenciesThatDo =>
      eitherPotency ? potencyChoices : [potency];

  /// The same remedy at its potency or [another]: either will do ("30C or
  /// 200C"), as the text format writes it. Written anew, as potencies
  /// joined by "or" are read from what is written.
  StepRemedy orPotency(Potency another) {
    final choices = [if (eitherPotency) ...potencyChoices else ?potency];
    if (choices.contains(another)) return this;
    if (choices.isEmpty) return withPotency(another);
    final shown = name ?? writtenName;
    return StepRemedy(
      written:
          '$shown ${[...choices, another].map((p) => p.label).join(' or ')}',
      name: name,
      eitherPotency: true,
      frequency: frequency,
      form: form,
      dose: dose,
    );
  }

  /// The same remedy to be taken in [value] (any form when null).
  StepRemedy withForm(String? value) => _copy(form: () => value);

  /// The same remedy with how much to take ("two drops"), or none said.
  StepRemedy withDose(String? value) => _copy(
    dose: () => value == null || value.trim().isEmpty ? null : value.trim(),
  );

  /// "Arnica montana 200C, liquid", as the text format writes it.
  String get labelWithForm =>
      form == null ? label : '$label, ${form!.toLowerCase()}';

  /// Settles the name: a remedy chosen from [choices], or the name exactly
  /// as written.
  StepRemedy settle(String chosen) => _copy(name: tidy(chosen));

  Map<String, Object?> toJson() => {
    'written': written,
    'name': name,
    'potency': potency?.label,
    if (potencyToConfirm) 'potencyToConfirm': true,
    if (eitherPotency) 'eitherPotency': true,
    if (frequency != null) 'frequency': frequency,
    if (firstFrequency != null) 'firstFrequency': firstFrequency,
    if (form != null) 'form': form,
    if (dose != null) 'dose': dose,
    if (isGroup) 'group': [for (final r in grouped) r.toJson()],
    if (isGroup) 'groupTaken': groupTaken.name,
    if (firstGrouped.isNotEmpty)
      'firstGroup': [for (final r in firstGrouped) r.toJson()],
  };

  static StepRemedy fromJson(Map<String, Object?> json) {
    final name = _text(json['name']);
    final written = _text(json['written']) ?? name ?? '';
    // A mix may be one of a group's remedies; any other group inside is
    // taken apart, every remedy kept. Nothing goes deeper.
    final grouped = [
      for (final r in _maps(json['group']))
        if (StepRemedy.fromJson(r) case final part when part.isMix)
          part
        else
          ...StepRemedy.fromJson(r).leaves,
    ];
    final firstGrouped = [
      for (final r in _maps(json['firstGroup']))
        StepRemedy.fromJson(r).parts.first,
    ];
    final remedy = StepRemedy(
      written: written,
      name: name,
      potency: switch (json['potency']) {
        final String label => Potency.tryParse(label),
        _ => null,
      },
      potencyToConfirm: json['potencyToConfirm'] == true,
      eitherPotency: json['eitherPotency'] == true,
      frequency: _text(json['frequency']),
      firstFrequency: _text(json['firstFrequency']),
      form: _text(json['form']),
      dose: _text(json['dose']),
      grouped: grouped,
      firstGrouped: grouped.isEmpty ? const [] : firstGrouped,
      groupTaken: switch (Taken.values.asNameMap()[json['groupTaken']]) {
        null || Taken.unstated => Taken.mixed,
        final taken => taken,
      },
    );
    // A group's How often kept by its rules: its own or each remedy's,
    // never both, and none of their own in a mix or an alternation.
    return remedy.isGroup
        ? StepRemedy.group(
            remedy.parts,
            remedy.groupTaken,
            frequency: remedy.frequency,
          )
        : remedy;
  }
}

bool _isNumber(String word) => RegExp(r'^\d{1,6}$').hasMatch(word);

/// Forms counted in units: after a number, an amount ("10 drops").
const _countable = {
  'Pellets',
  'Globules',
  'Tablets',
  'Drops',
  'Granules',
  'Capsules',
};

/// The words for each of [productForms], singular and plural.
final _formWords = {
  for (final form in productForms) ...{
    form.toLowerCase(): form,
    if (form.endsWith('s'))
      form.substring(0, form.length - 1).toLowerCase(): form,
  },
};

/// The one of [productForms] that [word] names, in any case, singular or
/// plural ("liquid", "Pellet"); null for any other word.
String? formNamed(String word) => _formWords[word.trim().toLowerCase()];

/// Not how a form is written (that is FORM:, apart from the remedy): only
/// to see one written into a remedy's words, and say where it goes.
/// [text] without the form it says to take a remedy in, and that form:
/// "Arnica montana 200C, in liquid" is "Arnica montana 200C" and Liquid;
/// "(liquid)", "as pellets", "liquid form" read the same. A form is read
/// only after the name, and only when one is written: two ("pellets or
/// liquid") are left as written, for the user to settle. "10 drops" is an
/// amount, not a form.
(String, String?) formIn(String text) {
  final words = [for (final m in RegExp(r'[A-Za-z]+').allMatches(text)) m];
  final found = <String>{};
  // Every form named, anywhere: two ("pellets or liquid") are not chosen
  // between.
  final named = <String>{};
  RegExpMatch? at;
  for (final (i, m) in words.indexed) {
    final form = _formWords[m[0]!.toLowerCase()];
    if (form == null || i == 0) continue;
    named.add(form);
    // Only at the end ("… 200C, liquid", "… liquid form)"): a word inside
    // the name is extra words, asked about.
    if (!RegExp(
      r'^\s*(?:form\b)?\s*\)?\s*$',
      caseSensitive: false,
    ).hasMatch(text.substring(m.end))) {
      continue;
    }
    // "30C, 10 drops": an amount, when a potency is written besides the
    // number. "Arnica 200 pellets" is 200C, in pellets.
    final before = RegExp(r'(\d+)\s*$').firstMatch(text.substring(0, m.start));
    if (before != null &&
        _countable.contains(form) &&
        potenciesIn(text).any((p) => p.value != int.parse(before[1]!))) {
      continue;
    }
    found.add(form);
    at = m;
  }
  if (found.length != 1 || named.length != 1 || at == null) {
    return (text, null);
  }
  final word = RegExp.escape(at[0]!);
  final phrase = RegExp(
    r'[\s,;]*\(?\s*(?:\b(?:in|as)\s+(?:an?\s+)?)?\b' +
        word +
        r'\b(?:\s+form\b)?\s*\)?',
    caseSensitive: false,
  );
  final rest = text.replaceFirst(phrase, ' ').replaceAll(RegExp(r'\s+'), ' ');
  return (rest.trim().replaceAll(RegExp(r'[\s,;]+$'), ''), found.single);
}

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
