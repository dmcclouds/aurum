import 'package:collection/collection.dart';

import 'combination_directory.dart';
import 'fda_names.dart';
import 'potency.dart';
import 'product.dart';
import 'product_draft.dart';
import 'remedy_catalog.dart';
import 'text_normalize.dart';

/// The 10-digit NDC inside a US drug barcode, or null when [barcode] is not
/// one.
///
/// A UPC-A drug barcode is "3", the 10 NDC digits, then a check digit. An
/// EAN-13 is the same code with a leading 0.
String? ndcDigitsFromBarcode(String barcode) {
  var digits = barcode.replaceAll(RegExp(r'\D'), '');
  if (digits.length == 13 && digits.startsWith('0')) {
    digits = digits.substring(1);
  }
  if (digits.length != 12 || !digits.startsWith('3')) return null;
  return digits.substring(1, 11);
}

/// [barcode] as the FDA writes UPCs: 13 digits, a UPC-A with a leading 0.
/// Null when it is not a UPC-A or EAN-13.
String? upcForFdaSearch(String barcode) {
  final digits = barcode.replaceAll(RegExp(r'\D'), '');
  return switch (digits.length) {
    12 => '0$digits',
    13 => digits,
    _ => null,
  };
}

/// Makers whose US barcodes start with another company number than the
/// labeler code they list with the FDA, though the product and package
/// digits after it match: Boiron's SinusCalm is barcode 3 0696 9338 04 9 and
/// NDC 0220-9338-04. Barcode number -> FDA labeler code.
const _barcodeLabelers = {'0696': '0220'};

/// The ways ten NDC digits can be split (4-4-2, 5-3-2, 5-4-1). The barcode
/// does not say which one the labeler uses, so each is tried; then a
/// maker's FDA code for a barcode company number in [_barcodeLabelers].
List<String> packageNdcCandidates(String tenDigits) {
  if (tenDigits.length != 10) return const [];
  final d = tenDigits;
  final labeler = _barcodeLabelers[d.substring(0, 4)];
  return [
    '${d.substring(0, 4)}-${d.substring(4, 8)}-${d.substring(8)}',
    '${d.substring(0, 5)}-${d.substring(5, 8)}-${d.substring(8)}',
    '${d.substring(0, 5)}-${d.substring(5, 9)}-${d.substring(9)}',
    if (labeler != null) '$labeler-${d.substring(4, 8)}-${d.substring(8)}',
  ];
}

/// Reads one openFDA NDC result into a draft.
///
/// Strengths arrive in UCUM homeopathic units: "30 [hp_C]/1" is 30C,
/// "6 [hp_X]/1" is 6X, "1 [hp_Q]/1" is LM1. "[hp_M]" is read as the M
/// shorthand (1M = 1000C), which is how such labels are almost always meant;
/// the user confirms every field before saving.
ProductDraft? draftFromOpenFdaResult(
  Map<String, Object?> result, {
  required String barcode,
  required String packageNdc,
  Iterable<String> makers = knownMakers,
}) {
  final ingredients = [
    for (final raw in (result['active_ingredients'] as List<Object?>? ?? []))
      if (raw is Map) raw.cast<String, Object?>(),
  ];
  final parsed = [
    for (final ingredient in ingredients)
      Ingredient(
        name: _remedyName(ingredient['name'] as String? ?? ''),
        potency: potencyFromFdaStrength(ingredient['strength'] as String?),
      ),
  ].where((ingredient) => ingredient.name.isNotEmpty).toList();

  final brand = tidy(result['brand_name'] as String? ?? '');
  final labeler = result['labeler_name'] as String?;
  final maker = _maker(labeler, makers);
  final form = formFromFdaDosage(result['dosage_form'] as String?);
  final packaging = (result['packaging'] as List<Object?>? ?? [])
      .whereType<Map<Object?, Object?>>()
      .map((p) => p.cast<String, Object?>())
      .firstWhereOrNull((p) => p['package_ndc'] == packageNdc);
  final (amount, unit) = _size(packaging?['description'] as String?);

  if (parsed.isEmpty && brand.isEmpty) return null;

  // A combination Aurum has checked against its label: that formula, as
  // printed, not the FDA's structured list, which can drop a second
  // potency of a remedy or carry a typing error.
  final known = knownCombinationWithNdc(result['product_ndc'] as String? ?? '');
  if (known != null) {
    return ProductDraft(
      kind: ProductKind.combination,
      name: known.name,
      ingredients: known.parsedIngredients,
      maker: known.maker,
      form: form ?? known.form,
      sizeAmount: amount,
      sizeUnit: unit,
      barcode: barcode,
      source: DraftSource.openFda,
    );
  }

  if (parsed.length >= 2) {
    return ProductDraft(
      kind: ProductKind.combination,
      name: _titleCase(brand),
      ingredients: parsed,
      maker: maker,
      form: form,
      sizeAmount: amount,
      sizeUnit: unit,
      barcode: barcode,
      source: DraftSource.openFda,
    );
  }
  final single = parsed.firstOrNull;
  return ProductDraft(
    kind: ProductKind.single,
    name: single?.name ?? _remedyName(brand),
    potency: single?.potency,
    maker: maker,
    form: form,
    sizeAmount: amount,
    sizeUnit: unit,
    barcode: barcode,
    source: DraftSource.openFda,
  );
}

