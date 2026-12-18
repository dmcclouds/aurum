import 'package:csv/csv.dart';
import 'package:meta/meta.dart';

import 'csv_codec.dart' show csvDelimiterOf;
import 'potency.dart';
import 'protocol.dart';
import 'remedy_finder.dart';
import 'text_normalize.dart';

/// What a spreadsheet column can be imported as.
enum ProtocolField {
  condition('Condition'),
  name('Name'),
  alsoCalled('Also called'),
  line('Line'),
  lineText('A line'),
  remedies('Remedies'),
  potency('Potency'),
  text('Text'),
  notes('Notes'),
  tags('Tags'),
  source('Source'),
  ignore('Not used');

  const ProtocolField(this.label);

  /// How each field is described where columns are matched.
  String get description => switch (this) {
    condition => 'What it is for, e.g. Fever',
    name => 'Tells protocols for one condition apart',
    alsoCalled => 'Other names it goes by, for search',
    line => 'Which line a row belongs to (1st, 2nd…)',
    lineText => 'A whole line of the protocol (1st Line, 2nd Line…)',
    remedies => 'Remedies, with or without potency',
    potency => 'Potency for the remedies on the row',
    text => 'Kept with the row as written',
    notes => 'The protocol’s Notes',
    tags => 'Tags, separated by commas',
    source => 'Where it came from',
    ignore => 'Left out',
  };

  final String label;
}

/// The names the user settled in earlier imports ("Arsenicum" means
/// Arsenicum album), as JSON: their own choices, used again.
const nameChoicesKey = 'protocols.importNames';

/// The columns Import protocols names first, with what goes in each.
const protocolImportMainColumns = <(ProtocolField, String)>[
  (ProtocolField.condition, 'Required, e.g. Fever'),
  (ProtocolField.remedies, 'e.g. Belladonna 30C'),
  (ProtocolField.line, 'e.g. 1st line, 2nd line'),
];

/// The other columns it reads, named in one line under those.
const protocolImportOtherColumns = <ProtocolField>[
  ProtocolField.name,
  ProtocolField.potency,
  ProtocolField.notes,
  ProtocolField.tags,
  ProtocolField.source,
  ProtocolField.alsoCalled,
];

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
  ProtocolField.notes: ['notes', 'note', 'comments', 'comment', 'details'],
  ProtocolField.tags: ['tags', 'tag', 'category', 'categories', 'group'],
  ProtocolField.source: ['source', 'reference', 'book', 'from', 'author'],
  ProtocolField.alsoCalled: [
    'alsocalled',
    'alsoknownas',
    'aka',
    'alias',
    'aliases',
    'othernames',
    'othername',
    'synonyms',
  ],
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
    return SheetTable(rows.first, rows.sublist(1)).withoutEmptyColumns();
  }

  /// Without columns that are empty all the way down, title and all, as
  /// a spreadsheet saved from Excel often has at its right.
  SheetTable withoutEmptyColumns() {
    final width = rows.fold(
      header.length,
      (w, row) => row.length > w ? row.length : w,
    );
    String cell(List<String> row, int i) => i < row.length ? row[i] : '';
    final keep = [
      for (var i = 0; i < width; i++)
        if (cell(header, i).trim().isNotEmpty ||
            rows.any((r) => cell(r, i).trim().isNotEmpty))
          i,
    ];
    if (keep.length == width && header.length == width) return this;
    return SheetTable(
      [for (final i in keep) cell(header, i)],
      [
        for (final row in rows) [for (final i in keep) cell(row, i)],
      ],
    );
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
    // "1st Line", "Line 2", "Second line": a whole line of the protocol.
    if (isLineHeader(title)) {
      result[index] = ProtocolField.lineText;
      continue;
    }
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
    // Anything else is kept as text, never dropped unless the user says.
    result.putIfAbsent(index, () => ProtocolField.text);
  }
  return result;
}

