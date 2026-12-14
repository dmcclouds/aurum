import 'package:flutter/services.dart';

/// Reads the text in a photo on the device, using Apple's Vision framework
/// (`ios/Runner/TextRecognitionChannel.swift`). The photo never leaves the
/// phone.
abstract interface class TextRecognizer {
  /// The recognised text, one line per line found, or null when nothing
  /// could be read. [region], as fractions of the upright photo from its
  /// top left, limits reading to the frame the user lined the label up in.
  Future<String?> recognize(String imagePath, {Rect? region});
}

class VisionTextRecognizer implements TextRecognizer {
  static const _channel = MethodChannel('com.xaleth.aurum/text');

  @override
  Future<String?> recognize(String imagePath, {Rect? region}) async {
    try {
      final text = await _channel.invokeMethod<String>('recognize', {
        'path': imagePath,
        if (region != null)
          'region': [region.left, region.top, region.width, region.height],
      });
      return text == null || text.trim().isEmpty ? null : text;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