/// "30 [hp_C]/1" to 30C; null when the strength is not a homeopathic one.
Potency? potencyFromFdaStrength(String? strength) {
  if (strength == null) return null;
  final match = RegExp(
    // [kp_C] is Korsakovian, as Boiron lists 200CK.
    r'(\d+(?:\.\d+)?)\s*\[(hp_(?:X|C|M|Q|K)|kp_C)\]',
    caseSensitive: false,
  ).firstMatch(strength);
  if (match == null) return null;
  final value = double.parse(match.group(1)!).round();
  if (value <= 0) return null;
  return switch (match.group(2)!.toUpperCase().replaceFirst('HP_', '')) {
    'KP_C' => Potency(PotencyScale.korsakovian, value),
    'X' => Potency(PotencyScale.decimal, value),
    'C' => Potency(PotencyScale.centesimal, value),
    'M' => Potency(PotencyScale.centesimal, value * 1000),
    'K' => Potency(PotencyScale.korsakovian, value),
    'Q' => Potency(PotencyScale.fiftyMillesimal, value),
    _ => null,
  };
}

/// Prefers the catalog's spelling ("ARNICA MONTANA" becomes
/// "Arnica montana"); otherwise sentence case.
String _remedyName(String raw) => remedyNameFromFda(raw);

String _titleCase(String raw) => raw
    .toLowerCase()
    .split(' ')
    .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
    .join(' ');

String? _maker(String? labeler, Iterable<String> makers) {
  if (labeler == null || labeler.trim().isEmpty) return null;
  final key = compactKey(labeler);
  final known = makers.firstWhereOrNull((m) {
    final makerKey = compactKey(m);
    return makerKey.length >= 3 && key.contains(makerKey);
  });
  return known ?? _titleCase(tidy(labeler));
}

/// Aurum's name for an FDA dosage form: "PELLET" → Pellets, "TABLET,
/// CHEWABLE" → Tablets, "SOLUTION/ DROPS" → Drops. A form Aurum's list does
/// not have keeps the FDA's word, written as Aurum writes forms: "SYRUP" →
/// Syrup, "LOZENGE" → Lozenges. Covers every form of the FDA's homeopathic
/// listings.
String? formFromFdaDosage(String? dosageForm) {
  if (dosageForm == null || dosageForm.trim().isEmpty) return null;
  final lower = dosageForm.toLowerCase();
  bool has(String word) => RegExp(r'\b' + word).hasMatch(lower);
  // Before Liquid: "CAPSULE, LIQUID FILLED" is a capsule.
  if (has('capsule')) return 'Capsules';
  if (has('pellet')) return 'Pellets';
  if (has('globule')) return 'Globules';
  if (has('granule')) return 'Granules';
  if (has('tablet')) return 'Tablets';
  if (has('spray')) return 'Spray';
  if (has('ointment')) return 'Ointment';
  if (has('cream')) return 'Cream';
  if (has('gel')) return 'Gel';
  if (has('drop')) return 'Drops';
  if (has('oil')) return 'Oil';
  if (has('powder')) return 'Powder';
  if (has('liquid') || has('solution')) return 'Liquid';
  if (has('suppositor')) return 'Suppositories';
  // The FDA's own word: the main term, before any ", detail" or "/ other".
  final main = lower.split(RegExp('[,/]')).first.trim();
  if (main.isEmpty) return null;
  const plural = {
    'lozenge': 'Lozenges',
    'patch': 'Patches',
    'insert': 'Inserts',
    'stick': 'Sticks',
    'bar': 'Bars',
  };
  return plural[main] ?? _titleCase(main);
}

/// "4 g in 1 TUBE", "80 PELLET in 1 TUBE", "30 mL in 1 BOTTLE, DROPPER".
(double?, String?) _size(String? description) {
  if (description == null) return (null, null);
  final first = description
      .split(RegExp(r'\bin\b', caseSensitive: false))
      .first;
  final match = RegExp(r'(\d+(?:\.\d+)?)\s*([A-Za-z]+)').firstMatch(first);
  if (match == null) return (null, null);
  final amount = double.tryParse(match.group(1)!);
  final unit = switch (match.group(2)!.toLowerCase()) {
    'g' => 'g',
    'ml' => 'ml',
    'oz' => 'oz',
    'pellet' ||
    'pellets' ||
    'tablet' ||
    'tablets' ||
    'globule' ||
    'globules' ||
    'capsule' ||
    'capsules' => 'count',
    _ => null,
  };
  return unit == null ? (null, null) : (amount, unit);
}