/// Protocols pasted as text, read as a sheet with one row per protocol.
///
/// A blank line separates protocols. Each one's first line says what it is
/// for, with an optional name after a dash ("Fever – Banerji"); text after
/// a colon on that line ("Fever: Belladonna 30C") is its first line. A
/// line starting "1st line", "Line 2" or "Option 2" starts that line; one
/// starting "Notes:" starts the notes. Every other line is kept, as
/// written, with the line above it.
({SheetTable table, Map<int, ProtocolField> columns, bool options}) pastedSheet(
  String text,
) {
  final blocks = text
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split(RegExp(r'\n\s*\n'))
      .map((b) => b.trim())
      .where((b) => b.isNotEmpty);
  final marker = RegExp(
    r'^\s*((?:\d{1,2}(?:st|nd|rd|th)?|first|second|third|fourth|fifth|'
    r'sixth)\s+line|line\s*\d{1,2}|option\s*\d{1,2})\b[\s:.)\-–—]*',
    caseSensitive: false,
  );
  final notesMarker = RegExp(r'^\s*notes?\s*:\s*', caseSensitive: false);
  var options = false;
  final rows =
      <
        ({String condition, String name, Map<int, String> lines, String notes})
      >[];
  for (final block in blocks) {
    final all = block.split('\n');
    var title = all.first.trim();
    final lines = <int, List<String>>{};
    final notes = <String>[];
    var at = 1;
    var inNotes = false;
    final colon = RegExp(r'^([^:]{1,40}):\s*(.+)$').firstMatch(title);
    if (colon != null && wordsOf(colon.group(1)!).length <= 4) {
      title = colon.group(1)!.trim();
      lines[1] = [colon.group(2)!.trim()];
    }
    final dash = RegExp(r'^(.+?)\s+[–—-]\s+(.+)$').firstMatch(title);
    final condition = dash?.group(1)?.trim() ?? title;
    final name = dash?.group(2)?.trim() ?? '';
    for (final raw in all.skip(1)) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final m = marker.firstMatch(line);
      final order = m == null ? null : _markerOrder(m.group(1)!);
      if (order != null) {
        if (m!.group(1)!.toLowerCase().startsWith('option')) options = true;
        at = order;
        inNotes = false;
        final rest = line.substring(m.end).trim();
        lines.putIfAbsent(at, () => []);
        if (rest.isNotEmpty) lines[at]!.add(rest);
        continue;
      }
      final n = notesMarker.firstMatch(line);
      if (n != null) {
        inNotes = true;
        final rest = line.substring(n.end).trim();
        if (rest.isNotEmpty) notes.add(rest);
        continue;
      }
      (inNotes ? notes : lines.putIfAbsent(at, () => [])).add(line);
    }
    rows.add((
      condition: condition,
      name: name,
      lines: {
        for (final e in lines.entries)
          if (e.value.isNotEmpty) e.key: e.value.join('\n'),
      },
      notes: notes.join('\n'),
    ));
  }
  final most = rows.fold(
    1,
    (m, r) => r.lines.keys.fold(m, (m, k) => k > m ? k : m),
  );
  final header = [
    'Condition',
    'Name',
    for (var k = 1; k <= most; k++) '${ordinal(k)} Line',
    'Notes',
  ];
  return (
    table: SheetTable(header, [
      for (final r in rows)
        [
          r.condition,
          r.name,
          for (var k = 1; k <= most; k++) r.lines[k] ?? '',
          r.notes,
        ],
    ]),
    columns: {
      0: ProtocolField.condition,
      1: ProtocolField.name,
      for (var k = 1; k <= most; k++) k + 1: ProtocolField.lineText,
      most + 2: ProtocolField.notes,
    },
    options: options,
  );
}

int? _markerOrder(String marker) {
  final lower = marker.toLowerCase();
  if (lower.startsWith('option')) {
    return int.tryParse(lower.replaceAll(RegExp(r'\D'), ''));
  }
  return _lineOrder(lower);
}

/// Whether [columns] for [header] are clear enough to go straight to the
/// preview: a column says what each protocol is for, and every column has
/// a title. The user can still change them from the preview.
bool columnsAreClear(List<String> header, Map<int, ProtocolField> columns) =>
    header.every((t) => t.trim().isNotEmpty) &&
    columns.values.contains(ProtocolField.condition) &&
    columns.values.any(
      (f) =>
          f == ProtocolField.remedies ||
          f == ProtocolField.lineText ||
          f == ProtocolField.text,
    );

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
    required this.skippedEmpty,
  });

  /// The same, with [list] in place of its protocols.
  ProtocolImportPreview withProtocols(List<Protocol> list) =>
      ProtocolImportPreview(
        protocols: list,
        names: names,
        potenciesToConfirm: potenciesToConfirm,
        numbersOnly: numbersOnly,
        rowsAsText: rowsAsText,
        skippedEmpty: skippedEmpty,
      );

  final List<Protocol> protocols;

  /// Remedy names Aurum is not sure of, each once.
  final List<NameToConfirm> names;

  /// Remedies whose potency waits for the user (two written, or a number
  /// alone when the user asked to choose each).
  final int potenciesToConfirm;

  /// Potencies written as a number alone ("200").
  final int numbersOnly;

  /// Rows with no remedy found: kept as text alone.
  final int rowsAsText;

  /// Rows with nothing in them.
  final int skippedEmpty;

  int get remedyCount => protocols.fold(0, (sum, p) => sum + p.remedies.length);

  /// A row to show as an example: the first with a remedy to confirm, else
  /// the first with any remedy.
  ProtocolStep? get example {
    final steps = [
      for (final p in protocols)
        for (final line in p.lines)
          for (final step in line.steps)
            if (step.asWritten && step.remedies.isNotEmpty) step,
    ];
    return steps
            .where((s) => s.remedies.any((r) => r.needsConfirming))
            .firstOrNull ??
        steps.firstOrNull;
  }
}

