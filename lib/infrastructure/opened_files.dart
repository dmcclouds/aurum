import 'dart:async';

import 'package:flutter/services.dart';

/// Aurum files ("Fever.aurum") the user opened in Aurum from Messages,
/// Mail, Files or AirDrop (`ios/Runner/OpenedFilesChannel.swift`).
abstract interface class OpenedFiles {
  /// Fires when a file is waiting: [take] it.
  Stream<void> get opened;

  /// The text of the next file waiting, or null. One that launched Aurum
  /// waits here until asked.
  Future<String?> take();
}

class AppleOpenedFiles implements OpenedFiles {
  const AppleOpenedFiles();

  static const _channel = MethodChannel('com.xaleth.aurum/files');
  // Lives as long as the app: the system can hand Aurum a file any time.
  // ignore: close_sinks
  static StreamController<void>? _events;

  @override
  Stream<void> get opened {
    // ignore: close_sinks, the one above.
    final events = _events ??= StreamController<void>.broadcast();
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'opened') events.add(null);
    });
    return events.stream;
  }

  @override
  Future<String?> take() async {
    try {
      return await _channel.invokeMethod<String>('take');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
