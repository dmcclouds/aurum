import 'dart:async';

import '../data/inventory_repository.dart';
import 'sharing.dart';
import 'sync_engine.dart';

/// Where Pro comes from on this device, for the inventory it shows.
enum ProSource {
  /// The user's own purchase, in their own inventory (or in a shared one
  /// whose owner's devices have not said yet).
  own,

  /// Not unlocked.
  free,

  /// A shared inventory whose owner has Pro: it covers everyone in it.
  owner,

  /// A shared inventory whose owner has not unlocked Pro: its free limits
  /// apply to everyone in it, whatever they bought themselves.
  ownerFree;

  bool get unlocked => this == own || this == owner;
}

/// Decides whether adding is held back by the free limits. In a shared
/// inventory its owner's Pro decides for everyone in it, as the owner's
/// devices last wrote it ([RecordType.plan]); until they have (an owner on
/// an older version), and in the user's own inventory, the user's own
/// purchase does. Only adding is ever held back.
class ProAccess {
  ProAccess(
    InventoryRepository repo, {
    required this._ownPro,
    required Stream<bool> ownChanges,
  }) {
    _subscriptions = [
      repo.watchSetting(membershipKey).listen((raw) {
        _member = Membership.decode(raw) != null;
        _changed();
      }),
      repo.watchOwnerPro().listen((pro) {
        _ownerPro = pro;
        _changed();
      }),
      ownChanges.listen((_) => _changed()),
    ];
  }

  final bool Function() _ownPro;
  late final List<StreamSubscription<Object?>> _subscriptions;
  final _changes = StreamController<ProSource>.broadcast();
  bool _member = false;
  bool? _ownerPro;

  ProSource get source {
    final owner = _ownerPro;
    if (_member && owner != null) {
      return owner ? ProSource.owner : ProSource.ownerFree;
    }
    return _ownPro() ? ProSource.own : ProSource.free;
  }

  /// Whether adding is free of the limits now.
  bool get unlocked => source.unlocked;

  Stream<ProSource> get changes => _changes.stream;

  void _changed() {
    if (!_changes.isClosed) _changes.add(source);
  }

  Future<void> dispose() async {
    for (final s in _subscriptions) {
      await s.cancel();
    }
    await _changes.close();
  }
}
