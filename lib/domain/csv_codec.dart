import 'package:csv/csv.dart';

import 'location.dart';
import 'potency.dart';
import 'product.dart';
import 'text_normalize.dart';

/// The spreadsheet columns, in export order. Import also accepts common
/// alternatives for each (see [_headerAliases]) in any order.
const csvColumns = <String>[
  'Type',
  'Name',
  'Potency',
  'Ingredients',
  'Strength',
  'Brand',
  'Form',
  'Size',
  'Size unit',
  'Pellet size',
  'Quantity',
  'Location',
  'Slot',
  'Location type',
  'Slots',
  'Barcode',
  'Tags',
  'To Buy',
  'To Buy note',
  'Notes',
  'Added',
];

const _headerAliases = <String, List<String>>{
  'Type': ['type', 'kind'],
  'Name': ['name', 'remedy', 'product'],
  'Potency': ['potency', 'strength c', 'dilution'],
  'Ingredients': ['ingredients', 'components'],
  'Strength': ['strength', 'dose'],
  // Maker was this column's name before 2026-12-19.
  'Brand': ['brand', 'maker', 'manufacturer', 'brand name', 'company'],
  'Form': ['form', 'dosage form'],
  'Size': ['size', 'amount'],
  'Size unit': ['size unit', 'unit', 'units'],
  'Pellet size': ['pellet size', 'pellet'],
  'Quantity': ['quantity', 'qty', 'count', 'how many', 'on hand'],
  'Location': ['location', 'place', 'where', 'shelf'],
  'Slot': ['slot', 'position'],
  'Location type': ['location type'],
  'Slots': ['slots'],
  'Barcode': ['barcode', 'upc', 'ean'],
  'Tags': ['tags', 'tag', 'category'],
  'To Buy': ['to buy', 'tobuy', 'reorder', 'shopping'],
  'To Buy note': ['to buy note'],
  'Notes': ['notes', 'note', 'comments'],
  'Added': ['added', 'date added'],
};

/// Writes products as a spreadsheet, one row per place a product is in
/// (one row with a quantity of 0 for a product that is out). Lists
/// (ingredients, tags) are joined with "; " and locations with " > ".
String exportProductsCsv(List<Product> products, LocationTree locations) {
  String path(String? id) =>
      locations.pathTo(id ?? '').map((l) => l.name).join(' > ');
  List<Object?> row(Product p, Stock? at, {required int count}) => [
    _kindLabel(p.kind),
    p.name,
    p.potency?.label ?? '',
    p.ingredients.map(_ingredientText).join('; '),
    p.strength ?? '',
    p.maker ?? '',
    p.form ?? '',
    p.sizeLabel == null ? '' : _number(p.sizeAmount!),
    p.sizeUnit ?? '',
    p.pelletSize ?? '',
    count,
    path(at?.locationId),
    at?.slot?.toString() ?? '',
    '',
    '',
    p.barcode ?? '',
    p.tags.join('; '),
    p.reorder == ReorderState.needed ? 'Needed' : '',
    p.toBuyNote ?? '',
    p.notes ?? '',
    csvDateTime(p.createdAt),
  ];
  // Every place, after the products: what each is and its order, empty
  // ones too, so they all come back as they were.
  final places = <Location>[];
  void visit(Location l) {
    places.add(l);
    locations.childrenOf(l.id).forEach(visit);
  }

  locations.roots.forEach(visit);
  final rows = <List<Object?>>[
    csvColumns,
    for (final p in products)
      if (p.places.isEmpty)
        // Out: where it was, with none there.
        row(p, p.lastPlace, count: 0)
      else
        for (final at in p.places) row(p, at, count: at.count),
    for (final l in places)
      [
        _locationRow,
        for (final c in csvColumns.skip(1))
          switch (c) {
            'Location' => path(l.id),
            'Location type' => _typeLabel(locations.typeOf(l)),
            'Slots' => l.slotCount?.toString() ?? '',
            _ => '',
          },
      ],
  ];
  return const ListToCsvConverter().convert(rows);
}

/// The Type of a row that is a place, not a product.
const _locationRow = 'Location';

String _typeLabel(LocationType type) => switch (type) {
  LocationType.place => 'Place',
  LocationType.container => 'Container',
  LocationType.slotCase => 'Case',
};

LocationType? _typeFromLabel(String? text) => switch (compactKey(text ?? '')) {
  'place' => LocationType.place,
  'container' => LocationType.container,
  'case' => LocationType.slotCase,
  _ => null,
};

