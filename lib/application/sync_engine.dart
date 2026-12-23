import 'dart:async';

import 'package:veralume_domain/domain/sync/sync_transport.dart';

import '../data/inventory_repository.dart';
import 'sharing.dart';

export 'sharing.dart' show membershipKey;

/// The one iCloud zone holding all of a user's Aurum records. Never rename:
/// a new name would look like an empty account to every device.
const syncZoneName = 'AurumZone';

const _tokenKey = 'sync.changeToken';
const _accountKey = 'sync.accountId';
const _lastSyncKey = 'sync.lastSuccess';
const _offKey = 'sync.off';

/// Set when the owner stopped sharing and this device went back to the
/// user's own inventory; Settings says so once.
const shareEndedKey = 'sharing.ended';
const _batchSize = 200;

/// What the settings screen shows about iCloud.
sealed class SyncState {
  const SyncState();
}

class SyncIdle extends SyncState {
  const SyncIdle(this.lastSuccess);
  final DateTime? lastSuccess;
}

class SyncRunning extends SyncState {
  const SyncRunning();
}

/// The user turned iCloud sync off on this device. Changes keep their
/// upload marks, so turning it back on sends them.
class SyncOff extends SyncState {
  const SyncOff();
}

/// iCloud cannot be used on this device right now; [status] says why.
class SyncUnavailable extends SyncState {
  const SyncUnavailable(this.status);
  final CloudKitAccountStatus status;
}

/// Joining a shared inventory was refused before anything changed.
class JoinRefused implements Exception {
  const JoinRefused(this.message);
  final String message;

  @override
  String toString() => message;
}

/// The last attempt failed; everything not uploaded stays queued.
class SyncFailed extends SyncState {
  const SyncFailed(this.message, this.lastSuccess);
  final String message;
  final DateTime? lastSuccess;
}

/// Keeps this device and iCloud in step: pulls what other devices changed,
/// then pushes what this one changed.
///
/// The most recent edit of a record wins. Every write marks its row dirty
/// and only a confirmed upload of that exact content clears it, so nothing
/// is lost if the app closes mid-sync; the next run picks it up.
class SyncEngine {
  SyncEngine(this._transport, this._repo, {this._sharing, this._ownPro});

  final SyncTransport _transport;
  final InventoryRepository _repo;
  final SharingPlatform? _sharing;

  /// Whether the user's own purchase unlocks Pro. Written into their own
  /// inventory, so the people they share it with follow it. Null while not
  /// yet known (a new install before the store answers): nothing is
  /// written, so another device's Pro is never overwritten with a guess.
  final bool? Function()? _ownPro;

  final _states = StreamController<SyncState>.broadcast();
  SyncState _state = const SyncIdle(null);
  Future<void>? _running;
  bool _again = false;
  StreamSubscription<void>? _changes;
  Timer? _debounce;

  SyncState get state => _state;
  Stream<SyncState> get states => _states.stream;

  /// Syncs now, and again shortly after each local change.
  Future<void> start() async {
    // View only holds from the first frame, before iCloud answers.
    _repo.viewOnly = (await membership())?.viewOnly ?? false;
    final last = await _lastSuccess();
    _emit(await isOn() ? SyncIdle(last) : const SyncOff());
    _changes = _repo.changes.listen((_) => unawaited(_onLocalChange()));
    await syncNow();
  }

  Future<void> dispose() async {
    _debounce?.cancel();
    await _changes?.cancel();
    await _states.close();
  }

  /// Runs one full sync. A call while one is running queues exactly one
  /// more run after it, so a change made mid-sync is never missed.
  Future<void> syncNow() {
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    final run = _runLoop();
    _running = run;
    return run.whenComplete(() => _running = null);
  }

  /// Runs [action] with no sync in progress and none starting meanwhile.
  Future<T> _exclusive<T>(Future<T> Function() action) async {
    while (_running != null) {
      await _running;
    }
    final done = Completer<void>();
    _running = done.future;
    try {
      return await action();
    } finally {
      _running = null;
      done.complete();
    }
  }

  Future<void> _runLoop() async {
    do {
      _again = false;
      await _syncOnce();
    } while (_again);
  }

