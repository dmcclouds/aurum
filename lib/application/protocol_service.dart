import 'package:uuid/uuid.dart';

import '../data/inventory_repository.dart';
import '../domain/condition_type.dart' as condition_type;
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

  /// Renames [from] on every protocol under it, its types kept: "Cough ›
  /// Dry" becomes "[to] › Dry". Gives back the protocols as they were, for
  /// Undo ([restore]).
  Future<List<Protocol>> renameCondition(String from, String to) =>
      _changeConditions((c) => condition_type.renameCondition(c, from, to));

  /// Makes [from] a type of [under] on every protocol for it: "Colds"
  /// becomes "[under] › Colds". Gives back the protocols as they were.
  Future<List<Protocol>> moveCondition(String from, String under) =>
      _changeConditions((c) => condition_type.moveUnder(c, from, under));

  Future<List<Protocol>> _changeConditions(
    List<String> Function(List<String>) change,
  ) async {
    final before = <Protocol>[];
    final now = _repo.now().toUtc();
    await _repo.transaction(() async {
      for (final p in await _repo.protocols()) {
        final conditions = change(p.conditions);
        if (conditions.join('|') == p.conditions.join('|')) continue;
        before.add(p);
        await _repo.saveProtocol(
          p.copyWith(conditions: conditions, updatedAt: now),
        );
      }
    });
    return before;
  }

  /// Puts back [protocols] as they were: Undo after a rename or move.
  Future<void> restore(List<Protocol> protocols) async {
    final now = _repo.now().toUtc();
    await _repo.transaction(() async {
      for (final p in protocols) {
        await _repo.saveProtocol(p.copyWith(updatedAt: now));
      }
    });
  }

  Future<void> delete(String id) => _repo.deleteProtocol(id);
}
