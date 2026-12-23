import 'package:aurum/application/sharing.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

void main() {
  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 50 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  test("another of the user's devices saying Pro makes this one look for "
      'the purchase, silently, and unlock', () async {
    final app = TestApp.create();
    app.purchases.purchasedElsewhere = true;
    app.services.startBackgroundWork(sync: false);
    expect(app.services.pro.unlocked, isFalse);

    await app.repo.setOwnerPro(true);
    await until(() => app.services.pro.unlocked);
    expect(app.purchases.findCalls, 1);
    expect(app.services.pro.unlocked, isTrue);
    await app.services.dispose();
  });

  test(
    'without a word of Pro from another device, nothing is looked for; '
    "in someone else's shared inventory, their Pro is not this user's",
    () async {
      final app = TestApp.create();
      app.purchases.purchasedElsewhere = true;
      app.services.startBackgroundWork(sync: false);
      await app.repo.setOwnerPro(false);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(app.purchases.findCalls, 0);

      await app.repo.setSetting(
        membershipKey,
        const Membership(
          ownerName: 'alex',
          permission: SharePermission.readWrite,
        ).encode(),
      );
      await app.repo.setOwnerPro(true);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(app.purchases.findCalls, 0);
      await app.services.dispose();
    },
  );
}
