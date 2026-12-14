import 'package:collection/collection.dart';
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
  'Level',
  'Location',
  'Slot',
  'Lot',
  'Expires',
  'Opened',
  'Price',
  'Vendor',
  'Vendor link',
  'Barcode',
  'Tags',
  'Reorder',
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
  'Level': ['level', 'stock', 'status'],
  'Location': ['location', 'place', 'where', 'shelf'],
  'Slot': ['slot', 'position'],
  'Lot': ['lot', 'batch'],
  'Expires': ['expires', 'expiry', 'expiration', 'exp'],
  'Opened': ['opened', 'opened on'],
  'Price': ['price', 'cost'],
  'Vendor': ['vendor', 'supplier', 'store', 'shop'],
  'Vendor link': ['vendor link', 'link', 'url'],
  'Barcode': ['barcode', 'upc', 'ean'],
  'Tags': ['tags', 'tag', 'category'],
  'Reorder': ['reorder'],
  'Notes': ['notes', 'note', 'comments'],
};

/// Writes products as a spreadsheet, one row per product. Lists (ingredients,
/// tags) are joined with "; " and locations with " > ".
String exportProductsCsv(List<Product> products, LocationTree locations) {
  final rows = <List<Object?>>[
    csvColumns,
    for (final p in products)
      [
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
        p.quantity,
        p.level == null ? '' : _levelLabel(p.level!),
        locations.pathTo(p.locationId ?? '').map((l) => l.name).join(' > '),
        p.slot?.toString() ?? '',
        p.lot ?? '',
        p.expiresOn?.toIso() ?? '',
        p.openedOn?.toIso() ?? '',
        p.price == null ? '' : p.price!.toStringAsFixed(2),
        p.vendor ?? '',
        p.vendorUrl ?? '',
        p.barcode ?? '',
        p.tags.join('; '),
        _reorderLabel(p.reorder),
        p.notes ?? '',
      ],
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
/// usual names ("Manufacturer" for Maker, "Expiry" for Expires).
CsvImportResult parseProductsCsv(String csvText) {
  final table = const CsvToListConverter(
    shouldParseNumbers: false,
    eol: '\n',
  ).convert(csvText.replaceAll('\r\n', '\n').replaceAll('\r', '\n'));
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
          'level': _levelFromLabel(cell('Level'))?.name,
          'slot': int.tryParse(cell('Slot') ?? ''),
          'lot': cell('Lot'),
          'expiresOn': CalendarDate.tryParse(cell('Expires'))?.toIso(),
          'openedOn': CalendarDate.tryParse(cell('Opened'))?.toIso(),
          'price': double.tryParse(
            (cell('Price') ?? '').replaceAll(RegExp(r'[^0-9.]'), ''),
          ),
          'vendor': cell('Vendor'),
          'vendorUrl': cell('Vendor link'),
          'barcode': cell('Barcode')?.replaceAll(RegExp(r'\D'), ''),
          'tags': (cell('Tags') ?? '')
              .split(';')
              .map(tidy)
              .where((t) => t.isNotEmpty)
              .toList(),
          'reorder':
              (_reorderFromLabel(cell('Reorder')) ?? ReorderState.none).name,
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

String _levelLabel(StockLevel level) => switch (level) {
  StockLevel.full => 'Full',
  StockLevel.half => 'Half',
  StockLevel.low => 'Low',
  StockLevel.empty => 'Empty',
};

StockLevel? _levelFromLabel(String? text) =>
    StockLevel.values.firstWhereOrNull((l) => l.name == compactKey(text ?? ''));

String _reorderLabel(ReorderState state) => switch (state) {
  ReorderState.none => '',
  ReorderState.needed => 'Needed',
  ReorderState.ordered => 'Ordered',
};

ReorderState? _reorderFromLabel(String? text) => ReorderState.values
    .firstWhereOrNull((s) => s.name == compactKey(text ?? ''));
