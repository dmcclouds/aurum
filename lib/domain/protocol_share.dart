import 'dart:convert';

import 'guide.dart';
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
    encodeShared(protocols: protocols);

/// [protocols] and [guides] as one file to send, as
/// [encodeSharedProtocols]. A guide goes with the protocols it opens (pass
/// them in [protocols]) so it never leads to nothing on the other phone.
/// An older version reads the protocols and passes over the guides.
String encodeShared({
  List<Protocol> protocols = const [],
  List<Guide> guides = const [],
}) {
  Map<String, Object?> bare(Map<String, Object?> json) => json
    ..remove('id')
    ..remove('tags')
    ..remove('favorite')
    ..remove('createdAt')
    ..remove('updatedAt');
  final refs = {for (final (i, p) in protocols.indexed) p.id: '$i'};
  final guideRefs = {for (final (i, g) in guides.indexed) g.id: 'g$i'};
  return const JsonEncoder.withIndent(' ').convert({
    'kind': _kind,
    'version': _version,
    // Each protocol is numbered, so a guide's endings can say which they
    // open without the sender's ids; the other phone gives each a new id.
    'protocols': [
      for (final (i, p) in protocols.indexed)
        {...bare(p.toJson()), 'ref': '$i'},
    ],
    // Guides too, so one can say which of the others it goes to.
    if (guides.isNotEmpty)
      'guides': [
        for (final (i, g) in guides.indexed)
          {
            ...bare(
              g
                  .withProtocolIds(refs, keepOthers: false)
                  .withGuideIds(guideRefs)
                  .toJson(),
            ),
            'ref': 'g$i',
          },
      ],
  });
}

/// What a shared file holds: its protocols and guides.
typedef SharedItems = ({List<Protocol> protocols, List<Guide> guides});

/// The protocols and guides in a file someone sent, as
/// [decodeSharedProtocols]; null when it is not an Aurum file.
SharedItems? decodeShared(
  String text, {
  required String Function() newId,
  required DateTime now,
}) {
  final refs = <String, String>{};
  final protocols = decodeSharedProtocols(
    text,
    newId: newId,
    now: now,
    refs: refs,
  );
  if (protocols == null) return null;
  final json = jsonDecode(text) as Map<String, Object?>;
  final stamp = now.toUtc().toIso8601String();
  final guides = <Guide>[];
  // Each guide's id in the file → its new one, for the links between them.
  final guideIds = <String, String>{};
  final list = json['guides'];
  if (list is List) {
    for (final item in list) {
      if (item is! Map<String, Object?>) continue;
      try {
        final fresh = newId();
        if (item['ref'] case final String ref) guideIds[ref] = fresh;
        final g = Guide.fromJson({
          ...item,
          'id': fresh,
          'tags': const <String>[],
          'favorite': false,
          'createdAt': stamp,
          'updatedAt': stamp,
        });
        // Its endings open the protocols by their new ids.
        if (g.title.isNotEmpty) guides.add(g.withProtocolIds(refs));
      } on Object {
        continue;
      }
    }
  }
  return (
    protocols: protocols,
    guides: [for (final g in guides) g.withGuideIds(guideIds)],
  );
}

/// The protocols in a file someone sent, each with a new id from [newId]
/// and dated [now], or null when it is not an Aurum protocols file.
///
/// Lenient as [Protocol.fromJson] is: a newer version's file still reads,
/// without what this version does not know.
///
/// [refs] gets each protocol's id in the file and the new one it was given.
List<Protocol>? decodeSharedProtocols(
  String text, {
  required String Function() newId,
  required DateTime now,
  Map<String, String>? refs,
}) {
  Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    return null;
  }
  if (json is! Map<String, Object?> || json['kind'] != _kind) return null;
  final list = json['protocols'] ?? const <Object?>[];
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
      if (p.conditions.isNotEmpty) {
        protocols.add(p);
        if (item['ref'] case final String ref) refs?[ref] = p.id;
      }
    } on Object {
      // One protocol that does not read is left out; the rest still come.
      continue;
    }
  }
  return protocols;
}

/// A file name for [protocols]: the condition of one ("Fever.aurum"), else
/// "Protocols.aurum". With [guides], the title of one ("Cough.aurum"), else
/// "Guides.aurum".
String sharedFileName(
  List<Protocol> protocols, {
  List<Guide> guides = const [],
}) {
  final conditions = {for (final p in protocols) p.condition};
  final name = guides.isNotEmpty
      ? (guides.length == 1 ? guides.single.title : 'Guides')
      : conditions.length == 1
      ? conditions.single
      : 'Protocols';
  final safe = name.replaceAll(RegExp(r'[^\w\- ]+'), '').trim();
  return '${safe.isEmpty ? 'Protocols' : safe}.$sharedFileExtension';
}

/// What to send for a choice of [protocols] and [guides]: each guide
/// brings, from [all], the protocols it opens (those chosen, and all of
/// each condition it opens whole), so it
/// leads somewhere on the other phone too. Each protocol once.
SharedItems sharedSelection({
  required List<Protocol> protocols,
  required List<Guide> guides,
  required List<Protocol> all,
  List<Guide> allGuides = const [],
}) {
  // The guides they go to, and the ones those go to: a guide arrives with
  // every guide it can lead to.
  final byId = {for (final g in allGuides) g.id: g};
  final ids = {for (final g in guides) g.id};
  guides = [...guides];
  for (var i = 0; i < guides.length; i++) {
    for (final id in guides[i].linkedGuideIds) {
      final linked = byId[id];
      if (linked != null && ids.add(id)) guides.add(linked);
    }
  }
  final linked = {
    for (final g in guides)
      for (final c in g.linkedConditions) c.toLowerCase(),
  };
  final chosen = {
    for (final p in protocols) p.id,
    for (final g in guides) ...g.linkedProtocolIds,
  };
  return (
    protocols: [
      for (final p in all)
        if (chosen.contains(p.id) ||
            p.conditions.any((c) => linked.contains(c.toLowerCase())))
          p,
    ],
    guides: guides,
  );
}
