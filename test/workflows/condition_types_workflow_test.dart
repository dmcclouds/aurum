import 'package:aurum/domain/protocol.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';
import 'protocols_workflow_test.dart' show launchWithProtocols, protocol;

Protocol _for(String id, String condition, {String? source, String? ref}) =>
    protocol(id, condition, [
      ['Drosera 30C'],
    ], source: source).copyWith(reference: () => ref);

List<String?> _texts(WidgetTester tester, String id) => tester
    .widgetList<Text>(
      find.descendant(
        of: find.byKey(ValueKey('protocol-$id')),
        matching: find.byType(Text),
      ),
    )
    .map((t) => t.data)
    .toList();

void main() {
  testWidgets('types: under its condition each row is named by its type, '
      'its source · reference under it; closed, a condition shows its '
      'types on one line, and stays closed; a search opens everything', (
    tester,
  ) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        _for('a', 'Cough › Gagging', source: 'Allergic (5)'),
        _for('b', 'Cough › Gagging', source: 'Banerji', ref: 'p. 18'),
        _for('c', 'Cough › Phlegm', source: 'Banerji'),
        _for('d', 'Fever', source: 'Lee'),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(sectionHeading('Cough'), findsOneWidget);
    // Not a heading of its own: a type sits under its condition.
    expect(sectionHeading('Cough › Gagging'), findsNothing);
    expect(_texts(tester, 'b'), ['Gagging', 'Banerji · p. 18']);
    expect(_texts(tester, 'a'), ['Gagging', 'Allergic (5)']);
    // No type: named by its condition, as every row is, its source under.
    expect(_texts(tester, 'd'), ['Fever', 'Lee']);
    // Two of one type sit together, by source.
    final aY = tester.getTopLeft(find.byKey(const ValueKey('protocol-a'))).dy;
    final bY = tester.getTopLeft(find.byKey(const ValueKey('protocol-b'))).dy;
    final cY = tester.getTopLeft(find.byKey(const ValueKey('protocol-c'))).dy;
    expect(aY < bY && bY < cY, isTrue);

    await tapAndSettle(tester, sectionHeading('Cough'));
    expect(find.byKey(const ValueKey('protocol-b')), findsNothing);
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const ValueKey('condition-types-cough')),
              matching: find.byType(Text),
            ),
          )
          .data,
      'Gagging · Phlegm',
    );
    expect(find.byKey(const ValueKey('protocol-d')), findsOneWidget);
    expect(await app.repo.setting('protocols.open'), '{"cough":false}');

    await enter(tester, fieldIn(const ValueKey('protocol-search')), 'phlegm');
    expect(find.byKey(const ValueKey('protocol-c')), findsOneWidget);
    await enter(tester, fieldIn(const ValueKey('protocol-search')), '');
    expect(find.byKey(const ValueKey('protocol-c')), findsNothing);
    await tapAndSettle(tester, sectionHeading('Cough'));
    expect(find.byKey(const ValueKey('protocol-c')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('with more than 10 conditions, they start closed', (
    tester,
  ) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        for (var i = 0; i < 11; i++)
          _for('p$i', 'Condition ${'$i'.padLeft(2, '0')}'),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(sectionHeading('Condition 00'), findsOneWidget);
    expect(find.byKey(const ValueKey('protocol-p0')), findsNothing);
    await tapAndSettle(tester, sectionHeading('Condition 00'));
    expect(find.byKey(const ValueKey('protocol-p0')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('the editor: a Type for the condition, the ones it has '
      'offered and narrowed as typed; saved as Cough › Phlegm, and read '
      'back into the two boxes', (tester) async {
    final app = await launchWithProtocols(
      tester,
      pro: true,
      protocols: [
        _for('a', 'Cough › Gagging', source: 'Banerji'),
        _for('c', 'Cough › Phlegm', source: 'Banerji'),
        _for('d', 'Fever', source: 'Lee'),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('protocols-add-menu')),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-protocol')));
    expect(find.byKey(const ValueKey('type-chip-Gagging')), findsNothing);
    await enter(tester, fieldIn(const ValueKey('protocol-for')), 'Cough');
    expect(find.byKey(const ValueKey('type-chip-Gagging')), findsOneWidget);
    expect(find.byKey(const ValueKey('type-chip-Phlegm')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('protocol-type-of'))).data,
      'Cough › ',
    );
    await enter(tester, fieldIn(const ValueKey('protocol-type')), 'Ph');
    expect(find.byKey(const ValueKey('type-chip-Gagging')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('type-chip-Phlegm')));
    expect(fieldWithText('Phlegm'), findsOneWidget);
    await enter(tester, fieldIn(const ValueKey('remedy-entry-0-0')), 'arn 200');
    await tapAndSettle(tester, find.byKey(const ValueKey('add-remedy-0-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    final saved = (await app.repo.protocols()).where(
      (p) => !['a', 'c', 'd'].contains(p.id),
    );
    expect(saved.single.conditions, ['Cough › Phlegm']);

    // Editing one with a type: the condition in its box, the type in Type.
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-a')));
    await tapAndSettle(tester, find.byKey(const ValueKey('edit-protocol')));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('protocol-for')),
        matching: fieldWithText('Cough'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('protocol-type')),
        matching: fieldWithText('Gagging'),
      ),
      findsOneWidget,
    );
    // A type of a type is refused, and said why.
    await enter(
      tester,
      fieldIn(const ValueKey('protocol-type')),
      'Dry › Night',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    expect(find.textContaining('Only one ›'), findsOneWidget);
    expect((await app.repo.protocol('a'))!.conditions, ['Cough › Gagging']);
    await app.close(tester);
  }, variant: ios);

  testWidgets('press and hold a condition: Rename on every protocol under '
      'it, types kept, with Undo; Move Under makes it a type of another; one '
      'with types of its own cannot move, and says why', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        _for('a', 'Cough › Gagging'),
        _for('b', 'Cough'),
        _for('d', 'Colds'),
        _for('e', 'Colds and Flu'),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tester.longPress(
      find.byKey(const ValueKey('condition-heading-cough')),
    );
    await tester.pumpAndSettle();
    final move = tester.widget<ListTile>(
      find.byKey(const ValueKey('condition-move')),
    );
    expect(move.enabled, isFalse);
    expect(find.text('Unavailable when it has types'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('condition-rename')));
    await enter(tester, fieldWithText('Cough'), 'Chest cough');
    await tapAndSettle(tester, find.text('Rename'));
    expect((await app.repo.protocol('a'))!.conditions, [
      'Chest cough › Gagging',
    ]);
    expect((await app.repo.protocol('b'))!.conditions, ['Chest cough']);
    expect(sectionHeading('Chest cough'), findsOneWidget);
    await tapAndSettle(tester, find.text('Undo'));
    expect((await app.repo.protocol('a'))!.conditions, ['Cough › Gagging']);
    expect((await app.repo.protocol('b'))!.conditions, ['Cough']);

    await tester.longPress(
      find.byKey(const ValueKey('condition-heading-colds')),
    );
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.byKey(const ValueKey('condition-move')));
    expect(find.text('Colds and Flu › Colds'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('move-under-colds and flu')),
    );
    expect((await app.repo.protocol('d'))!.conditions, [
      'Colds and Flu › Colds',
    ]);
    expect(sectionHeading('Colds'), findsNothing);
    expect(_texts(tester, 'd').first, 'Colds');
    await app.close(tester);
  }, variant: ios);

  testWidgets('every row is titled by what it is for: one with no type, '
      'beside types or alone, is named by its condition, its source under '
      'it; one for no condition is named by its source', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        _for('plain', 'Colds and Flu', source: 'Banerji', ref: 'p. 3'),
        _for('colds', 'Colds and Flu › Colds', source: 'Banerji'),
        _for('first', 'Colds and Flu › First Sign', source: 'Lee'),
        _for('alone', 'Bursitis', source: 'Banerji'),
        _for('none', 'x', source: 'My notes').copyWith(conditions: const []),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(_texts(tester, 'plain'), ['Colds and Flu', 'Banerji · p. 3']);
    expect(_texts(tester, 'colds'), ['Colds', 'Banerji']);
    expect(_texts(tester, 'first'), ['First Sign', 'Lee']);
    // The plain one first, its types under it.
    final plainY = tester
        .getTopLeft(find.byKey(const ValueKey('protocol-plain')))
        .dy;
    final coldsY = tester
        .getTopLeft(find.byKey(const ValueKey('protocol-colds')))
        .dy;
    expect(plainY < coldsY, isTrue);
    // Alone under its heading, named the same way.
    expect(_texts(tester, 'alone'), ['Bursitis', 'Banerji']);
    // Under Other, with no condition, its source tells it apart.
    await reveal(tester, find.byKey(const ValueKey('protocol-none')));
    expect(_texts(tester, 'none'), ['My notes']);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Collapse All and Expand All, at the end of the Filter row, '
      'close and open every condition, remembered; holding a heading '
      'offers only what is about it; no ⋯ beside it', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [_for('a', 'Cough › Gagging'), _for('b', 'Fever')],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(find.byIcon(Icons.more_horiz), findsNothing);
    final fold = find.byKey(const ValueKey('conditions-fold'));
    expect(
      find.descendant(of: fold, matching: find.text('Collapse All')),
      findsOneWidget,
    );
    await tapAndSettle(tester, fold);
    expect(find.byKey(const ValueKey('protocol-a')), findsNothing);
    expect(find.byKey(const ValueKey('protocol-b')), findsNothing);
    expect(
      await app.repo.setting('protocols.open'),
      '{"cough":false,"fever":false}',
    );
    // One open is enough for Collapse All.
    await tapAndSettle(tester, sectionHeading('Fever'));
    expect(
      find.descendant(of: fold, matching: find.text('Collapse All')),
      findsOneWidget,
    );
    await tapAndSettle(tester, fold);
    expect(
      find.descendant(of: fold, matching: find.text('Expand All')),
      findsOneWidget,
    );
    await tapAndSettle(tester, fold);
    expect(find.byKey(const ValueKey('protocol-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('protocol-b')), findsOneWidget);

    await tester.longPress(
      find.byKey(const ValueKey('condition-heading-fever')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('condition-rename')), findsOneWidget);
    expect(find.text('Expand All'), findsNothing);
    expect(find.text('Collapse All'), findsOneWidget); // the row's, behind
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    // A search shows everything found open: nothing to fold.
    await enter(tester, fieldIn(const ValueKey('protocol-search')), 'fever');
    expect(fold, findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('with one condition, no Collapse All', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [_for('b', 'Fever')],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(find.byKey(const ValueKey('conditions-fold')), findsNothing);
    await app.close(tester);
  }, variant: ios);
}
