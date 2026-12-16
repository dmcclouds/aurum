import 'package:uuid/uuid.dart';

import '../data/inventory_repository.dart';
import '../domain/free_limit.dart';
import '../domain/guide.dart';

/// Saving a new guide was held back by the free limit.
class GuideLimitReached implements Exception {
  const GuideLimitReached();
}

/// Adds, saves and deletes the user's guides. Only adding is limited:
/// editing and deleting never are.
class GuideService {
  GuideService(this._repo, {required this._unlocked, Uuid? uuid})
    : _uuid = uuid ?? const Uuid();

  final InventoryRepository _repo;
  final bool Function() _unlocked;
  final Uuid _uuid;

  String newId() => _uuid.v4();

  Future<bool> canAddOne() async => canAddGuide(
    currentCount: await _repo.guideCount(),
    unlocked: _unlocked(),
  );

  /// Saves [guide]: an edit always, a new one only if the free limit allows
  /// it (else throws [GuideLimitReached]).
  Future<void> save(Guide guide) async {
    final existing = await _repo.guide(guide.id);
    if (existing == null && !await canAddOne()) {
      throw const GuideLimitReached();
    }
    await _repo.saveGuide(guide.copyWith(updatedAt: _repo.now().toUtc()));
  }

  /// Saves the new [guides] the free limit allows (all, with Pro), and
  /// returns those saved.
  Future<List<Guide>> addAll(List<Guide> guides) async {
    final saved = <Guide>[];
    for (final guide in guides) {
      if (!await canAddOne()) break;
      await _repo.saveGuide(guide);
      saved.add(guide);
    }
    return saved;
  }

  Future<void> delete(String id) => _repo.deleteGuide(id);
}
