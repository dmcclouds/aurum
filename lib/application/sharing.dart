import 'dart:convert';

import '../data/inventory_repository.dart';

/// The shared inventory this device shows, if any ([Membership]).
const membershipKey = 'sharing.member';

/// Refused: the action is only for the user's own inventory, and this
/// device shows a shared one. Checked against what is stored, not what a
/// screen has loaded, so it holds just after launch too.
class OwnInventoryOnly implements Exception {
  const OwnInventoryOnly();
}

/// Throws [OwnInventoryOnly] when this device shows a shared inventory.
Future<void> requireOwnInventory(InventoryRepository repo) async {
  if (await repo.setting(membershipKey) != null) {
    throw const OwnInventoryOnly();
  }
}

/// What a member of a shared inventory may do, as the owner set it.
enum SharePermission {
  /// Can make changes.
  readWrite,

  /// View only.
  readOnly;

  static SharePermission? fromName(String? name) => switch (name) {
    'readWrite' => readWrite,
    'readOnly' => readOnly,
    _ => null,
  };
}

/// This device shows someone else's shared inventory instead of the user's
/// own. Stored on this device only; the user's own inventory stays in their
/// iCloud, untouched, and returns when they leave.
class Membership {
  const Membership({
    required this.ownerName,
    required this.permission,
    this.ownerDisplayName,
  });

  /// iCloud's identifier for the owner's account. Opaque.
  final String ownerName;
  final SharePermission permission;

  /// The owner's name, as iCloud gives it, when it does.
  final String? ownerDisplayName;

  bool get viewOnly => permission == SharePermission.readOnly;

  Membership withPermission(SharePermission permission, String? name) =>
      Membership(
        ownerName: ownerName,
        permission: permission,
        ownerDisplayName: name ?? ownerDisplayName,
      );

  String encode() => jsonEncode({
    'ownerName': ownerName,
    'permission': permission.name,
    'ownerDisplayName': ?ownerDisplayName,
  });

  /// Null for nothing stored, or anything this version cannot read: the
  /// device then shows the user's own inventory, which is always safe.
  static Membership? decode(String? raw) {
    if (raw == null) return null;
    try {
      final json = (jsonDecode(raw) as Map).cast<String, Object?>();
      final owner = json['ownerName'];
      final permission = SharePermission.fromName(
        json['permission'] as String?,
      );
      if (owner is! String || owner.isEmpty || permission == null) return null;
      return Membership(
        ownerName: owner,
        permission: permission,
        ownerDisplayName: json['ownerDisplayName'] as String?,
      );
    } on Object {
      return null;
    }
  }
}

/// An invitation the user accepted, waiting for them to choose to join.
class AcceptedShare {
  const AcceptedShare({
    required this.zoneName,
    required this.ownerName,
    required this.permission,
    this.ownerDisplayName,
  });

  final String zoneName;
  final String ownerName;
  final SharePermission permission;
  final String? ownerDisplayName;
}

/// What iCloud says about sharing for this device's current inventory.
sealed class ShareStatus {
  const ShareStatus();
}

/// The user's own inventory, shared with [people] others (0: not shared).
class OwnerShareStatus extends ShareStatus {
  const OwnerShareStatus(this.people);
  final int people;
}

/// A member's current permission, which the owner can change at any time.
class MemberShareStatus extends ShareStatus {
  const MemberShareStatus(this.permission, this.ownerDisplayName);
  final SharePermission permission;
  final String? ownerDisplayName;
}

/// The shared inventory is gone for this user: the owner stopped sharing or
/// removed them.
class ShareGoneException implements Exception {
  const ShareGoneException();

  @override
  String toString() => 'The shared inventory is no longer available';
}

/// Something sharing reports without being asked.
enum SharingEvent {
  /// An invitation was accepted; take it with [SharingPlatform.takeAccepted].
  accepted,

  /// The owner changed sharing on Apple's sharing screen.
  changed,
}

/// iCloud sharing, as the platform provides it (CloudKit on iOS).
abstract interface class SharingPlatform {
  /// Points sync at the user's own inventory (null) or at the shared one
  /// owned by [ownerName].
  Future<void> setTarget(String? ownerName);

  /// Throws [ShareGoneException] when a member's share is gone.
  Future<ShareStatus> shareStatus(String zoneName);

  /// Shows Apple's sharing screen for the user's own inventory.
  Future<void> present(String zoneName, String title);

  /// Removes this user from the shared inventory they joined.
  Future<void> leave(String zoneName);

  /// The invitation accepted most recently, once; null if none.
  Future<AcceptedShare?> takeAccepted();

  Stream<SharingEvent> get events;
}