  /// Reacts only when something actually needs uploading. The engine's own
  /// writes (applying pulled records, clearing dirty marks) never leave a
  /// dirty row behind, so they cannot set off another sync: the check is on
  /// state, not on who wrote.
  Future<void> _onLocalChange() async {
    if ((await _repo.dirtyRecords()).isEmpty) return;
    _debounce?.cancel();
    // Batches a burst of edits (a bulk change, an import) into one upload.
    _debounce = Timer(const Duration(seconds: 2), () => unawaited(syncNow()));
  }

  /// Whether iCloud sync is on for this device. On unless turned off.
  Future<bool> isOn() async => await _repo.setting(_offKey) == null;

  /// Turns iCloud sync on or off for this device only. Off never deletes
  /// anything, here or in iCloud; on catches up both ways.
  Future<void> setOn(bool on) async {
    await _repo.setSetting(_offKey, on ? null : 'true');
    if (on) {
      await syncNow();
    } else {
      _debounce?.cancel();
      _emit(const SyncOff());
    }
  }

  Future<void> _syncOnce() async {
    if (!await isOn()) {
      _emit(const SyncOff());
      return;
    }
    final status = await _transport.accountStatus();
    if (status != CloudKitAccountStatus.available) {
      _emit(SyncUnavailable(status));
      return;
    }
    _emit(const SyncRunning());
    try {
      await _checkAccount();
      final member = await _refreshMembership();
      await _pull();
      // The user's own inventory says whether its owner has Pro. Only the
      // owner's devices write it; a member's never do.
      final ownPro = _ownPro?.call();
      if (member == null && ownPro != null) {
        await _repo.setOwnerPro(ownPro);
      }
      // A view-only member has nothing to upload: the repository refuses
      // their writes, and iCloud would too.
      if (!(member?.viewOnly ?? false)) {
        // A conflict pulls the server's version and may leave the row
        // dirty (when ours was newer) with a fresh change tag, so a second
        // pass uploads it. Two passes settle every case; a third would only
        // repeat a failure.
        for (var pass = 0; pass < 2; pass++) {
          if (!await _push()) break;
        }
      }
      final now = _repo.now().toUtc();
      await _repo.setSetting(_lastSyncKey, now.toIso8601String());
      _emit(SyncIdle(now));
    } on ShareGoneException {
      // The owner stopped sharing or removed this user. What this device
      // held was theirs; the user's own inventory is in iCloud and comes
      // back on the next run.
      await _showOwnInventory(ended: true);
      _again = true;
      _emit(SyncIdle(await _lastSuccess()));
    } on Object catch (error) {
      _emit(SyncFailed(error.toString(), await _lastSuccess()));
    }
  }

  /// A different iCloud account on this device starts from scratch on the
  /// iCloud side: everything here is uploaded to the new account and its
  /// records are pulled in full.
  Future<void> _checkAccount() async {
    final current = await _transport.fetchStableAccountId();
    if (current == null) return;
    final previous = await _repo.setting(_accountKey);
    if (previous != null && previous != current) {
      if (await membership() != null) {
        // A shared inventory belongs to the account that joined it. What
        // this device holds of it is not the new account's to upload.
        await _showOwnInventory(ended: false);
      } else {
        await _repo.setSetting(_tokenKey, null);
        await _repo.markAllForReupload();
      }
    }
    await _repo.setSetting(_accountKey, current);
  }

  // -------------------------------------------------------------- sharing

  /// The shared inventory this device shows, or null for the user's own.
  Future<Membership?> membership() async =>
      Membership.decode(await _repo.setting(membershipKey));

  /// Points iCloud at this device's inventory and, for a member, takes the
  /// owner's current permission: they can change it at any time.
  Future<Membership?> _refreshMembership() async {
    final sharing = _sharing;
    final member = await membership();
    if (sharing == null) return null;
    await sharing.setTarget(member?.ownerName);
    if (member == null) {
      _repo.viewOnly = false;
      return null;
    }
    final status = await sharing.shareStatus(syncZoneName);
    if (status is! MemberShareStatus) return member;
    final updated = member.withPermission(
      status.permission,
      status.ownerDisplayName,
    );
    if (updated.viewOnly && (await _repo.dirtyRecords()).isNotEmpty) {
      // Made View only with edits not yet uploaded: they can never be. A
      // full fetch puts back exactly what the owner's inventory holds.
      await _repo.replaceLocal(const []);
      await _repo.setSetting(_tokenKey, null);
    }
    if (updated.encode() != member.encode()) {
      await _repo.setSetting(membershipKey, updated.encode());
    }
    _repo.viewOnly = updated.viewOnly;
    return updated;
  }

