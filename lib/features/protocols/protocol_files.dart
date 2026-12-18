import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_share.dart';
import '../../domain/protocol_text.dart';
import '../common/widgets.dart';
import '../guides/guide_widgets.dart';

/// Opens an Aurum file someone sent ([text], its JSON): a guide is added
/// whole, with the protocols it opens; protocols alone go to the import,
/// to tick which to keep.
Future<void> receiveAurumFile(
  BuildContext context,
  WidgetRef ref,
  String text,
) async {
  var n = 0;
  final stamp = DateTime.now().microsecondsSinceEpoch;
  final items = decodeShared(
    text,
    newId: () => 'shared-$stamp-${n++}',
    now: ref.read(clockProvider)().toUtc(),
  );
  if (items == null || (items.protocols.isEmpty && items.guides.isEmpty)) {
    showMessage(context, 'That file has nothing Aurum can read.');
    return;
  }
  if (!canAdd(context, ref)) return;
  if (items.guides.isNotEmpty) {
    await receiveGuides(context, ref, items.guides, protocols: items.protocols);
    return;
  }
  await context.push('/protocols-import', extra: items.protocols);
}

/// Whether anything can be added here; says why not when it cannot.
bool canAdd(BuildContext context, WidgetRef ref) {
  if (!ref.read(viewOnlyProvider)) return true;
  showMessage(context, 'This inventory is view only, so nothing can be added.');
  return false;
}

/// Reads protocols written as text; the caller shows any issues.
ProtocolTextRead readProtocolsFile(
  WidgetRef ref,
  String text, {
  bool numbersAreC = false,
}) {
  var n = 0;
  final stamp = DateTime.now().microsecondsSinceEpoch;
  return readProtocolText(
    text,
    newId: () => 'text-$stamp-${n++}',
    now: ref.read(clockProvider)().toUtc(),
    numbersAreC: numbersAreC,
  );
}

/// Writes [text] to a file named [name] and opens the share sheet for it.
Future<void> _shareText(String name, String text, String subject) async {
  final directory = Directory.systemTemp.createTempSync('aurum-text');
  final file = File('${directory.path}/$name');
  await file.writeAsString(text, encoding: utf8);
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'text/plain')],
      subject: subject,
    ),
  );
}

/// Every protocol as text, to read or change in any app and import again.
Future<void> exportProtocolsText(BuildContext context, WidgetRef ref) async {
  final protocols = await ref.read(repositoryProvider).protocols();
  if (!context.mounted) return;
  if (protocols.isEmpty) {
    showMessage(context, 'There are no protocols to export.');
    return;
  }
  protocols.sort((a, b) => _order(a).compareTo(_order(b)));
  final stamp = DateFormat('yyyy-MM-dd').format(DateTime.now());
  await _shareText(
    'Aurum protocols $stamp.$protocolTextExtension',
    writeProtocolText(protocols),
    'Aurum protocols',
  );
}

String _order(Protocol p) =>
    '${p.condition.toLowerCase()}\u0000${(p.source ?? '').toLowerCase()}';

/// The filled-in example, to start a file of protocols from.
Future<void> shareProtocolTemplate() => _shareText(
  'Aurum protocol template.$protocolTextExtension',
  protocolTextTemplate,
  'Aurum protocol template',
);
