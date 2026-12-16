import 'package:csv/csv.dart';
import 'package:meta/meta.dart';

import 'csv_codec.dart' show csvDelimiterOf;
import 'potency.dart';
import 'protocol.dart';
import 'text_normalize.dart';

/// What a spreadsheet column can be imported as.
enum ProtocolField {
  condition('For'),
  name('Name'),
  line('Line'),
  remedies('Remedies'),
  potency('Potency'),
  frequency('How often'),
  dose('Dose'),
  onlyIf('Only if'),
  stepNote('Step note'),
  notes('Protocol notes'),
  tags('Tags'),
  source('Source'),
  ignore('Not used');

  const ProtocolField(this.label);

  final String label;
}

/// Usual column names for each field, compared after [compactKey]. Only a
/// guess the user sees and can change before anything is imported.
const _aliases = <ProtocolField, List<String>>{
  ProtocolField.condition: [
    'for',
    'condition',
    'conditions',
    'ailment',
    'illness',
    'complaint',
    'disease',
    'problem',
    'issue',
    'symptom',
    'indication',
    'use',
  ],
  ProtocolField.name: ['name', 'protocol', 'protocolname', 'title'],
  ProtocolField.line: ['line', 'stage', 'step', 'order', 'phase', 'level'],
  ProtocolField.remedies: [
    'remedy',
    'remedies',
    'medicine',
    'medicines',
    'medication',
    'rx',
    'treatment',
    'remedyandpotency',
  ],
  ProtocolField.potency: ['potency', 'potencies', 'strength', 'dilution'],
  ProtocolField.frequency: [
    'frequency',
    'howoften',
    'dosing',
    'repetition',
    'schedule',
    'when',
    'timing',
    'freq',
  ],
  ProtocolField.dose: ['dose', 'dosage', 'amount', 'quantity', 'method'],
  ProtocolField.onlyIf: ['onlyif', 'if', 'condition if'],
  ProtocolField.stepNote: ['stepnote', 'remedynote'],
  ProtocolField.notes: ['notes', 'note', 'comments', 'comment', 'details'],
  ProtocolField.tags: ['tags', 'tag', 'category', 'categories', 'group'],
  ProtocolField.source: ['source', 'reference', 'book', 'from', 'author'],
};

/// A spreadsheet as read: its header and rows, every cell as text.
@immutable
class SheetTable {
  const SheetTable(this.header, this.rows);

  final List<String> header;
  final List<List<String>> rows;

  /// Reads CSV text (comma, semicolon or tab separated). Never throws: an
  /// unreadable file is an empty table.
  factory SheetTable.parse(String text) {
    final clean = text
        .replaceFirst('﻿', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    List<List<dynamic>> table;
    try {
      table = CsvToListConverter(
        shouldParseNumbers: false,
        eol: '\n',
        fieldDelimiter: csvDelimiterOf(clean),
      ).convert(clean);
    } on Object {
      table = const [];
    }
    final rows = [
      for (final row in table) [for (final cell in row) '$cell'.trim()],
    ];
    // Leading empty rows are not the header.
    while (rows.isNotEmpty && rows.first.every((c) => c.isEmpty)) {
      rows.removeAt(0);
    }
    if (rows.isEmpty) return const SheetTable([], []);
    return SheetTable(rows.first, rows.sublist(1));
  }

  /// A few values from column [index], for showing what it holds.
  List<String> samples(int index, {int count = 3}) => {
    for (final row in rows)
      if (index < row.length && row[index].isNotEmpty) row[index],
  }.take(count).toList();
}

/// The fields guessed for each column of [header]: each field to the first
/// column whose name is one of its usual names; the rest are kept as notes
/// unless the user says otherwise.
Map<int, ProtocolField> guessColumns(List<String> header) {
  final result = <int, ProtocolField>{};
  for (final (index, title) in header.indexed) {
    // "Remedy 1", "Remedy 2": numbered columns are the same field.
    final key = compactKey(title).replaceFirst(RegExp(r'\d+$'), '');
    for (final entry in _aliases.entries) {
      final repeats = entry.key == ProtocolField.remedies;
      if (!repeats && result.values.contains(entry.key)) continue;
      if (entry.value.map(compactKey).contains(key)) {
        result[index] = entry.key;
        break;
      }
    }
  }
  return result;
}

/// Something in the file Aurum would not decide alone.
@immutable
class NameToConfirm {
  const NameToConfirm(this.written, this.rows);

  /// The name as written ("Arsenicum").
  final String written;