  /// Back to the user's own inventory: clears what this device held of the
  /// shared one, and the next sync fetches the user's own in full.
  Future<void> _showOwnInventory({required bool ended}) async {
    _repo.viewOnly = false;
    await _repo.replaceLocal(const []);
    await _repo.setSetting(membershipKey, null);
    await _repo.setSetting(_tokenKey, null);
    if (ended) await _repo.setSetting(shareEndedKey, 'true');
    await _sharing?.setTarget(null);
  }

  /// Shows the shared inventory [share] on this device instead of the
  /// user's own. Their own is first made safe in iCloud (refused if it
  /// cannot be), and comes back when they leave. With [bringMine], the
  /// user's products, locations and the rest are added to the shared
  /// inventory too.
  Future<void> join(AcceptedShare share, {required bool bringMine}) async {
    if (_sharing == null) throw const JoinRefused('Sharing is not available');
    await _exclusive(() async {
      if (await membership() != null) {
        throw const JoinRefused('Leave the shared inventory you are in first.');
      }
      await _repo.setSetting(_offKey, null);
      await _syncOnce();
      if (_state is! SyncIdle || (await _repo.dirtyRecords()).isNotEmpty) {
        throw const JoinRefused(
          "Couldn't save your inventory to iCloud first. Try again.",
        );
      }
      final viewOnly = share.permission == SharePermission.readOnly;
      final carried = bringMine && !viewOnly
          ? await _repo.liveRecords()
          : const <StoredRecord>[];
      await _repo.replaceLocal(carried);
      await _repo.setSetting(
        membershipKey,
        Membership(
          ownerName: share.ownerName,
          permission: share.permission,
          ownerDisplayName: share.ownerDisplayName,
        ).encode(),
      );
      await _repo.setSetting(_tokenKey, null);
      _repo.viewOnly = viewOnly;
    });
    await syncNow();
  }

  /// Leaves the shared inventory this device shows and goes back to the
  /// user's own. The owner's inventory is untouched.
  Future<void> leave() async {
    final sharing = _sharing;
    if (sharing == null) return;
    await _exclusive(() async {
      final member = await membership();
      if (member == null) return;
      await sharing.setTarget(member.ownerName);
      await sharing.leave(syncZoneName);
      await _showOwnInventory(ended: false);
    });
    await syncNow();
  }

  /// Sharing for the inventory this device shows; null when unknown.
  Future<ShareStatus?> shareStatus() async {
    final sharing = _sharing;
    if (sharing == null) return null;
    try {
      await sharing.setTarget((await membership())?.ownerName);
      return await sharing.shareStatus(syncZoneName);
    } on Object {
      return null;
    }
  }

  /// Shows Apple's sharing screen for the user's own inventory.
  Future<void> presentShare() async {
    await _sharing?.present(syncZoneName, 'Aurum inventory');
  }

  /// The invitation accepted most recently, once.
  Future<AcceptedShare?> takeAcceptedShare() async => _sharing?.takeAccepted();

  Stream<SharingEvent> get sharingEvents =>
      _sharing?.events ?? const Stream.empty();

  // ----------------------------------------------------------------- pull

