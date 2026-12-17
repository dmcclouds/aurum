import 'package:uuid/uuid.dart';

import '../data/inventory_repository.dart';
import '../domain/free_limit.dart';
import '../domain/protocol.dart';

/// Saving a new protocol was held back by the free limit.
class ProtocolLimitReached implements Exception {
  const ProtocolLimitReached(this.allowed, this.requested);
  final int allowed;
  final int requested;
}

/// Adds, saves and deletes the user's protocols. Only adding is limited:
/// editing and deleting never are.
class ProtocolService {
  ProtocolService(this._repo, {required this._unlocked, Uuid? uuid})
    : _uuid = uuid ?? const Uuid();

  final InventoryRepository _repo;
  final bool Function() _unlocked;
  final Uuid _uuid;

  String newId() => _uuid.v4();

  /// How many of [requested] new protocols can be added now.
  Future<int> allowedToAdd(int requested) async => protocolsAllowedToAdd(
    currentCount: await _repo.protocolCount(),
    requested: requested,
    unlocked: _unlocked(),
  );

  Future<bool> canAddOne() async => await allowedToAdd(1) == 1;

  /// Saves [protocol]: an edit always, a new one only if the free limit
  /// allows it (else throws [ProtocolLimitReached]).
  Future<void> save(Protocol protocol) async {
    final existing = await _repo.protocol(protocol.id);
    if (existing == null && !await canAddOne()) {
      throw const ProtocolLimitReached(0, 1);
    }
    await _repo.saveProtocol(protocol.copyWith(updatedAt: _repo.now().toUtc()));
  }

  /// Saves [protocols] (an import, or one shared with the user), all or
  /// none. Those already kept are updates, never limited; with [partial],
  /// as many new ones as the limit allows.
  Future<List<Protocol>> addAll(
    List<Protocol> protocols, {
    bool partial = false,
  }) async {
    final isNew = [
      for (final p in protocols) await _repo.protocol(p.id) == null,
    ];
    final newCount = isNew.where((n) => n).length;
    final allowed = await allowedToAdd(newCount);
    if (allowed < newCount && !partial) {
      throw ProtocolLimitReached(allowed, newCount);
    }
    var added = 0;
    final toSave = [
      for (final (i, p) in protocols.indexed)
        if (!isNew[i])
          p.copyWith(updatedAt: _repo.now().toUtc())
        else if (added++ < allowed)
          p,
    ];
    await _repo.transaction(() async {
      for (final protocol in toSave) {
        await _repo.saveProtocol(protocol);
      }
    });
    return toSave;
  }

  Future<void> delete(String id) => _repo.deleteProtocol(id);

  /// Makes each option of a protocol an earlier version stored as options
  /// to choose between ("Choose one") a protocol of its own, for the same
  /// condition. Never limited: it changes the shape of what is kept, not
  /// how much. Returns how many it split.
  Future<int> splitStoredOptions() async {
    final stored = [
      for (final p in await _repo.protocols())
        if (p.legacyOptions) p,
    ];
    if (stored.isEmpty) return 0;
    await _repo.transaction(() async {
      for (final p in stored) {
        // Newer than the stored one, so sync carries the change.
        final now = _repo.now().toUtc();
        for (final one in splitOptions(p, newId)) {
          await _repo.saveProtocol(one.copyWith(updatedAt: now));
        }
      }
    });
    return stored.length;
  }
}
