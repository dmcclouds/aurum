import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import '../domain/backup.dart';

/// A file the user opened in Aurum: its extension ("aurum",
/// "aurumbackup") and its bytes.
class OpenedFile {
  const OpenedFile(this.extension, this.bytes);

  /// An Aurum file of protocols and guides, from its text.
  OpenedFile.text(String text) : this('aurum', utf8.encode(text));

  final String extension;
  final List<int> bytes;

  bool get isBackup => extension == backupExtension;

  String get text => utf8.decode(bytes, allowMalformed: true);
}

/// Aurum files ("Fever.aurum") and backups the user opened in Aurum from
/// Messages, Mail, Files or AirDrop (`ios/Runner/OpenedFilesChannel.swift`).
abstract interface class OpenedFiles {
  /// Fires when a file is waiting: [take] it.
  Stream<void> get opened;

  /// The next file waiting, or null. One that launched Aurum waits here
  /// until asked.
  Future<OpenedFile?> take();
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
  Future<OpenedFile?> take() async {
    try {
      final file = await _channel.invokeMapMethod<String, Object?>('take');
      if (file == null) return null;
      final extension = file['extension'];
      final data = file['data'];
      if (extension is! String || data is! Uint8List) return null;
      return OpenedFile(extension, data);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
