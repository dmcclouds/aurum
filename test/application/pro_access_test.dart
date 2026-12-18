import 'dart:async';

import 'package:aurum/application/pro_access.dart';
import 'package:aurum/application/sharing.dart';
import 'package:aurum/application/sync_engine.dart';
import 'package:aurum/data/inventory_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void main() {
  test("the user's own purchase in their own inventory; in a shared one, "
      "its owner's Pro, once the owner's devices have said", () async {
    final clock = TestClock();
    final (repo, db) = memoryRepository(clock);
    addTearDown(db.close);
    var own = true;
    final ownChanges = StreamController<bool>.broadcast();
    addTearDown(ownChanges.close);
    final pro = ProAccess(
      repo,
      ownPro: () => own,
      ownChanges: ownChanges.stream,
    );
    addTearDown(pro.dispose);
    Future<ProSource> now() async {
      await pumpEventQueue();
      return pro.source;
    }

    expect(await now(), ProSource.own);
    own = false;
    ownChanges.add(false);
    expect(await now(), ProSource.free);

    // Joined, but the owner is on a version that never says: the user's
    // own purchase still counts.
    await repo.setSetting(
      membershipKey,
      const Membership(
        ownerName: 'alex',
        permission: SharePermission.readWrite,
      ).encode(),
    );
    own = true;
    expect(await now(), ProSource.own);

    Future<void> ownerSays(bool ownerPro) => repo.applyRemote(
      type: RecordType.plan,
      id: planId,
      payload: '{"pro":$ownerPro}',
      updatedAt: clock.now,
      changeTag: 't',
    );
    await ownerSays(false);
    expect(await now(), ProSource.ownerFree);
    expect(pro.unlocked, isFalse, reason: "the owner's limits, for everyone");
    own = false;
    await ownerSays(true);
    expect(await now(), ProSource.owner);
    expect(pro.unlocked, isTrue);

    // Left: the record in this device's own inventory is the user's own.
    await repo.setSetting(membershipKey, null);
    expect(await now(), ProSource.free);
  });
}
