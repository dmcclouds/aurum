import 'package:meta/meta.dart';

/// A backup's file extension ("Aurum backup 2026-12-18.aurumbackup"): a
/// ZIP of its own type, so opening one never looks like protocols someone
/// sent (.aurum).
const backupExtension = 'aurumbackup';

/// The name of the backup's data inside the ZIP. Photos, if Aurum ever
/// keeps them, go beside it in folders of their own.
const backupDataFile = 'backup.json';

/// The backup format this version writes. A later version reads every
/// earlier one; this one refuses a newer one rather than half restore it.
const backupFormat = 1;

/// Everything in Aurum, as stored: each record's saved form, untouched, by
/// its kind ("product", "protocol"…), and the settings worth keeping.
/// Records go back exactly as they were, so a restore reads them as the
/// app reads its own: older records always work.
@immutable
class Backup {
  const Backup({
    required this.created,
    required this.records,
    required this.settings,
    this.format = backupFormat,
  });

  final int format;
  final DateTime created;

  /// Kind → its records, each as (id, saved form).
  final Map<String, List<BackupRecord>> records;
  final Map<String, String> settings;

  int count(String kind) => records[kind]?.length ?? 0;

  Map<String, Object?> toJson() => {
    'format': format,
    'created': created.toUtc().toIso8601String(),
    'records': {
      for (final e in records.entries)
        e.key: [for (final r in e.value) r.toJson()],
    },
    'settings': settings,
  };

  /// Reads a backup, or throws [BackupUnreadable] for anything that is not
  /// one, and [BackupTooNew] for one a later version made.
  static Backup fromJson(Object? json) {
    if (json is! Map) throw const BackupUnreadable();
    final format = json['format'];
    if (format is! int || format < 1) throw const BackupUnreadable();
    if (format > backupFormat) throw const BackupTooNew();
    final created = DateTime.tryParse('${json['created']}');
    final records = json['records'];
    if (created == null || records is! Map) throw const BackupUnreadable();
    final settings = json['settings'];
    return Backup(
      format: format,
      created: created,
      records: {
        for (final e in records.entries)
          if (e.value is List)
            '${e.key}': [
              for (final r in e.value as List) ?BackupRecord.fromJson(r),
            ],
      },
      settings: {
        if (settings is Map)
          for (final e in settings.entries)
            if (e.value is String) '${e.key}': e.value as String,
      },
    );
  }
}

/// One record as stored: its id and its saved form.
@immutable
class BackupRecord {
  const BackupRecord(this.id, this.payload);

  final String id;
  final Map<String, Object?> payload;

  Map<String, Object?> toJson() => {'id': id, 'payload': payload};

  static BackupRecord? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final payload = json['payload'];
    if (id is! String || payload is! Map) return null;
    return BackupRecord(id, payload.cast<String, Object?>());
  }
}

/// Not an Aurum backup, or a damaged one.
class BackupUnreadable implements Exception {
  const BackupUnreadable();
}

/// A backup a later version of Aurum made.
class BackupTooNew implements Exception {
  const BackupTooNew();
}
