import 'dart:io';

import 'package:share_plus/share_plus.dart';

import '../../domain/guide.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_share.dart';

/// Sends [protocols] as an Aurum file ("Fever.aurum") through the share
/// sheet: Messages, Mail, AirDrop. Opening it on an iPhone with Aurum
/// opens Aurum's import.
Future<void> shareProtocols(List<Protocol> protocols) async {
  // Written at once: this runs from a tap and the file is small.
  final directory = Directory.systemTemp.createTempSync('aurum-share');
  final file = File('${directory.path}/${sharedFileName(protocols)}')
    ..writeAsStringSync(encodeSharedProtocols(protocols));
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'application/x-aurum-protocols')],
      subject: protocols.length == 1
          ? 'Protocol for ${protocols.single.condition}'
          : 'Protocols',
    ),
  );
}

/// Sends [guide] as an Aurum file ("Cough.aurum"), with the protocols of
/// each condition it opens, so it leads somewhere on the other phone too.
Future<void> shareGuide(Guide guide, List<Protocol> allProtocols) async {
  final linked = {for (final c in guide.linkedConditions) c.toLowerCase()};
  final protocols = [
    for (final p in allProtocols)
      if (p.conditions.any((c) => linked.contains(c.toLowerCase()))) p,
  ];
  final directory = Directory.systemTemp.createTempSync('aurum-share');
  final file = File(
    '${directory.path}/${sharedFileName(protocols, guides: [guide])}',
  )..writeAsStringSync(encodeShared(protocols: protocols, guides: [guide]));
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'application/x-aurum-protocols')],
      subject: 'Guide for ${guide.title}',
    ),
  );
}
