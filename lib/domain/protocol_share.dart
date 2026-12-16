import 'dart:convert';

import 'protocol.dart';

/// The extension of a file of protocols one person sends another
/// ("Fever.aurum"). Opening one on an iPhone with Aurum opens Aurum's
/// import, where the person sees each protocol and chooses.
const sharedFileExtension = 'aurum';

/// What marks the file as Aurum's, and the format's version.
const _kind = 'aurum.protocols';
const _version = 1;

/// [protocols] as a file to send: what each says, without what is the
/// sender's own (tags, favorites) or their record ids and dates.
String encodeSharedProtocols(List<Protocol> protocols) =>
    const JsonEncoder.withIndent(' ').convert({
      'kind': _kind,
      'version': _version,
      'protocols': [
        for (final p in protocols)
          {
            ...p.toJson()
              ..remove('id')
              ..remove('tags')
              ..remove('favorite')
              ..remove('createdAt')
              ..remove('updatedAt'),
          },
      ],
    });

/// The protocols in a file someone sent, each with a new id from [newId]
/// and dated [now], or null when it is not an Aurum protocols file.
///
/// Lenient as [Protocol.fromJson] is: a newer version's file still reads,
/// without what this version does not know.
List<Protocol>? decodeSharedProtocols(
  String text, {
  required String Function() newId,
  required DateTime now,
}) {
  Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    return null;
  }
  if (json is! Map<String, Object?> || json['kind'] != _kind) return null;
  final list = json['protocols'];
  if (list is! List) return null;
  final stamp = now.toUtc().toIso8601String();
  final protocols = <Protocol>[];
  for (final item in list) {
    if (item is! Map<String, Object?>) continue;
    try {
      final p = Protocol.fromJson({
        ...item,
        'id': newId(),
        'tags': const <String>[],
        'favorite': false,
        'createdAt': stamp,
        'updatedAt': stamp,
      });
      if (p.conditions.isNotEmpty) protocols.add(p);
    } on Object {
      // One protocol that does not read is left out; the rest still come.
      continue;
    }
  }
  return protocols;
}

/// A file name for [protocols]: the condition of one ("Fever.aurum"), else
/// "Protocols.aurum".
String sharedFileName(List<Protocol> protocols) {
  final conditions = {for (final p in protocols) p.condition};
  final name = conditions.length == 1 ? conditions.single : 'Protocols';
  final safe = name.replaceAll(RegExp(r'[^\w\- ]+'), '').trim();
  return '${safe.isEmpty ? 'Protocols' : safe}.$sharedFileExtension';
}