/// "Arnica montana (30C)": the potency in brackets, so a name ending in
/// something like a potency ("Vitamin D3") reads back as the name.
String _ingredientText(Ingredient i) =>
    i.potency == null ? i.name : '${i.name} (${i.potency!.label})';

/// "2026-12-18 14:05:33", local time: what a spreadsheet shows as a date.
String csvDateTime(DateTime t) {
  final d = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} '
      '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
}

/// One row read from a spreadsheet: the product's fields, plus the location
/// path as text, since locations are matched or created by the importer.
class ImportedRow {
  ImportedRow({
    required this.rowNumber,
    required this.fields,
    this.locationPath = const [],
  });

  final int rowNumber;
  final Map<String, Object?> fields;
  final List<String> locationPath;
}

/// A place a spreadsheet lists on its own row: its path, what it is, and
/// its slots when a case.
class ImportedLocation {
  ImportedLocation(this.path, {this.type, this.slots});

  final List<String> path;
  final LocationType? type;
  final int? slots;
}

/// The result of reading a spreadsheet: rows that make products, places
/// listed on their own, and rows skipped with the reason, so nothing is
/// dropped silently.
class CsvImportResult {
  CsvImportResult(this.rows, this.skipped, [this.locations = const []]);

  final List<ImportedRow> rows;
  final List<String> skipped;
  final List<ImportedLocation> locations;
}

/// Reads a spreadsheet exported by Aurum or written by hand. Only a Name
/// column is required; every other column is optional and recognised by its
/// usual names ("Manufacturer" for Brand, "Qty" for Quantity).
CsvImportResult parseProductsCsv(String csvText) {
  final text = csvText.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final table = CsvToListConverter(
    shouldParseNumbers: false,
    eol: '\n',
    fieldDelimiter: csvDelimiterOf(text),
  ).convert(text);
  if (table.isEmpty) {
    return CsvImportResult(const [], const ['The file is empty.']);
  }

  final header = table.first
      .map((cell) => '$cell'.trim().toLowerCase())
      .toList();
  final columnIndex = <String, int>{};
  for (final entry in _headerAliases.entries) {
    final index = header.indexWhere(entry.value.contains);
    if (index >= 0) columnIndex[entry.key] = index;
  }
  if (!columnIndex.containsKey('Name')) {
    return CsvImportResult(const [], const [
      'No Name column was found. Add a column headed "Name".',
    ]);
  }

  // Aurum's own export since places have their own rows: an ingredient's
  // potency is in brackets there, never read from its last word.
  final bracketed = columnIndex.containsKey('Location type');
  final rows = <ImportedRow>[];
  final locations = <ImportedLocation>[];
  final skipped = <String>[];
  for (var i = 1; i < table.length; i++) {
    final cells = table[i];
    String? cell(String column) {
      final index = columnIndex[column];
      if (index == null || index >= cells.length) return null;
      final text = tidy('${cells[index]}');
      return text.isEmpty ? null : text;
    }

    // Notes keep their line breaks.
    String? lines(String column) {
      final index = columnIndex[column];
      if (index == null || index >= cells.length) return null;
      final text = '${cells[index]}'.split('\n').map(tidy).join('\n').trim();
      return text.isEmpty ? null : text;
    }

    List<String> pathOf(String? text) => (text ?? '')
        .split(RegExp(r'\s*(?:>|›|/)\s*'))
        .map(tidy)
        .where((part) => part.isNotEmpty)
        .toList();

    if (compactKey(cell('Type') ?? '') == 'location') {
      final path = pathOf(cell('Location'));
      if (path.isNotEmpty) {
        final slots = int.tryParse(cell('Slots') ?? '');
        locations.add(
          ImportedLocation(
            path,
            type: _typeFromLabel(cell('Location type')),
            slots: slots != null && slots > 0 && slots <= maxCaseSlots
                ? slots
                : null,
          ),
        );
      }
      continue;
    }

    final name = cell('Name');
    if (name == null) {
      if (cells.any((c) => '$c'.trim().isNotEmpty)) {
        skipped.add('Row ${i + 1}: no name.');
      }
      continue;
    }

    final ingredients = (cell('Ingredients') ?? '')
        .split(';')
        .map(tidy)
        .where((text) => text.isNotEmpty)
        .map((text) => _ingredientFromText(text, bracketed: bracketed))
        .toList();
    final kind =
        _kindFromLabel(cell('Type')) ??
        (ingredients.length > 1 ? ProductKind.combination : ProductKind.single);
    final potencyText = cell('Potency');
    final potency = potencyText == null ? null : Potency.tryParse(potencyText);
    if (potencyText != null && potency == null) {
      skipped.add(
        'Row ${i + 1}: potency "$potencyText" was not recognised and was left blank.',
      );
    }

    final slotText = cell('Slot');
    var slot = int.tryParse(slotText ?? '');
    if (slot != null && (slot < 1 || slot > maxCaseSlots)) {
      skipped.add(
        'Row ${i + 1}: slot $slot is outside 1 to $maxCaseSlots and was '
        'left blank.',
      );
      slot = null;
    }

    rows.add(
      ImportedRow(
        rowNumber: i + 1,
        locationPath: pathOf(cell('Location')),
        fields: {
          'kind': kind.name,
          'name': name,
          'potency': kind == ProductKind.single ? potency?.label : null,
          'ingredients': kind == ProductKind.combination
              ? ingredients.map((i) => i.toJson()).toList()
              : const [],
          'strength': cell('Strength'),
          'maker': cell('Brand'),
          'form': cell('Form'),
          'sizeAmount': double.tryParse(cell('Size') ?? ''),
          'sizeUnit': cell('Size unit'),
          'pelletSize': cell('Pellet size'),
          'quantity': int.tryParse(cell('Quantity') ?? ''),
          'slot': slot,
          'barcode': cell('Barcode')?.replaceAll(RegExp(r'\D'), ''),
          'tags': (cell('Tags') ?? '')
              .split(';')
              .map(tidy)
              .where((t) => t.isNotEmpty)
              .toList(),
          'reorder': _reorderFromLabel(cell('To Buy')).name,
          'toBuyNote': lines('To Buy note'),
          'notes': lines('Notes'),
          'createdAt': DateTime.tryParse(
            cell('Added') ?? '',
          )?.toUtc().toIso8601String(),
        },
      ),
    );
  }
  return CsvImportResult(rows, skipped, locations);
}

