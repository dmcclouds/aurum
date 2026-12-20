import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../data/inventory_repository.dart';
import '../domain/backup.dart';
import 'sharing.dart';

/// Settings a backup keeps: the user's choices. Sync and sharing state,
/// tips seen and which places are open belong to the device, not the data.
/// Each is checked against its constant in backup_service_test.dart.
const backupSettings = <String>[
  'display.appearance',
  'protocols.on',
  'cases.asList',
  'entry.defaults',
  'protocols.importNames',
  'ui.grouped',
  'ui.newestFirst',
];

/// Makes and restores a backup: everything in Aurum in one ZIP.
class BackupService {
  BackupService(this._repo);

  final InventoryRepository _repo;

  /// Everything now, as a [Backup].
  Future<Backup> current() async => Backup(
    created: _repo.now().toUtc(),
    records: {
      for (final type in RecordType.content)
        type.name: [
          for (final (id, payload) in await _repo.payloads(type))
            BackupRecord(id, payload),
        ],
    },
    settings: {
      for (final key in backupSettings) key: ?await _repo.setting(key),
    },
  );

  /// The backup file's bytes: a ZIP holding [backupDataFile].
  Uint8List encode(Backup backup) {
    final data = utf8.encode(jsonEncode(backup.toJson()));
    final archive = Archive()..add(ArchiveFile.bytes(backupDataFile, data));
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  /// Reads a backup file's bytes; throws [BackupUnreadable] or
  /// [BackupTooNew].
  Backup decode(List<int> bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } on Object {
      throw const BackupUnreadable();
    }
    final file = archive.findFile(backupDataFile);
    if (file == null) throw const BackupUnreadable();
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(file.content));
    } on FormatException {
      throw const BackupUnreadable();
    }
    return Backup.fromJson(json);
  }

  /// Replaces everything with [backup]: records here, in iCloud and on the
  /// other devices, and the settings it keeps. Not held back by the free
  /// limits: it is the user's own data coming back.
  /// Only in the user's own inventory: a member restoring would delete
  /// the owner's records ([OwnInventoryOnly]).
  Future<void> restore(Backup backup) async {
    await requireOwnInventory(_repo);
    await _repo.replaceAll({
      for (final type in RecordType.content)
        type: [
          for (final r in backup.records[type.name] ?? const <BackupRecord>[])
            (r.id, r.payload),
        ],
    });
    for (final key in backupSettings) {
      await _repo.setSetting(key, backup.settings[key]);
    }
  }
}