  /// How many remedies were written so.
  final int rows;
}

/// The protocols a file would give, and what needs the user, before
/// anything is saved.
@immutable
class ProtocolImportPreview {
  const ProtocolImportPreview({
    required this.protocols,
    required this.names,
    required this.potenciesToConfirm,
    required this.numbersOnly,
    required this.rowsAsText,
    required this.columnsAsNotes,
    required this.skippedEmpty,
  });

  final List<Protocol> protocols;

  /// Remedy names Aurum is not sure of, each once.
  final List<NameToConfirm> names;

  /// Remedies written with more than one potency.
  final int potenciesToConfirm;

  /// Potencies written as a number alone ("200"), read on the scale the
  /// user chose.
  final int numbersOnly;

  /// Rows with no remedy Aurum could find, kept as text-only steps.
  final int rowsAsText;

  /// Columns not used for a field, kept in each step's note.
  final List<String> columnsAsNotes;

  /// Rows with nothing in them.
  final int skippedEmpty;

  int get remedyCount => protocols.fold(0, (sum, p) => sum + p.remedies.length);
}

/// Words that say two remedies are taken in turn.
final _alternately = RegExp(
  r'\b(alternately|alternate|alternating|alternated|alt\.?|in turn)\b|⇄|<->',
  caseSensitive: false,
);

/// Reads [table] as protocols, with [columns] as the user confirmed them.
///
/// Never fails and never drops text: a cell that is not a remedy, potency
/// or other field ends up in a note, and a row with no remedy becomes a
/// step of text alone. Only remedy names and potencies are made structured,
/// and those Aurum is not sure of are left to confirm.
///
/// Rows belong to the protocol named by their For and Name cells; a row
/// with both empty continues the protocol above (how a sheet with merged
/// or blank cells reads). [numbersAs] is the scale a number alone is read
/// on. [owned] are remedy names the user has, which count as clear.
ProtocolImportPreview readProtocols(
  SheetTable table, {
  required Map<int, ProtocolField> columns,
  required String Function() newId,
  required DateTime now,
  PotencyScale numbersAs = PotencyScale.centesimal,
  Iterable<String> owned = const [],
  String fallbackCondition = 'Imported',
}) {
  int? columnOf(ProtocolField field) {
    for (final entry in columns.entries) {
      if (entry.value == field) return entry.key;
    }
    return null;
  }

  final conditionCol = columnOf(ProtocolField.condition);
  final nameCol = columnOf(ProtocolField.name);
  final notesAsColumns = [
    for (var i = 0; i < table.header.length; i++)
      if (!columns.containsKey(i)) i,
  ];

  final builders = <String, _ProtocolBuilder>{};
  _ProtocolBuilder? current;
  var skippedEmpty = 0;
  var rowsAsText = 0;
  var numbersOnly = 0;
  var potenciesToConfirm = 0;
  final unsure = <String, int>{};

  String cellAt(List<String> row, int? index) =>
      index == null || index >= row.length ? '' : row[index].trim();

  List<String> cellsOf(List<String> row, ProtocolField field) => [
    for (final entry in columns.entries)
      if (entry.value == field && cellAt(row, entry.key).isNotEmpty)
        cellAt(row, entry.key),
  ];

  for (final row in table.rows) {
    if (row.every((c) => c.trim().isEmpty)) {
      skippedEmpty++;
      continue;
    }
    final condition = cellAt(row, conditionCol);
    final name = cellAt(row, nameCol);
    if (condition.isNotEmpty || name.isNotEmpty || current == null) {
      final conditions = condition.isEmpty
          ? (current?.conditions ?? [fallbackCondition])
          : _splitList(condition);
      final key = '${conditions.join('|').toLowerCase()}#${name.toLowerCase()}';
      current = builders.putIfAbsent(
        key,
        () => _ProtocolBuilder(conditions, name.isEmpty ? null : name),
      );
    }
    final protocol = current;

    for (final tag in cellsOf(row, ProtocolField.tags)) {
      protocol.tags.addAll(_splitList(tag));
    }
    for (final source in cellsOf(row, ProtocolField.source)) {
      protocol.sources.add(source);
    }
    for (final note in cellsOf(row, ProtocolField.notes)) {
      protocol.notes.add(note);
    }

    // The line: a number or ordinal orders it ("2", "2nd", "Second line");
    // other words name it ("For fever").
    final lineText = cellsOf(row, ProtocolField.line).join(' ');
    final line = protocol.lineFor(lineText);

    final frequency = cellsOf(row, ProtocolField.frequency).join('; ');
    final dose = cellsOf(row, ProtocolField.dose).join('; ');
    final onlyIf = cellsOf(row, ProtocolField.onlyIf).join('; ');
    final stepNotes = [
      ...cellsOf(row, ProtocolField.stepNote),
      for (final i in notesAsColumns)
        if (cellAt(row, i).isNotEmpty)
          i < table.header.length && table.header[i].trim().isNotEmpty
              ? '${table.header[i].trim()}: ${cellAt(row, i)}'
              : cellAt(row, i),
    ];

    final remedyCells = cellsOf(row, ProtocolField.remedies);
    final potencyCell = cellsOf(row, ProtocolField.potency).join(' ');
    final remedies = <StepRemedy>[];
    for (final cell in remedyCells) {
      var keepCell = RegExp(
        r'\b(and|then|with|or)\b',
        caseSensitive: false,
      ).hasMatch(_withoutPotencyOr(cell));
      for (final piece in _splitRemedies(cell)) {
        final text = potencyCell.isEmpty || potenciesIn(piece).isNotEmpty
            ? piece
            : '$piece $potencyCell';
        final remedy = StepRemedy.read(
          text,
          owned: owned,
          numbersAs: numbersAs,
        );
        final looksLikeRemedy =
            remedy.isSettled ||
            remedy.potency != null ||
            remedy.potencyToConfirm ||
            remedy.choices(owned: owned).isNotEmpty;
        if (!looksLikeRemedy) {
          // Not a remedy Aurum can see: the cell is kept as written.
          keepCell = true;
          continue;
        }
        remedies.add(remedy);
        if (remedy.potencyFromNumber) numbersOnly++;
        if (remedy.potencyToConfirm) potenciesToConfirm++;
        if (!remedy.isSettled) {
          final key = remedy.writtenName;
          unsure[key] = (unsure[key] ?? 0) + 1;
        }
      }
      // Words the split would lose ("then", "stop when better") stay.
      if (keepCell) stepNotes.insert(0, cell);
    }

    final joined = remedyCells.join(' ');
    final taken = remedies.length < 2
        ? Taken.together
        : _alternately.hasMatch('$joined $frequency')
        ? Taken.alternately
        : joined.contains('+') && !joined.contains(RegExp(r'[,;]'))
        ? Taken.together
        : Taken.unstated;

    if (remedies.isEmpty) {
      final texts = [
        for (final cell in remedyCells)
          if (!stepNotes.contains(cell)) cell,
        if (potencyCell.isNotEmpty) potencyCell,
      ];
      if (texts.isEmpty &&
          frequency.isEmpty &&
          dose.isEmpty &&
          onlyIf.isEmpty &&
          stepNotes.isEmpty) {
        // Only protocol-level cells (For, Name, tags, notes) on this row.
        continue;
      }
      rowsAsText++;
      stepNotes.insertAll(0, texts);
    }

    line.steps.add(
      ProtocolStep(
        remedies: remedies,
        taken: taken,
        frequency: _orNull(frequency),
        dose: _orNull(dose),
        onlyIf: _orNull(onlyIf),
        note: _orNull(stepNotes.join('\n')),
      ),
    );
  }

  final protocols = [
    for (final builder in builders.values) builder.build(newId(), now),
  ];
  return ProtocolImportPreview(
    protocols: protocols,
    names: [
      for (final entry in unsure.entries) NameToConfirm(entry.key, entry.value),
    ]..sort((a, b) => b.rows.compareTo(a.rows)),
    potenciesToConfirm: potenciesToConfirm,
    numbersOnly: numbersOnly,
    rowsAsText: rowsAsText,
    columnsAsNotes: [
      for (final i in notesAsColumns)
        if (table.header[i].trim().isNotEmpty) table.header[i].trim(),
    ],
    skippedEmpty: skippedEmpty,
  );
}

/// Applies the user's choices for unsure names ("Arsenicum" means
/// Arsenicum album) to every remedy written so. A name with no choice stays
/// as it is, to confirm later on its protocol.
List<Protocol> applyNameChoices(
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
                    for (final r in step.remedies)
                      if (!r.isSettled && choices[r.writtenName] != null)
                        r.settle(choices[r.writtenName]!)
                      else
                        r,
                  ],
                ),
            ],
          ),
      ],
    ),
];

