import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

void main() {
  testWidgets('create a case, see its empty slots, fill one from the grid', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Add a place'));
    expect(find.text('Located in'), findsOneWidget);
    expect(find.text('Nowhere (top level)'), findsOneWidget);
    await enter(tester, fieldIn(const ValueKey('place-name')), 'Case B');
    await tapAndSettle(tester, find.byKey(const ValueKey('place-is-case')));
    await enter(tester, fieldIn(const ValueKey('place-slots')), '12');
    await tapAndSettle(tester, find.text('Save'));

    final caseB = (await app.repo.locations()).single;
    expect(caseB.slotCount, 12);

    await tapAndSettle(tester, find.text('Case B'));
    expect(find.text('12 of 12 slots free · 0 products'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('slot-5')));
    await enter(tester, fieldIn(const ValueKey('name')), 'Sepia');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    final sepia = (await app.repo.products()).single;
    expect(sepia.locationId, caseB.id);
    expect(sepia.slot, 5);
    expect(find.text('11 of 12 slots free · 1 product'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('save a case as a template and fill another case from it', (
    tester,
  ) async {
    final app = TestApp.create(pro: true);
    final service = app.services.inventory;
    final caseA = await service.createLocation(name: 'Case A', slotCount: 4);
    await service.createLocation(name: 'Case C', slotCount: 4);
    await app.repo.saveProducts([
      testProduct(
        '1',
        'Arnica montana',
        potency: '30C',
        locationId: caseA.id,
        slot: 1,
      ),
      testProduct(
        '2',
        'Belladonna',
        potency: '30C',
        locationId: caseA.id,
        slot: 2,
      ),
    ]);
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Case A'));
    await tapAndSettle(tester, find.byKey(const ValueKey('place-menu')));
    await tapAndSettle(tester, find.text('Save as template'));
    await enter(tester, find.byType(EditableText).last, 'Travel');
    await tapAndSettle(tester, find.text('Save').last);
    expect((await app.repo.templates()).single.slots, hasLength(2));

    await goBack(tester);
    await tapAndSettle(tester, find.text('Case C'));
    await tapAndSettle(tester, find.byKey(const ValueKey('place-menu')));
    await tapAndSettle(tester, find.text('Fill from a template'));
    await tapAndSettle(tester, find.text('Travel'));

    final inC =
        (await app.repo.products())
            .where((p) => p.locationId != caseA.id)
            .toList()
          ..sort((a, b) => a.slot!.compareTo(b.slot!));
    expect(inC.map((p) => '${p.slot} ${p.title}'), [
      '1 Arnica montana 30C',
      '2 Belladonna 30C',
    ]);
    await app.close(tester);
  }, variant: ios);

  testWidgets('deleting a place moves what it held up a level', (tester) async {
    final app = TestApp.create();
    final service = app.services.inventory;
    final office = await service.createLocation(name: 'Office');
    final cabinet = await service.createLocation(
      name: 'Cabinet',
      parentId: office.id,
    );
    await app.repo.saveProduct(
      testProduct('a', 'Sepia', locationId: cabinet.id),
    );
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Office'));
    await tapAndSettle(tester, find.text('Cabinet'));
    await tapAndSettle(tester, find.byKey(const ValueKey('place-menu')));
    await tapAndSettle(tester, find.text('Delete place'));
    expect(
      find.text(
        'It holds 1 product. Delete everything, or keep the contents in Office?',
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('delete-place-only')));

    expect((await app.repo.product('a'))!.locationId, office.id);
    expect(find.text('Office'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('deleting a place with everything in it deletes the places and '
      'products inside, and nothing else', (tester) async {
    final app = TestApp.create();
    final service = app.services.inventory;
    final kit = await service.createLocation(name: 'Kit');
    final pocket = await service.createLocation(
      name: 'Pocket',
      parentId: kit.id,
    );
    final drawer = await service.createLocation(name: 'Drawer');
    await app.repo.saveProducts([
      testProduct('a', 'Sepia', locationId: kit.id),
      testProduct('b', 'Arnica montana', locationId: pocket.id),
      testProduct('c', 'Sulphur', locationId: drawer.id),
    ]);
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Kit'));
    await tapAndSettle(tester, find.byKey(const ValueKey('place-menu')));
    await tapAndSettle(tester, find.text('Delete place'));
    expect(
      find.text(
        'It holds 2 products and 1 place. Delete everything, or keep the '
        'contents with no place?',
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('delete-everything')));

    expect((await app.repo.products()).map((p) => p.id), ['c']);
    expect((await app.repo.locations()).map((l) => l.id), [drawer.id]);
    await app.close(tester);
  }, variant: ios);

  testWidgets('cancelling the delete keeps everything', (tester) async {
    final app = TestApp.create();
    final kit = await app.services.inventory.createLocation(name: 'Kit');
    await app.repo.saveProduct(testProduct('a', 'Sepia', locationId: kit.id));
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Kit'));
    await tapAndSettle(tester, find.byKey(const ValueKey('place-menu')));
    await tapAndSettle(tester, find.text('Delete place'));
    await tapAndSettle(tester, find.text('Cancel').last);

    expect(await app.repo.productCount(), 1);
    expect(await app.repo.locations(), hasLength(1));
    await app.close(tester);
  }, variant: ios);
}