Ingredient _ingredientFromText(String text, {bool bracketed = false}) {
  final inBrackets = RegExp(r'^(.*\S)\s*\(([^()]+)\)$').firstMatch(text);
  if (inBrackets != null) {
    final potency = Potency.tryParse(inBrackets[2]!.trim());
    if (potency != null) {
      return Ingredient(name: inBrackets[1]!, potency: potency);
    }
  }
  if (bracketed) return Ingredient(name: text);
  final words = text.split(' ');
  if (words.length > 1) {
    final potency = Potency.tryParse(words.last);
    if (potency != null) {
      return Ingredient(
        name: words.sublist(0, words.length - 1).join(' '),
        potency: potency,
      );
    }
  }
  return Ingredient(name: text);
}

String _number(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : '$value';

String _kindLabel(ProductKind kind) => switch (kind) {
  ProductKind.single => 'Single',
  ProductKind.combination => 'Combination',
  ProductKind.other => 'Other',
};

ProductKind? _kindFromLabel(String? text) => switch (compactKey(text ?? '')) {
  'single' || 'remedy' => ProductKind.single,
  'combination' || 'combo' => ProductKind.combination,
  'other' || 'supplement' => ProductKind.other,
  _ => null,
};

/// "Needed", "Yes" or "To Buy" (and, from older exports, "Ordered") put a
/// product on the list.
ReorderState _reorderFromLabel(String? text) =>
    switch (compactKey(text ?? '')) {
      'needed' || 'yes' || 'tobuy' || 'ordered' => ReorderState.needed,
      _ => ReorderState.none,
    };

/// The field separator of a spreadsheet file: a comma, or the semicolon
/// that Excel writes where a comma is the decimal mark, or a tab. Decided
/// by the header line, counting only separators outside quotes.
String csvDelimiterOf(String text) {
  final newline = text.indexOf('\n');
  final header = newline < 0 ? text : text.substring(0, newline);
  final counts = {',': 0, ';': 0, '\t': 0};
  var quoted = false;
  for (final char in header.split('')) {
    if (char == '"') quoted = !quoted;
    if (!quoted && counts.containsKey(char)) counts[char] = counts[char]! + 1;
  }
  final best = counts.entries.reduce((a, b) => b.value > a.value ? b : a);
  return best.value == 0 ? ',' : best.key;
}