/// Every piece of text in [table]'s non-empty cells, for checking that an
/// import kept all of it.
Iterable<String> cellTexts(SheetTable table) sync* {
  for (final row in table.rows) {
    for (final cell in row) {
      if (cell.trim().isNotEmpty) yield cell.trim();
    }
  }
}

/// Everything [protocol] holds as text: what an import must account for.
String protocolText(Protocol protocol) => [
  ...protocol.conditions,
  ?protocol.name,
  ?protocol.source,
  ...protocol.tags,
  ?protocol.notes,
  for (final (i, line) in protocol.lines.indexed) ...[
    ?protocol.lineHeading(i),
    ?line.label,
    ?line.note,
    for (final step in line.steps) ...[
      for (final remedy in step.remedies) remedy.written,
      ?step.frequency,
      ?step.dose,
      ?step.onlyIf,
      ?step.note,
    ],
  ],
].join('\n');

String? _orNull(String text) {
  final t = text.trim();
  return t.isEmpty ? null : t;
}

List<String> _splitList(String text) => [
  for (final part in text.split(RegExp(r'[,;]')))
    if (tidy(part).isNotEmpty) tidy(part),
];

/// Splits a cell into the remedies it names: on "+", ";", new lines, and
/// on words that join remedies ("and", "alternately with"). A comma splits
/// only where a name follows it, so "Arnica 30C, 200C" stays one remedy.
List<String> _splitRemedies(String cell) {
  final rough = cell
      .split(
        RegExp(
          r'\s*(?:\+|;|\n|\band\b|\bthen\b|\bwith\b|⇄|<->|'
          r'\balternately\b|\balternating\b|\balternate\b|\balt\.?(?=\s))\s*',
          caseSensitive: false,
        ),
      )
      .map(tidy)
      .where((p) => p.isNotEmpty);
  final result = <String>[];
  for (final part in rough) {
    final commaParts = part.split(',').map(tidy).where((p) => p.isNotEmpty);
    for (final piece in commaParts) {
      final isPotencyOnly = _nameWords(piece).isEmpty;
      if (isPotencyOnly && result.isNotEmpty) {
        result[result.length - 1] = '${result.last}, $piece';
      } else {
        result.add(piece);
      }
    }
  }
  return result;
}

