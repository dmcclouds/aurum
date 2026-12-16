import 'package:flutter/services.dart';

/// Compares the meaning of text on the device, using Apple's NaturalLanguage
/// sentence embeddings (`ios/Runner/MeaningChannel.swift`). Nothing leaves
/// the phone.
abstract interface class MeaningRanker {
  /// How far each of [texts] is in meaning from [query]: 0 the same, 2 the
  /// opposite. Null where the device cannot tell (no model for the
  /// language, or not iOS).
  Future<List<double>?> distances(String query, List<String> texts);
}

class AppleMeaningRanker implements MeaningRanker {
  const AppleMeaningRanker();

  static const _channel = MethodChannel('com.xaleth.aurum/meaning');

  @override
  Future<List<double>?> distances(String query, List<String> texts) async {
    if (texts.isEmpty) return const [];
    try {
      final result = await _channel.invokeListMethod<double>('distances', {
        'query': query,
        'texts': texts,
      });
      return result == null || result.length != texts.length ? null : result;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