/// Reads [table] as protocols, with [columns] as the user confirmed them.
///
/// Never fails and never changes or drops what was written: each row
/// becomes a step of its own text, exactly as written (a Remedy and a
/// Potency cell side by side, other columns as "Column: value"), and the
/// remedies found in it go with it as chips. Only remedy names and
/// potencies are read, strictly: those Aurum is not sure of are left to
/// confirm. A column not in [columns] is kept as text.
///
/// Rows belong to the protocol named by their For and Name cells; a row
/// with both empty continues the protocol above (how a sheet with merged
/// or blank cells reads). [numbersAs] is the scale a number alone is read
/// on; null leaves each to confirm. [owned] are remedy names the user has.
ProtocolImportPreview readProtocols(
  SheetTable table, {
  required Map<int, ProtocolField> columns,
  required String Function() newId,
  required DateTime now,
  PotencyScale? numbersAs = PotencyScale.centesimal,
  Iterable<String> owned = const [],
  String fallbackCondition = 'Imported',
  bool separateRows = false,
}) {
  ProtocolField fieldOf(int index) => columns[index] ?? ProtocolField.text;
  final width = table.rows.fold(
    table.header.length,
    (w, row) => row.length > w ? row.length : w,
  );
  int? columnOf(ProtocolField field) {
    for (var i = 0; i < width; i++) {
      if (fieldOf(i) == field) return i;
    }
    return null;
  }

  final conditionCol = columnOf(ProtocolField.condition);
  final nameCol = columnOf(ProtocolField.name);
  // A row holding whole lines (1st Line, 2nd Line…) is a whole protocol:
  // two rows for one condition are two protocols (two books, two
  // doctors), never merged into one.
  final rowPerProtocol =
      separateRows || columns.values.contains(ProtocolField.lineText);

  final builders = <String, _ProtocolBuilder>{};
  _ProtocolBuilder? current;
  var skippedEmpty = 0;
  var rowsAsText = 0;
  var numbersOnly = 0;
  var potenciesToConfirm = 0;
  final unsure = <String>[];

  void count(List<StepRemedy> remedies) {
    for (final remedy in remedies) {
      if (remedy.writtenWithNumberAlone) numbersOnly++;
      if (remedy.potencyToConfirm) potenciesToConfirm++;
      if (!remedy.isSettled) {
        unsure.add(remedy.writtenName);
      }
    }
  }

  String cellAt(List<String> row, int? index) =>
      index == null || index >= row.length ? '' : row[index].trim();

  List<String> cellsOf(List<String> row, ProtocolField field) => [
    for (var i = 0; i < width; i++)
      if (fieldOf(i) == field && cellAt(row, i).isNotEmpty) cellAt(row, i),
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
      // Pasted text: each block is a protocol of its own, even when two
      // are for the same condition.
      final key = rowPerProtocol
          ? '#${builders.length}'
          : '${conditions.join('|').toLowerCase()}#${name.toLowerCase()}';
      current = builders.putIfAbsent(
        key,
        () => _ProtocolBuilder(conditions, name.isEmpty ? null : name),
      );
    }
    final protocol = current;

    for (final tag in cellsOf(row, ProtocolField.tags)) {
      protocol.tags.addAll(_splitList(tag));
    }
    protocol.sources.addAll(cellsOf(row, ProtocolField.source));
    for (final names in cellsOf(row, ProtocolField.alsoCalled)) {
      protocol.alsoCalled.addAll(_splitList(names));
    }
    protocol.notes.addAll(cellsOf(row, ProtocolField.notes));

    // Columns that each hold a whole line ("1st Line", "2nd Line").
    final lineColumns = [
      for (var i = 0; i < width; i++)
        if (fieldOf(i) == ProtocolField.lineText) i,
    ];
    for (final i in lineColumns) {
      final cell = cellAt(row, i);
      if (cell.isEmpty) continue;
      final header = i < table.header.length ? table.header[i].trim() : '';
      final remedies = findRemedies(cell, owned: owned, numbersAs: numbersAs);
      count(remedies);
      if (remedies.isEmpty) rowsAsText++;
      protocol
          .lineFor(header.isEmpty ? '${lineColumns.indexOf(i) + 1}' : header)
          .steps
          .add(ProtocolStep.written(cell, remedies: remedies));
    }

    // The row's text, as written.
    final potencyCell = cellsOf(row, ProtocolField.potency).join(' ');
    final remedyCells = cellsOf(row, ProtocolField.remedies);
    final textCells = [
      for (var i = 0; i < width; i++)
        if (fieldOf(i) == ProtocolField.text && cellAt(row, i).isNotEmpty)
          i < table.header.length && table.header[i].trim().isNotEmpty
              ? '${table.header[i].trim()}: ${cellAt(row, i)}'
              : cellAt(row, i),
    ];
    final written = [
      for (final cell in remedyCells)
        potencyCell.isEmpty ? cell : '$cell $potencyCell',
      if (remedyCells.isEmpty && potencyCell.isNotEmpty) potencyCell,
      ...textCells,
    ];
    if (written.isEmpty) continue; // Only protocol-level cells.
    if (lineColumns.isNotEmpty && remedyCells.isEmpty && potencyCell.isEmpty) {
      // Lines come from their own columns: other text goes with Notes.
      protocol.notes.addAll(textCells);
      continue;
    }
    final line = protocol.lineFor(cellsOf(row, ProtocolField.line).join(' '));

    final remedies = <StepRemedy>[];
    final keys = <String>{};
    void take(Iterable<StepRemedy> found) {
      for (final r in found) {
        if (keys.add(r.key)) remedies.add(r);
      }
    }

    for (final cell in remedyCells) {
      take(
        findRemedies(
          cell,
          owned: owned,
          numbersAs: numbersAs,
          potency: potencyCell.isEmpty ? null : potencyCell,
          loose: true,
        ),
      );
    }
    for (final cell in textCells) {
      take(findRemedies(cell, owned: owned, numbersAs: numbersAs));
    }

    count(remedies);
    if (remedies.isEmpty) rowsAsText++;
    line.steps.add(
      ProtocolStep.written(written.join('\n'), remedies: remedies),
    );
  }

  final protocols = [
    for (final builder in builders.values) builder.build(newId(), now),
  ];
  return ProtocolImportPreview(
    protocols: protocols,
    names: countNames(unsure),
    potenciesToConfirm: potenciesToConfirm,
    numbersOnly: numbersOnly,
    rowsAsText: rowsAsText,
    skippedEmpty: skippedEmpty,
  );
}