/// [text] without the "or" between two potencies ("30C or 200C"), so it
/// is not mistaken for a word joining remedies.
String _withoutPotencyOr(String text) {
  final words = text.split(RegExp(r'\s+'));
  return [
    for (var i = 0; i < words.length; i++)
      if (!(words[i].toLowerCase() == 'or' &&
          i > 0 &&
          i < words.length - 1 &&
          potenciesIn(words[i - 1]).isNotEmpty &&
          potenciesIn(words[i + 1]).isNotEmpty))
        words[i],
  ].join(' ');
}

List<String> _nameWords(String text) => [
  for (final word in text.split(RegExp(r'\s+')))
    if (word.isNotEmpty && potenciesIn(word).isEmpty) word,
];

class _LineBuilder {
  _LineBuilder(this.order, this.label);

  final int order;
  final String? label;
  final steps = <ProtocolStep>[];
}

class _ProtocolBuilder {
  _ProtocolBuilder(this.conditions, this.name);

  final List<String> conditions;
  final String? name;
  final tags = <String>{};
  final sources = <String>{};
  final notes = <String>[];
  final lines = <_LineBuilder>[];

  _LineBuilder lineFor(String text) {
    final trimmed = text.trim();
    final order = _lineOrder(trimmed);
    final label = trimmed.isEmpty || order != null ? null : trimmed;
    final number = order ?? (trimmed.isEmpty ? 1 : null);
    for (final line in lines) {
      if (number != null && line.order == number && line.label == null) {
        return line;
      }
      if (label != null && line.label?.toLowerCase() == label.toLowerCase()) {
        return line;
      }
    }
    final created = _LineBuilder(number ?? 1000 + lines.length, label);
    lines.add(created);
    return created;
  }

  Protocol build(String id, DateTime now) {
    final ordered = [...lines]..sort((a, b) => a.order.compareTo(b.order));
    final notesText = <String>[];
    for (final note in notes) {
      if (!notesText.contains(note)) notesText.add(note);
    }
    return Protocol(
      id: id,
      conditions: conditions,
      name: name,
      source: sources.isEmpty ? null : sources.join('; '),
      tags: tags.toList(),
      notes: notesText.isEmpty ? null : notesText.join('\n'),
      lines: ordered.isEmpty
          ? const [ProtocolLine(steps: [])]
          : [
              for (final line in ordered)
                ProtocolLine(label: line.label, steps: line.steps),
            ],
      createdAt: now,
      updatedAt: now,
    );
  }
}

const _ordinalWords = {
  'first': 1,
  'second': 2,
  'third': 3,
  'fourth': 4,
  'fifth': 5,
  'sixth': 6,
  'seventh': 7,
  'eighth': 8,
  'ninth': 9,
  'tenth': 10,
};

/// "2", "2nd", "2nd line", "Second line", "Line 2" → 2; anything else null.
int? _lineOrder(String text) {
  final words = wordsOf(text).where((w) => w != 'line').toList();
  if (words.length != 1) return null;
  final word = words.single;
  final number = RegExp(r'^(\d{1,2})(st|nd|rd|th)?$').firstMatch(word);
  if (number != null) return int.parse(number.group(1)!);
  return _ordinalWords[word];
}
