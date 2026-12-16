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

  /// Adds [protocols] (an import, or one shared with the user), all or
  /// none; with [partial], as many as the limit allows.
  Future<List<Protocol>> addAll(
    List<Protocol> protocols, {
    bool partial = false,
  }) async {
    final allowed = await allowedToAdd(protocols.length);
    if (allowed < protocols.length && !(partial && allowed > 0)) {
      throw ProtocolLimitReached(allowed, protocols.length);
    }
    final toAdd = protocols.take(allowed).toList();
    await _repo.transaction(() async {
      for (final protocol in toAdd) {
        await _repo.saveProtocol(protocol);
      }
    });
    return toAdd;
  }

  Future<void> delete(String id) => _repo.deleteProtocol(id);
}
