import 'package:aurum/application/backup_service.dart';
import 'package:aurum/application/sharing.dart';
import 'package:aurum/application/sync_engine.dart';
import 'package:aurum/data/inventory_repository.dart';
import 'package:aurum/domain/backup.dart';
import 'package:aurum/infrastructure/opened_files.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../domain/guide_test.dart' show coughGuide;
import '../support/fakes.dart';
import '../support/harness.dart';
import 'protocols_workflow_test.dart' show protocol;

/// Alex's iPhone, which owns an inventory with Arnica in it, sharing one
/// iCloud with the app under test (Sam's iPhone, which has Sepia).
class _Family {
  _Family._(this.owner, this.ownerSync, this.app);

  final FakeCloud owner;
  final SyncEngine ownerSync;
  final TestApp app;

  static Future<_Family> create(
    WidgetTester tester, {
    bool withGuide = false,
    bool ownerPro = false,
    bool memberPro = false,
    int ownerExtra = 0,
  }) async {
    final world = FakeICloud();
    final owner = FakeCloud(world: world, accountId: 'alex');
    final app = TestApp.create(
      cloud: FakeCloud(world: world, accountId: 'sam'),
      pro: memberPro,
    );
    late SyncEngine ownerSync;
    await tester.runAsync(() async {
      final (InventoryRepository repo, _) = memoryRepository(app.clock);
      ownerSync = SyncEngine(
        owner,
        repo,
        sharing: owner,
        ownPro: () => ownerPro,
      );
      await repo.saveProduct(testProduct('a', 'Arnica montana'));
      await repo.saveProducts([
        for (var i = 0; i < ownerExtra; i++) testProduct('x$i', 'Remedy $i'),
      ]);
      if (withGuide) {
        await repo.saveProtocol(
          protocol('f', 'Fever', [
            ['Belladonna 30C'],
          ]),
        );
        await repo.saveGuide(coughGuide());
      }
      await ownerSync.syncNow();
      await app.repo.saveProduct(testProduct('s', 'Sepia'));
    });
    return _Family._(owner, ownerSync, app);
  }

  /// Alex invites Sam, and Sam taps the invitation.
  Future<void> invite(WidgetTester tester, SharePermission permission) async {
    owner.invite(app.cloud, permission);
    await settle(tester);
  }
}

