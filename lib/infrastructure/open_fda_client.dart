import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/combination_directory.dart';
import '../domain/ndc_lookup.dart';
import '../domain/product_draft.dart';

/// Looks a barcode up in the FDA's public drug directory (openFDA).
///
/// Sends only the package code read from the barcode, with no account,
/// device or user information. Many homeopathic products are listed; many
/// are not, and some have no drug barcode at all, so a miss is normal and
/// the caller falls back to the label photo or typing.
class OpenFdaClient {
  OpenFdaClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const _timeout = Duration(seconds: 8);

  /// A draft for [barcode], or null when openFDA has no match or cannot be
  /// reached.
  Future<ProductDraft?> lookUp(String barcode) async {
    final digits = ndcDigitsFromBarcode(barcode);
    final candidates = [
      if (digits != null) ...packageNdcCandidates(digits),
    ];
    for (final ndc in candidates) {
      if (await _draft(barcode, ndc) case final draft?) return draft;
    }
    // Many makers' barcodes are store codes that hold no NDC (Boiron's
    // single remedies, Newton's bottles). The FDA records some of those
    // with the label: their package codes are tried next.
    for (final ndc in await _packagesWithUpc(barcode)) {
      if (candidates.contains(ndc)) continue;
      if (await _draft(barcode, ndc) case final draft?) return draft;
    }
    // A combination Aurum knows, by its product code, when the package
    // number on the barcode is one the FDA does not list (Boiron's
    // ColdCalm). Only the known list is matched this way, so a wrong split
    // of the digits never finds some other product.
    for (final ndc in candidates) {
      final known = knownCombinationWithNdc(ndc);
      if (known == null) continue;
      final product = known.ndcs.firstWhere((n) => ndc.startsWith('$n-'));
      final result = await _search(product, field: 'product_ndc');
      if (result != null) {
        if (draftFromOpenFdaResult(result, barcode: barcode, packageNdc: ndc)
            case final draft?) {
          return draft;
        }
      }
      // Offline: the formula as Aurum has it.
      return known.draft.copyWith(
        barcode: () => barcode,
        source: DraftSource.openFda,
      );
    }
    return null;
  }

  Future<ProductDraft?> _draft(String barcode, String packageNdc) async {
    final result = await _search(packageNdc);
    if (result == null) return null;
    return draftFromOpenFdaResult(
      result,
      barcode: barcode,
      packageNdc: packageNdc,
    );
  }

  /// The package codes of the label the FDA lists with [barcode] as its
  /// UPC, at most three. Empty when none is, or openFDA cannot be reached.
  Future<List<String>> _packagesWithUpc(String barcode) async {
    final upc = upcForFdaSearch(barcode);
    if (upc == null) return const [];
    final uri = Uri.https('api.fda.gov', '/drug/label.json', {
      'search': 'openfda.upc:"$upc"',
      'limit': '1',
    });
    try {
      final response = await _client.get(uri).timeout(_timeout);
      if (response.statusCode != 200) return const [];
      final body = jsonDecode(response.body);
      final results = body is Map ? body['results'] : null;
      if (results is! List || results.isEmpty || results.first is! Map) {
        return const [];
      }
      final openFda = (results.first as Map)['openfda'];
      final packages = openFda is Map ? openFda['package_ndc'] : null;
      if (packages is! List) return const [];
      return packages.whereType<String>().take(3).toList();
    } on Object {
      return const [];
    }
  }

  /// The directory entry with [ndc] in [field]: a package code, or with
  /// `product_ndc` a product code.
  Future<Map<String, Object?>?> _search(
    String ndc, {
    String field = 'packaging.package_ndc',
  }) async {
    final uri = Uri.https('api.fda.gov', '/drug/ndc.json', {
      'search': '$field:"$ndc"',
      'limit': '1',
    });
    try {
      final response = await _client.get(uri).timeout(_timeout);
      if (response.statusCode != 200) return null;
      final body = jsonDecode(response.body);
      if (body is! Map) return null;
      final results = body['results'];
      if (results is! List || results.isEmpty || results.first is! Map) {
        return null;
      }
      return (results.first as Map).cast<String, Object?>();
    } on Object {
      // Offline, timed out or malformed: treated as "not found" so capture
      // moves straight on to the next method.
      return null;
    }
  }

  void close() => _client.close();
}
