import 'package:flutter/services.dart';

/// Reads the text in a photo on the device, using Apple's Vision framework
/// (`ios/Runner/TextRecognitionChannel.swift`). The photo never leaves the
/// phone.
abstract interface class TextRecognizer {
  /// The recognised text, one line per line found, or null when nothing
  /// could be read.
  Future<String?> recognize(String imagePath);
}

class VisionTextRecognizer implements TextRecognizer {
  static const _channel = MethodChannel('com.xaleth.aurum/text');

  @override
  Future<String?> recognize(String imagePath) async {
    try {
      final text = await _channel.invokeMethod<String>('recognize', {
        'path': imagePath,
      });
      return text == null || text.trim().isEmpty ? null : text;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