void main() {
  testWidgets('opening an invitation asks first; joining shows the shared '
      'inventory, and leaving brings back your own', (tester) async {
    final family = await _Family.create(tester);
    final app = family.app;
    await app.launch(tester);
    await showProducts(tester);
    expect(find.text('Sepia'), findsOneWidget);

    await family.invite(tester, SharePermission.readWrite);
    expect(find.text("Join Alex's inventory?"), findsOneWidget);
    expect(find.byKey(const ValueKey('join-and-add')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('join')));

    expect(find.text('Arnica montana'), findsOneWidget);
    expect(find.text('Sepia'), findsNothing);
    // Can make changes: editing is all there.
    expect(find.byKey(const ValueKey('add')), findsOneWidget);
    // Inventory says it is shared, and what you can do.
    expect(find.text('Shared with you · Can make changes'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
    await reveal(tester, find.byKey(const ValueKey('shared-inventory-row')));
    expect(find.text("Alex's inventory"), findsOneWidget);
    expect(find.text('Shared with you · Can make changes'), findsOneWidget);
    // The inventory is Alex's to delete, not Sam's.
    expect(find.byKey(const ValueKey('delete-all-data')), findsNothing);

    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('shared-inventory-row')),
    );
    expect(find.text("Leave Alex's inventory?"), findsOneWidget);
    await tapAndSettle(tester, find.text('Leave'));
    expect(find.byKey(const ValueKey('share-row')), findsOneWidget);
    await goBack(tester);
    expect(find.text('Sepia'), findsOneWidget);
    expect(find.text('Arnica montana'), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets("the owner's Pro covers a member: they add past the free "
      'limit, and Settings says whose Pro it is', (tester) async {
    final family = await _Family.create(tester, ownerPro: true, ownerExtra: 19);
    final app = family.app;
    await app.launch(tester);
    await family.invite(tester, SharePermission.readWrite);
    await tapAndSettle(tester, find.byKey(const ValueKey('join')));
    expect(await app.repo.productCount(), 20);

    await tapAndSettle(tester, find.byKey(const ValueKey('add')));
    await enter(tester, fieldIn(const ValueKey('name')), 'Sepia');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    await answerNoLocation(tester);
    expect(find.byKey(const ValueKey('paywall-buy')), findsNothing);
    expect(await app.repo.productCount(), 21);

    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
    expect(find.text("Covered by Alex's Pro"), findsOneWidget);
    expect(find.byKey(const ValueKey('unlock-pro')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets("in a shared inventory without the owner's Pro, the limit "
      "is the owner's to lift: nothing is offered for sale, even to a "
      'member who bought Pro', (tester) async {
    final family = await _Family.create(
      tester,
      memberPro: true,
      ownerExtra: 19,
    );
    final app = family.app;
    await app.launch(tester);
    await family.invite(tester, SharePermission.readWrite);
    await tapAndSettle(tester, find.byKey(const ValueKey('join')));

    await tapAndSettle(tester, find.byKey(const ValueKey('add')));
    await enter(tester, fieldIn(const ValueKey('name')), 'Sepia');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    await answerNoLocation(tester);
    expect(find.byKey(const ValueKey('owners-limit')), findsOneWidget);
    expect(
      find.text(
        "Alex's inventory is at its free limit. When Alex unlocks Pro, "
        'everyone sharing it can add more.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('paywall-buy')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('owners-limit-ok')));
    expect(await app.repo.productCount(), 20);
    // Back on the form, as after Not now: nothing typed is lost.
    expect(fieldWithText('Sepia'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets("Settings says whose Pro decides in a shared inventory "
      "without the owner's", (tester) async {
    final family = await _Family.create(tester, memberPro: true);
    final app = family.app;
    await app.launch(tester);
    await family.invite(tester, SharePermission.readWrite);
    await tapAndSettle(tester, find.byKey(const ValueKey('join')));
    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
    expect(find.text('Free version'), findsOneWidget);
    expect(find.text("In Alex's inventory, their Pro decides"), findsOneWidget);
    expect(find.byKey(const ValueKey('unlock-pro')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('cancelling an invitation changes nothing', (tester) async {
    final family = await _Family.create(tester);
    final app = family.app;
    await app.launch(tester);
    await showProducts(tester);

    await family.invite(tester, SharePermission.readWrite);
    await tapAndSettle(tester, find.text('Cancel'));
    expect(find.text('Sepia'), findsOneWidget);
    expect(await app.services.sync.membership(), isNull);
    await app.close(tester);
  }, variant: ios);

  testWidgets('View only shows the inventory with nothing that changes it', (
    tester,
  ) async {
    final family = await _Family.create(tester);
    final app = family.app;
    await app.launch(tester);
    await showProducts(tester);

    await family.invite(tester, SharePermission.readOnly);
    expect(
      find.textContaining('You can view it but not change it.'),
      findsOneWidget,
    );
    // Bringing your products in is for Can make changes only.
    expect(find.byKey(const ValueKey('join-and-add')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('join')));

    expect(find.text('Arnica montana'), findsOneWidget);
    expect(find.byKey(const ValueKey('add')), findsNothing);
    expect(find.byKey(const ValueKey('select')), findsNothing);
    // Why + is gone: the line under the title, which opens Settings.
    expect(find.text('Shared with you · View only'), findsOneWidget);
    // Title and line start at the page's left edge, as iOS sets them.
    final title = find.descendant(
      of: find.byType(AppBar),
      matching: find.text('Inventory'),
    );
    expect(tester.getTopLeft(title).dx, lessThan(40));
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('shared-line'))).dx,
      tester.getTopLeft(title).dx,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('shared-line')));
    await reveal(tester, find.byKey(const ValueKey('shared-inventory-row')));
    expect(find.byKey(const ValueKey('shared-inventory-row')), findsOneWidget);
    await goBack(tester);

    // Press and hold opens the product rather than its menu.
    await tester.longPress(find.text('Arnica montana'));
    await settle(tester);
    expect(find.byKey(const ValueKey('edit')), findsNothing);
    expect(find.byKey(const ValueKey('delete')), findsNothing);
    expect(find.text('No location · 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('quantity-plus-0')), findsNothing);
    expect(find.byKey(const ValueKey('detail-list')), findsNothing);
    await goBack(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
    await reveal(tester, find.byKey(const ValueKey('shared-inventory-row')));
    expect(find.text('Shared with you · View only'), findsOneWidget);
    expect(find.byKey(const ValueKey('import-row')), findsNothing);
    await goBack(tester);

    // The Locations tab has nothing to add or change either.
    await tapAndSettle(tester, find.text('Locations'));
    expect(find.byKey(const ValueKey('new-place')), findsNothing);
    expect(find.byKey(const ValueKey('add-kit')), findsNothing);
    // Nor To Buy.
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-reorder')));
    expect(find.byKey(const ValueKey('add-to-buy')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('View only: holding a condition offers Collapse All, not '
      'Rename or Move Under', (tester) async {
    final family = await _Family.create(tester, withGuide: true);
    final app = family.app;
    await app.launch(tester);
    await family.invite(tester, SharePermission.readOnly);
    await tapAndSettle(tester, find.byKey(const ValueKey('join')));
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tester.longPress(
      find.byKey(const ValueKey('condition-heading-fever')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('condition-rename')), findsNothing);
    expect(find.byKey(const ValueKey('condition-move')), findsNothing);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('conditions-close-all')),
    );
    expect(find.byKey(const ValueKey('protocol-f')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('the owner sees who they share with, and opens Apple\'s '
      'sharing screen from Settings', (tester) async {
    final family = await _Family.create(tester);
    final app = family.app;
    final member = FakeCloud(world: app.cloud.world, accountId: 'kim');
    app.cloud.invite(member, SharePermission.readOnly);
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
    await reveal(tester, find.byKey(const ValueKey('share-row')));
    expect(find.text('Shared with 1 person'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('share-row')));
    expect(app.cloud.presented, 1);

    // Deleting everything warns that it goes for them too.
    await tapAndSettle(tester, find.byKey(const ValueKey('delete-all-data')));
    expect(
      find.textContaining('Also for the person you share it with.'),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.text('Cancel'));
    await app.close(tester);
  }, variant: ios);

  testWidgets('a member opening a backup is told it restores only in '
      'their own inventory, and the shared one is untouched', (tester) async {
    final family = await _Family.create(tester);
    final app = family.app;
    await app.launch(tester);
    await family.invite(tester, SharePermission.readWrite);
    await tapAndSettle(tester, find.byKey(const ValueKey('join')));

    late List<int> bytes;
    await tester.runAsync(() async {
      final other = TestApp.create();
      await other.repo.saveProduct(testProduct('x', 'Thuja'));
      final service = BackupService(other.repo);
      bytes = service.encode(await service.current());
    });
    (app.services.openedFiles as FakeOpenedFiles).openFile(
      OpenedFile(backupExtension, bytes),
    );
    await settle(tester);
    expect(
      find.text('A backup can be restored only in your own inventory.'),
      findsOneWidget,
    );
    expect(find.text('Replace everything?'), findsNothing);
    await showProducts(tester);
    expect(find.text('Arnica montana'), findsOneWidget);
    expect(find.text('Thuja'), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('when the owner stops sharing, Settings says why the '
      'inventory changed', (tester) async {
    final family = await _Family.create(tester);
    final app = family.app;
    await app.launch(tester);
    await family.invite(tester, SharePermission.readWrite);
    await tapAndSettle(tester, find.byKey(const ValueKey('join')));

    family.owner.stopSharing();
    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
    await tapAndSettle(tester, find.byKey(const ValueKey('sync-row')));
    await reveal(tester, find.byKey(const ValueKey('share-ended')));
    expect(find.text('Sharing ended'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('share-ended')));
    expect(find.byKey(const ValueKey('share-ended')), findsNothing);
    await goBack(tester);
    await showProducts(tester);
    expect(find.text('Sepia'), findsOneWidget);
    expect(find.text('Arnica montana'), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a view-only member sees the protocols and guides, runs a '
      'guide, and changes nothing', (tester) async {
    final family = await _Family.create(tester, withGuide: true);
    final app = family.app;
    await app.launch(tester);
    await family.invite(tester, SharePermission.readOnly);
    await tapAndSettle(tester, find.byKey(const ValueKey('join')));
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(sectionHeading('Fever'), findsOneWidget);
    expect(find.byKey(const ValueKey('protocols-add-menu')), findsNothing);

    // Select can share them, not delete them.
    await tapAndSettle(tester, find.byKey(const ValueKey('protocols-select')));
    expect(find.byKey(const ValueKey('share-several-send')), findsOneWidget);
    expect(find.byKey(const ValueKey('select-delete')), findsNothing);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('share-several-cancel')),
    );

    // The guide runs; nothing changes it.
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
    expect(find.text('What is the cough like?'), findsOneWidget);
    expect(find.byKey(const ValueKey('guide-edit')), findsNothing);
    expect(find.byKey(const ValueKey('guide-favorite')), findsNothing);
    await tapAndSettle(tester, find.text('Loose and rattling'));
    expect(find.text('YOUR GUIDE RECOMMENDS'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-back')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-close')));
    expect(sectionHeading('Fever'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('joining closes a form left open, so nothing it loaded from '
      "your own inventory is saved into the owner's", (tester) async {
    final family = await _Family.create(tester);
    final app = family.app;
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('add')));
    await enter(tester, fieldIn(const ValueKey('name')), 'Thuja');
    await family.invite(tester, SharePermission.readWrite);
    await tapAndSettle(tester, find.byKey(const ValueKey('join')));
    expect(find.byKey(const ValueKey('save')), findsNothing);
    expect(find.text('Arnica montana'), findsOneWidget);
    expect(find.text('Sepia'), findsNothing);
    await tester.runAsync(family.ownerSync.syncNow);
    expect(
      family.owner.world.zones['alex']!.records.keys,
      isNot(contains('Product:s')),
    );
    await app.close(tester);
  }, variant: ios);
}
