import 'dart:async';

import 'package:flutter/services.dart';
import 'package:veralume_domain/domain/sync/sync_transport.dart';

import '../../application/sharing.dart';

/// Thin `MethodChannel` wrapper around `ios/Runner/CloudKitChannel.swift`.
///
/// Copied from VeraLume (repository `pas`, same file path) with only the
/// channel name changed, so both apps share one proven CloudKit layer.
/// Keep the two in step. Community CloudKit packages were evaluated for
/// VeraLume and lack custom zones and incremental fetch, which sync needs.
///
/// Also Aurum's iCloud sharing ([SharingPlatform]), over the same channel:
/// sharing decides which zone the sync calls reach.
class CloudKitSyncTransport implements SyncTransport, SharingPlatform {
  CloudKitSyncTransport() {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'shareAccepted':
          _events.add(SharingEvent.accepted);
        case 'shareChanged':
          _events.add(SharingEvent.changed);
      }
      return null;
    });
  }

  static const _channel = MethodChannel('com.xaleth.aurum/cloudkit');
  final _events = StreamController<SharingEvent>.broadcast();

  @override
  Future<CloudKitAccountStatus> accountStatus() async {
    try {
      final raw = await _channel.invokeMethod<String>('accountStatus');
      return _statusFromRaw(raw);
    } catch (_) {
      return CloudKitAccountStatus.couldNotDetermine;
    }
  }

  @override
  Future<String?> fetchStableAccountId() async {
    try {
      return await _channel.invokeMethod<String>('fetchStableAccountId');
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<SyncSaveOutcome>> saveRecords(
    String zoneName,
    List<SyncRecord> records,
  ) async {
    if (records.isEmpty) return const [];
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('saveRecords', {
        'zoneName': zoneName,
        'records': records.map(_encodeRecord).toList(),
      });
      if (raw == null) {
        return [
          for (final record in records)
            SyncSaveFailed(record.recordName, 'No response from native layer'),
        ];
      }
      return raw.cast<Map<Object?, Object?>>().map(_decodeSaveOutcome).toList();
    } catch (error) {
      // The whole platform-channel call itself failed (channel not
      // registered on this platform, a Swift-side crash/unexpected
      // throw) -- every record in the batch is equally unresolved, so
      // each gets its own failure outcome rather than losing the whole
      // batch's identity information.
      return [
        for (final record in records)
          SyncSaveFailed(record.recordName, error.toString()),
      ];
    }
  }

  @override
  Future<List<SyncDeleteOutcome>> deleteRecords(
    String zoneName,
    List<String> recordNames,
  ) async {
    if (recordNames.isEmpty) return const [];
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('deleteRecords', {
        'zoneName': zoneName,
        'recordNames': recordNames,
      });
      if (raw == null) {
        return [
          for (final name in recordNames)
            SyncDeleteFailed(name, 'No response from native layer'),
        ];
      }
      return raw
          .cast<Map<Object?, Object?>>()
          .map(_decodeDeleteOutcome)
          .toList();
    } catch (error) {
      return [
        for (final name in recordNames)
          SyncDeleteFailed(name, error.toString()),
      ];
    }
  }

  // Real-device QA: a bare `catch (_) { return a fake empty success }`
  // used to live here, on the reasoning that a failed fetch is a no-op
  // from the caller's perspective -- but `SyncCoordinator.pullChanges`
  // already has its own try/catch specifically to detect and report a
  // genuine fetch failure (`SyncPullOutcome.failed`, already covered by
  // its own tests using `FakeSyncTransport`, which correctly throws on a
  // simulated failure). Swallowing the exception *here* instead meant a
  // real failure -- including a native-side CloudKit error this channel's
  // own `fetchChanges` (`CloudKitChannel.swift`) was separately found to
  // discard entirely, e.g. an expired/invalid change token -- could never
  // reach `pullChanges` at all: every genuine failure looked identical to
  // "connected, and genuinely nothing changed," which is exactly the
  // silent-failure shape a real report of "both sides say success but
  // nothing landed" turned out to be. Letting the exception propagate is
  // what makes `pullChanges`'s own already-correct handling (leaving the
  // `SyncZoneCursor` at its last successfully-applied position, so the
  // next attempt resumes cleanly) actually run.
  @override
  Future<SyncFetchResult> fetchChanges(
    String zoneName, {
    String? changeToken,
  }) async {
    final Map<Object?, Object?>? raw;
    try {
      raw = await _channel.invokeMethod<Map<Object?, Object?>>('fetchChanges', {
        'zoneName': zoneName,
        'changeToken': changeToken,
      });
    } on PlatformException catch (error) {
      if (error.code == 'shareGone') throw const ShareGoneException();
      rethrow;
    }
    if (raw == null) {
      return SyncFetchResult(
        changedRecords: const [],
        deletedRecordNames: const [],
        changeToken: changeToken,
        hasMore: false,
      );
    }
    final changed = (raw['changedRecords'] as List<Object?>? ?? const [])
        .cast<Map<Object?, Object?>>()
        .map(_decodeRecord)
        .toList();
    final deleted = (raw['deletedRecordNames'] as List<Object?>? ?? const [])
        .cast<String>();
    return SyncFetchResult(
      changedRecords: changed,
      deletedRecordNames: deleted,
      changeToken: raw['changeToken'] as String?,
      hasMore: raw['hasMore'] as bool? ?? false,
    );
  }

  // -------------------------------------------------------------- sharing

  @override
  Stream<SharingEvent> get events => _events.stream;

  @override
  Future<void> setTarget(String? ownerName) =>
      _channel.invokeMethod<void>('setTarget', {'ownerName': ownerName});

  @override
  Future<ShareStatus> shareStatus(String zoneName) async {
    final Map<Object?, Object?>? raw;
    try {
      raw = await _channel.invokeMethod<Map<Object?, Object?>>('shareStatus', {
        'zoneName': zoneName,
      });
    } on PlatformException catch (error) {
      if (error.code == 'shareGone') throw const ShareGoneException();
      rethrow;
    }
    if (raw?['role'] == 'member') {
      return MemberShareStatus(
        // A permission this version does not know is treated as the safe
        // one.
        SharePermission.fromName(raw?['permission'] as String?) ??
            SharePermission.readOnly,
        raw?['ownerName'] as String?,
      );
    }
    return OwnerShareStatus((raw?['people'] as int?) ?? 0);
  }

  @override
  Future<void> present(String zoneName, String title) =>
      _channel.invokeMethod<void>('presentShare', {
        'zoneName': zoneName,
        'title': title,
      });

  @override
  Future<void> leave(String zoneName) =>
      _channel.invokeMethod<void>('leaveShare', {'zoneName': zoneName});

  @override
  Future<AcceptedShare?> takeAccepted() async {
    final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
      'takeAcceptedShare',
    );
    if (raw == null) return null;
    final error = raw['error'];
    if (error is String) throw StateError(error);
    final zoneName = raw['zoneName'];
    final ownerName = raw['ownerName'];
    if (zoneName is! String || ownerName is! String) return null;
    return AcceptedShare(
      zoneName: zoneName,
      ownerName: ownerName,
      permission:
          SharePermission.fromName(raw['permission'] as String?) ??
          SharePermission.readOnly,
      ownerDisplayName: raw['ownerDisplayName'] as String?,
    );
  }

  static Map<String, Object?> _encodeRecord(SyncRecord record) => {
    'recordName': record.recordName,
    'recordType': record.recordType,
    'fields': record.fields,
    'changeTag': record.changeTag,
  };

  static SyncRecord _decodeRecord(Map<Object?, Object?> raw) => SyncRecord(
    recordName: raw['recordName']! as String,
    recordType: raw['recordType']! as String,
    fields: _deepCastFields(raw['fields']! as Map<Object?, Object?>),
    changeTag: raw['changeTag'] as String?,
  );

  /// Real-device QA: `Map.cast` is shallow -- it only relabels the *outer*
  /// map's own type, never the type of values already inside it. Every map
  /// the platform channel hands back (at *every* nesting depth, not just
  /// the top) decodes as `Map<Object?, Object?>` regardless of the native
  /// side's real key type, since `StandardMethodCodec` doesn't preserve
  /// generic type parameters across the boundary. A shallow `.cast()` on
  /// just the top-level `fields` map left a nested value -- an
  /// Observation's own `payload`, an Investigation's `dateRange`, an
  /// Insight's `providerMetadata`/`evidenceDateRange` -- still typed
  /// `Map<Object?, Object?>`, which every `decodeX` function in
  /// `export_entity_codecs.dart` then failed to cast to
  /// `Map<String, Object?>` with a hard runtime `TypeError`, the instant a
  /// real pull actually returned a record with one of those fields
  /// populated. Recurses through every `Map`/`List` value so nesting at
  /// any depth is corrected, not just the one level deep every entity
  /// type happened to need at the time this was found.
  static Map<String, Object?> _deepCastFields(Map<Object?, Object?> raw) =>
      raw.map((key, value) => MapEntry(key! as String, _deepCastValue(value)));

  static Object? _deepCastValue(Object? value) => switch (value) {
    Map() => _deepCastFields(value.cast<Object?, Object?>()),
    List() => value.map(_deepCastValue).toList(),
    _ => value,
  };

  static SyncSaveOutcome _decodeSaveOutcome(Map<Object?, Object?> raw) {
    final recordName = raw['recordName']! as String;
    final outcome = raw['outcome']! as String;
    return switch (outcome) {
      'succeeded' => SyncSaveSucceeded(
        recordName,
        _decodeRecord((raw['record']! as Map<Object?, Object?>)),
      ),
      'conflicted' => SyncSaveConflicted(
        recordName,
        _decodeRecord((raw['serverRecord']! as Map<Object?, Object?>)),
      ),
      _ => SyncSaveFailed(
        recordName,
        raw['message'] as String? ?? 'Unknown failure',
      ),
    };
  }

  static SyncDeleteOutcome _decodeDeleteOutcome(Map<Object?, Object?> raw) {
    final recordName = raw['recordName']! as String;
    final outcome = raw['outcome']! as String;
    return outcome == 'succeeded'
        ? SyncDeleteSucceeded(recordName)
        : SyncDeleteFailed(
            recordName,
            raw['message'] as String? ?? 'Unknown failure',
          );
  }

  static CloudKitAccountStatus _statusFromRaw(String? raw) => switch (raw) {
    'available' => CloudKitAccountStatus.available,
    'noAccount' => CloudKitAccountStatus.noAccount,
    'restricted' => CloudKitAccountStatus.restricted,
    'temporarilyUnavailable' => CloudKitAccountStatus.temporarilyUnavailable,
    _ => CloudKitAccountStatus.couldNotDetermine,
  };
}
