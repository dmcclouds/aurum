import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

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
    if (digits == null) return null;
    for (final ndc in packageNdcCandidates(digits)) {
      final result = await _search(ndc);
      if (result != null) {
        return draftFromOpenFdaResult(
          result,
          barcode: barcode,
          packageNdc: ndc,
        );
      }
    }
    return null;
  }

  Future<Map<String, Object?>?> _search(String packageNdc) async {
    final uri = Uri.https('api.fda.gov', '/drug/ndc.json', {
      'search': 'packaging.package_ndc:"$packageNdc"',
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
