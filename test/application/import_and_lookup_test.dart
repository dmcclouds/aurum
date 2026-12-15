import 'dart:convert';

import 'package:aurum/application/csv_import.dart';
import 'package:aurum/application/inventory_service.dart';
import 'package:aurum/domain/csv_codec.dart';
import 'package:aurum/domain/location.dart';
import 'package:aurum/infrastructure/open_fda_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/fakes.dart';

void main() {
  group('prepareImport', () {
    test('matches existing places by name and creates new ones once', () async {
      final clock = TestClock();
      final (repo, db) = memoryRepository(clock);
      addTearDown(db.close);
      final service = InventoryService(repo, isPro: () => true);
      final office = await service.createLocation(name: 'Office');

      final parsed = parseProductsCsv(
        'Name,Potency,Location,Slot\n'
        'Arnica montana,30C,office > Case B,3\n'
        'Belladonna,30C,Office > Case B,7\n'
        'Sepia,30C,Kitchen,\n',
      );
      final prepared = await prepareImport(
        parsed.rows,
        service: service,
        existingLocations: await repo.locations(),
        now: clock.now,
      );

      final tree = LocationTree(await repo.locations());
      expect(tree.all, hasLength(3));
      final caseB = tree.childrenOf(office.id).single;
      expect(caseB.name, 'Case B');
      // Given slots, the new place becomes a case big enough for them.
      expect(caseB.slotCount, 7);
      expect(
        prepared.products.map(
          (p) => (p.places.single.locationId, p.places.single.slot),
        ),
        [
          (caseB.id, 3),
          (caseB.id, 7),
          (tree.roots.firstWhere((l) => l.name == 'Kitchen').id, null),
        ],
      );
      expect(prepared.notes, isEmpty);
    });

    test(
      'a slot an existing place cannot hold is reported, not hidden',
      () async {
        final clock = TestClock();
        final (repo, db) = memoryRepository(clock);
        addTearDown(db.close);
        final service = InventoryService(repo, isPro: () => true);
        await service.createLocation(name: 'Shelf');

        final prepared = await prepareImport(
          parseProductsCsv('Name,Location,Slot\nSepia,Shelf,4\n').rows,
          service: service,
          existingLocations: await repo.locations(),
          now: clock.now,
        );
        expect(prepared.products.single.places.single.slot, isNull);
        expect(prepared.notes.single, contains('slot 4'));
      },
    );
  });

  group('OpenFdaClient', () {
    test('tries each NDC split until one matches', () async {
      final asked = <String>[];
      final client = OpenFdaClient(
        client: MockClient((request) async {
          final search = request.url.queryParameters['search']!;
          asked.add(search);
          if (!search.contains('06960-105-12')) {
            return http.Response('{"error":{"code":"NOT_FOUND"}}', 404);
          }
          return http.Response(
            jsonEncode({
              'results': [
                {
                  'brand_name': 'Arnica montana',
                  'labeler_name': 'Boiron',
                  'active_ingredients': [
                    {'name': 'ARNICA MONTANA', 'strength': '30 [hp_C]/1'},
                  ],
                },
              ],
            }),
            200,
          );
        }),
      );
      final draft = await client.lookUp('306960105120');
      expect(draft?.name, 'Arnica montana');
      expect(draft?.potency?.label, '30C');
      expect(draft?.barcode, '306960105120');
      expect(asked, hasLength(2));
    });

    test('an unreachable directory is simply "not found"', () async {
      final client = OpenFdaClient(
        client: MockClient((_) async => throw http.ClientException('offline')),
      );
      expect(await client.lookUp('306960105120'), isNull);
    });

    test('a barcode that is not a drug code is never sent', () async {
      var calls = 0;
      final client = OpenFdaClient(
        client: MockClient((_) async {
          calls++;
          return http.Response('{}', 404);
        }),
      );
      expect(await client.lookUp('012345678905'), isNull);
      expect(calls, 0);
    });
  });
}