/// Applies the user's choices for unsure names ("Arsenicum" means
/// Arsenicum album) to every remedy written so. A name with no choice stays
/// as it is, to confirm later on its protocol.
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
                    for (final r in step.remedies)
                      if (!r.isSettled &&
                          choices[r.writtenName.toLowerCase()] != null)
                        r.settle(choices[r.writtenName.toLowerCase()]!)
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

List<String> _splitList(String text) => [
  for (final part in text.split(RegExp(r'[,;]')))
    if (tidy(part).isNotEmpty) tidy(part),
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
  final alsoCalled = <String>{};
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
      // One Source: a Source column tells protocols apart, as a name does.
      name: name ?? (sources.isEmpty ? null : sources.join('; ')),
      alsoCalled: alsoCalled.toList(),
      source: name == null || sources.isEmpty ? null : sources.join('; '),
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

/// Whether a column heading names a line: "1st Line", "Line 2", "Second
/// line", "3rd line protocol".
bool isLineHeader(String title) {
  final words = wordsOf(title).where((w) => w != 'protocol').toList();
  return words.contains('line') && _lineOrder(words.join(' ')) != null;
}

/// "2", "2nd", "2nd line", "Second line", "Line 2" → 2; anything else null.
int? _lineOrder(String text) {
  final words = wordsOf(text).where((w) => w != 'line').toList();
  if (words.length != 1) return null;
  final word = words.single;
  final number = RegExp(r'^(\d{1,2})(st|nd|rd|th)?$').firstMatch(word);
  if (number != null) return int.parse(number.group(1)!);
  return _ordinalWords[word];
}
