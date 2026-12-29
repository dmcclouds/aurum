import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../domain/guide.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_share.dart';

/// Sends protocols and guides as one Aurum file through the share sheet.
/// A provider, so tests see what would be sent.
final shareItemsProvider = Provider<Future<void> Function(SharedItems)>(
  (ref) => shareItems,
);

/// Sends [items] as an Aurum file ("Fever.aurum", "Cough.aurum") through
/// the share sheet: Messages, Mail, AirDrop. Opening it on an iPhone with
/// Aurum opens Aurum's import.
Future<void> shareItems(SharedItems items) async {
  final (:protocols, :guides) = items;
  // Written at once: this runs from a tap and the file is small.
  final directory = Directory.systemTemp.createTempSync('aurum-share');
  final file = File(
    '${directory.path}/${sharedFileName(protocols, guides: guides)}',
  )..writeAsStringSync(encodeShared(protocols: protocols, guides: guides));
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'application/x-aurum-protocols')],
      subject: switch ((protocols.length, guides.length)) {
        (_, 1) => 'Guide for ${guides.single.title}',
        (1, 0) => 'Protocol for ${protocols.single.condition}',
        (_, 0) => 'Protocols',
        _ => 'Guides',
      },
    ),
  );
}

/// Sends [protocols] alone.
Future<void> shareProtocols(List<Protocol> protocols) =>
    shareItems((protocols: protocols, guides: const []));

/// Sends [guide], with the protocols of each condition it opens and the
/// guides it goes to (from [allGuides]).
Future<void> shareGuide(
  Guide guide,
  List<Protocol> allProtocols, {
  List<Guide> allGuides = const [],
}) => shareItems(
  sharedSelection(
    protocols: const [],
    guides: [guide],
    all: allProtocols,
    allGuides: allGuides,
  ),
);
