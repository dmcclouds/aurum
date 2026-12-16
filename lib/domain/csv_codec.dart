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
  'Maker',
  'Form',
  'Size',
  'Size unit',
  'Pellet size',
  'Quantity',
  'Location',
  'Slot',
  'Barcode',
  'Tags',
  'To Buy',
  'Notes',
];

const _headerAliases = <String, List<String>>{
  'Type': ['type', 'kind'],
  'Name': ['name', 'remedy', 'product', 'brand'],
  'Potency': ['potency', 'strength c', 'dilution'],
  'Ingredients': ['ingredients', 'components'],
  'Strength': ['strength', 'dose'],
  'Maker': ['maker', 'manufacturer', 'brand name', 'company'],
  'Form': ['form', 'dosage form'],
  'Size': ['size', 'amount'],
  'Size unit': ['size unit', 'unit', 'units'],
  'Pellet size': ['pellet size', 'pellet'],
  'Quantity': ['quantity', 'qty', 'count', 'how many', 'on hand'],
  'Location': ['location', 'place', 'where', 'shelf'],
  'Slot': ['slot', 'position'],
  'Barcode': ['barcode', 'upc', 'ean'],
  'Tags': ['tags', 'tag', 'category'],
  'To Buy': ['to buy', 'tobuy', 'reorder', 'shopping'],
  'Notes': ['notes', 'note', 'comments'],
};

/// Writes products as a spreadsheet, one row per place a product is in
/// (one row with a quantity of 0 for a product that is out). Lists
/// (ingredients, tags) are joined with "; " and locations with " > ".
String exportProductsCsv(List<Product> products, LocationTree locations) {
  List<Object?> row(Product p, Stock? at) => [
    _kindLabel(p.kind),
    p.name,
    p.potency?.label ?? '',
    p.ingredients.map((i) => i.label).join('; '),
    p.strength ?? '',
    p.maker ?? '',
    p.form ?? '',
    p.sizeLabel == null ? '' : _number(p.sizeAmount!),
    p.sizeUnit ?? '',
    p.pelletSize ?? '',
    at?.count ?? 0,
    locations.pathTo(at?.locationId ?? '').map((l) => l.name).join(' > '),
    at?.slot?.toString() ?? '',
    p.barcode ?? '',
    p.tags.join('; '),
    p.reorder == ReorderState.needed ? 'Needed' : '',
    p.notes ?? '',
  ];
  final rows = <List<Object?>>[
    csvColumns,
    for (final p in products)
      if (p.places.isEmpty)
        row(p, null)
      else
        for (final at in p.places) row(p, at),
  ];
  return const ListToCsvConverter().convert(rows);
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

/// The result of reading a spreadsheet: rows that make products, and rows
/// skipped with the reason, so nothing is dropped silently.
class CsvImportResult {
  CsvImportResult(this.rows, this.skipped);

  final List<ImportedRow> rows;
  final List<String> skipped;
}

/// Reads a spreadsheet exported by Aurum or written by hand. Only a Name
/// column is required; every other column is optional and recognised by its
/// usual names ("Manufacturer" for Maker, "Qty" for Quantity).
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

  final rows = <ImportedRow>[];
  final skipped = <String>[];
  for (var i = 1; i < table.length; i++) {
    final cells = table[i];
    String? cell(String column) {
      final index = columnIndex[column];
      if (index == null || index >= cells.length) return null;
      final text = tidy('${cells[index]}');
      return text.isEmpty ? null : text;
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
        .map(_ingredientFromText)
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
        locationPath: (cell('Location') ?? '')
            .split(RegExp(r'\s*(?:>|›|/)\s*'))
            .map(tidy)
            .where((part) => part.isNotEmpty)
            .toList(),
        fields: {
          'kind': kind.name,
          'name': name,
          'potency': kind == ProductKind.single ? potency?.label : null,
          'ingredients': kind == ProductKind.combination
              ? ingredients.map((i) => i.toJson()).toList()
              : const [],
          'strength': cell('Strength'),
          'maker': cell('Maker'),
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
          'notes': cell('Notes'),
        },
      ),
    );
  }
  return CsvImportResult(rows, skipped);
}

Ingredient _ingredientFromText(String text) {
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