  Future<void> _pull() async {
    var token = await _repo.setting(_tokenKey);
    var retriedWithoutToken = false;
    while (true) {
      final SyncFetchResult page;
      try {
        page = await _transport.fetchChanges(syncZoneName, changeToken: token);
      } on ShareGoneException {
        rethrow;
      } on Object catch (error) {
        // iCloud expires old change tokens. A full fetch is always correct
        // (applying a record already held is harmless), so retry once from
        // the start rather than failing every sync from now on.
        if (token != null &&
            !retriedWithoutToken &&
            '$error'.toLowerCase().contains('token')) {
          token = null;
          retriedWithoutToken = true;
          continue;
        }
        rethrow;
      }
      for (final record in page.changedRecords) {
        await _applyRemote(record);
      }
      for (final name in page.deletedRecordNames) {
        final parsed = _parseRecordName(name);
        if (parsed != null) await _repo.applyRemoteDelete(parsed.$1, parsed.$2);
      }
      token = page.changeToken;
      await _repo.setSetting(_tokenKey, token);
      if (!page.hasMore) return;
    }
  }

  Future<void> _applyRemote(SyncRecord record) async {
    final parsed = _parseRecordName(record.recordName);
    final payload = record.fields['data'];
    final updatedAt = DateTime.tryParse('${record.fields['updatedAt']}');
    // A record this version cannot place (a type added by a newer version)
    // is left in iCloud untouched; this device simply does not hold it.
    if (parsed == null || payload is! String || updatedAt == null) return;
    await _repo.applyRemote(
      type: parsed.$1,
      id: parsed.$2,
      payload: payload,
      updatedAt: updatedAt,
      changeTag: record.changeTag,
    );
  }

  /// Uploads every dirty row. Returns whether a conflict means another
  /// pass is worthwhile.
  Future<bool> _push() async {
    final dirty = await _repo.dirtyRecords();
    final saves = dirty.where((r) => !r.deleted).toList();
    final deletes = dirty.where((r) => r.deleted).toList();
    var conflicted = false;
    String? failure;

    for (var i = 0; i < saves.length; i += _batchSize) {
      final batch = saves.skip(i).take(_batchSize).toList();
      final byName = {for (final r in batch) recordNameFor(r.type, r.id): r};
      final outcomes = await _transport.saveRecords(syncZoneName, [
        for (final r in batch)
          SyncRecord(
            recordName: recordNameFor(r.type, r.id),
            recordType: r.type.cloudName,
            fields: {
              'data': r.payload,
              'updatedAt': r.updatedAt.toUtc().toIso8601String(),
            },
            changeTag: r.changeTag,
          ),
      ]);
      for (final outcome in outcomes) {
        final sent = byName[outcome.recordName];
        if (sent == null) continue;
        switch (outcome) {
          case SyncSaveSucceeded(:final record):
            await _repo.markUploaded(sent, record.changeTag);
          case SyncSaveConflicted(:final serverRecord):
            await _applyRemote(serverRecord);
            conflicted = true;
          case SyncSaveFailed(:final message):
            // The plan is retried with the rest, but never fails a sync on
            // its own: iCloud refuses it until its record type is set up.
            if (sent.type != RecordType.plan) failure ??= message;
        }
      }
    }

    for (var i = 0; i < deletes.length; i += _batchSize) {
      final batch = deletes.skip(i).take(_batchSize).toList();
      final byName = {for (final r in batch) recordNameFor(r.type, r.id): r};
      final outcomes = await _transport.deleteRecords(
        syncZoneName,
        byName.keys.toList(),
      );
      for (final outcome in outcomes) {
        final sent = byName[outcome.recordName];
        if (sent == null) continue;
        switch (outcome) {
          case SyncDeleteSucceeded():
            await _repo.markUploaded(sent, null);
          case SyncDeleteFailed(:final message):
            failure ??= message;
        }
      }
    }

    // Failed rows stay dirty and are retried on the next sync.
    if (failure != null) throw StateError(failure);
    return conflicted;
  }

  Future<DateTime?> _lastSuccess() async =>
      DateTime.tryParse(await _repo.setting(_lastSyncKey) ?? '');

  void _emit(SyncState state) {
    _state = state;
    if (!_states.isClosed) _states.add(state);
  }
}

/// "Product:1f0c…" — stable across devices, so every device addresses the
/// same entity by the same iCloud record.
String recordNameFor(RecordType type, String id) => '${type.cloudName}:$id';

(RecordType, String)? _parseRecordName(String name) {
  final split = name.indexOf(':');
  if (split <= 0) return null;
  final type = RecordType.fromCloudName(name.substring(0, split));
  if (type == null) return null;
  return (type, name.substring(split + 1));
}
