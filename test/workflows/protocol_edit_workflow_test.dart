import 'package:aurum/domain/protocol.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';
import 'protocols_workflow_test.dart' show launchWithProtocols, protocol;

Protocol _written() => Protocol(
  id: 'w',
  conditions: const ['Flu'],
  lines: [
    ProtocolLine(
      steps: [
        ProtocolStep.written(
          'Bryonia 30 2D',
          remedies: [StepRemedy.read('Bryonia 30')],
        ),
      ],
    ),
  ],
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

Future<void> _edit(WidgetTester tester, String id) async {
  await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
  await tapAndSettle(tester, find.byKey(ValueKey('protocol-$id')));
  await tapAndSettle(tester, find.byKey(const ValueKey('edit-protocol')));
}

void main() {
  testWidgets('Edit: change a remedy Aurum filled in, give a line its own '
      'heading and note, and add text', (tester) async {
    final app = await launchWithProtocols(tester, protocols: [_written()]);
    await _edit(tester, 'w');

    // Change remedy…: search every remedy; the potency stays.
    await tapAndSettle(tester, find.text('Bryonia alba 30C'));
    await tapAndSettle(tester, find.byKey(const ValueKey('change-remedy')));
    await enter(
      tester,
      find.byKey(const ValueKey('pick-remedy-search')),
      'rhus tox',
    );
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('pick-Rhus toxicodendron')),
    );
    expect(find.text('Rhus toxicodendron 30C'), findsOneWidget);

    // One line has no name and no ⋯; Multi-line brings both.
    expect(find.byKey(const ValueKey('line-menu-0')), findsNothing);
    // One line: no notes of its own (the protocol's Notes cover it).
    expect(find.byKey(const ValueKey('add-instructions-0')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('multi-line')));
    await tapAndSettle(tester, find.byKey(const ValueKey('add-line')));
    expect(find.text('1st line'), findsOneWidget);

    // With two lines, a line has notes of its own.
    await reveal(tester, find.byKey(const ValueKey('add-instructions-0')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('add-instructions-0')),
    );
    await enter(
      tester,
      fieldIn(const ValueKey('line-note-0')),
      'Next line if no change in 2 days',
    );
    await reveal(tester, find.byKey(const ValueKey('line-menu-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('line-menu-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('line-rename')));
    // The rename dialog's field, the newest on screen.
    await tester.enterText(find.byType(EditableText).last, 'Acute');
    await tapAndSettle(tester, find.text('Save').last);
    expect(find.text('Acute'), findsOneWidget);
    // A name can be taken off again, back to "1st line".
    await tapAndSettle(tester, find.byKey(const ValueKey('line-menu-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('line-unname')));
    expect(find.text('Acute'), findsNothing);
    expect(find.text('1st line'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('line-menu-0')));
    expect(find.byKey(const ValueKey('line-unname')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('line-rename')));
    await tester.enterText(find.byType(EditableText).last, 'Acute');
    await tapAndSettle(tester, find.text('Save').last);

    // A written line takes more text, not If or Next.
    expect(find.byKey(const ValueKey('add-if-0')), findsNothing);
    await reveal(tester, find.byKey(const ValueKey('add-text-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('add-text-0')));
    await enter(
      tester,
      fieldIn(const ValueKey('step-text-0-1')),
      'Then Arnica 200C once',
    );
    expect(find.text('Arnica montana 200C'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    final saved = (await app.repo.protocol('w'))!;
    final line = saved.lines.single;
    expect(line.label, 'Acute');
    expect(line.note, 'Next line if no change in 2 days');
    expect(saved.lineHeading(0), 'Acute');
    expect(line.steps.map((s) => s.text), [
      'Bryonia 30 2D',
      'Then Arnica 200C once',
    ]);
    expect(saved.remedies.map((r) => r.label), [
      'Rhus toxicodendron 30C',
      'Arnica montana 200C',
    ]);
    expect(
      line.steps.first.remedies.single.written,
      'Bryonia 30',
      reason: 'what was written is kept',
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets('Also called: other names added like tags, under More '
      'details; shown small on the protocol, shared by every protocol for the '
      'condition, found by search, never headings of their own', (
    tester,
  ) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        _written(),
        protocol('o', 'Flu', [
          ['Gelsemium 30C'],
        ], name: 'Dr Lee').copyWith(source: () => 'The Flu Book'),
      ],
    );
    await _edit(tester, 'w');
    await reveal(tester, find.byKey(const ValueKey('more-details')));
    await tapAndSettle(tester, find.byKey(const ValueKey('more-details')));
    final aka = find.byKey(const ValueKey('protocol-also-called'));
    await reveal(tester, aka);
    expect(
      find.text('Searchable. Shared by all Flu protocols.'),
      findsOneWidget,
    );
    // A pasted list becomes one name each.
    await tester.enterText(
      find.descendant(of: aka, matching: find.byType(TextField)),
      'Grippe, Influenza',
    );
    await tapAndSettle(
      tester,
      find.descendant(of: aka, matching: find.byTooltip('Add name')),
    );
    await tapAndSettle(tester, find.text('Done'));
    // The row lists them.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('more-details')),
        matching: find.text('Grippe, Influenza'),
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    expect((await app.repo.protocol('w'))!.alsoCalled, ['Grippe', 'Influenza']);
    expect(
      (await app.repo.protocol('o'))!.alsoCalled,
      ['Grippe', 'Influenza'],
      reason: 'they belong to the condition',
    );
    expect(find.text('Also called Grippe, Influenza'), findsOneWidget);
    await tapAndSettle(tester, find.byType(BackButton).first);

    expect(sectionHeading('Grippe'), findsNothing, reason: 'not a heading');
    expect(sectionHeading('Flu'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('protocol-search')),
      'grippe',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('protocol-w')), findsOneWidget);
    expect(find.byKey(const ValueKey('protocol-o')), findsOneWidget);

    // The source sits small above the title; a second source an older
    // version kept sits at the bottom, labelled.
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-o')));
    expect(find.text('Protocol · Dr Lee'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('protocol-title'))).data,
      'Flu',
    );
    await reveal(tester, find.byKey(const ValueKey('protocol-source-view')));
    expect(find.text('The Flu Book'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a product lists the protocols with its remedy and potency, '
      'and any potency; another potency is not listed', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('a', 'Cough', [
          ['Bryonia 200C'],
        ]),
        protocol('b', 'Flu', [
          ['Bryonia'],
        ]),
        protocol('c', 'Fever', [
          ['Bryonia 30C'],
        ]),
      ],
    );
    await app.repo.saveProduct(
      testProduct('p', 'Bryonia alba', potency: '200C'),
    );
    await settle(tester);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('remedy-Bryonia alba')),
    );
    if (find.byKey(const ValueKey('product-p')).evaluate().isNotEmpty) {
      await tapAndSettle(tester, find.byKey(const ValueKey('product-p')));
    }
    await reveal(tester, find.byKey(const ValueKey('in-protocol-a')));
    expect(sectionHeading('In protocols'), findsOneWidget);
    expect(find.byKey(const ValueKey('in-protocol-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('in-protocol-b')), findsOneWidget);
    expect(find.text('Any potency'), findsOneWidget);
    expect(find.byKey(const ValueKey('in-protocol-c')), findsNothing);

    await tapAndSettle(tester, find.byKey(const ValueKey('in-protocol-a')));
    expect(find.byKey(const ValueKey('protocol-title')), findsOneWidget);
    expect(find.text('Cough'), findsWidgets);
    await app.close(tester);
  }, variant: ios);

  testWidgets('protocol tags: suggested from products, and a tag filter on '
      'the Protocols list', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('a', 'Cough', [
          ['Bryonia 30C'],
        ]),
        protocol('b', 'Flu', [
          ['Gelsemium 30C'],
        ]),
      ],
    );
    await app.repo.saveProduct(
      testProduct(
        'p',
        'Arnica montana',
        potency: '30C',
      ).copyWith(tags: const ['travel']),
    );
    await _edit(tester, 'a');
    // The tag used on a product is offered here too.
    await reveal(tester, find.byKey(const ValueKey('protocol-tags')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-tags')));
    await tapAndSettle(tester, find.widgetWithText(ActionChip, 'travel'));
    await tapAndSettle(tester, find.text('Done'));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('protocol-tags')),
        matching: find.text('travel'),
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    expect((await app.repo.protocol('a'))!.tags, ['travel']);
    await goBack(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-filter')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('protocol-tag-travel')),
    );
    expect(find.text('For protocols and guides.'), findsOneWidget);
    await tapAndSettle(tester, find.text('Done'));
    expect(find.text('Filter · 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('protocol-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('protocol-b')), findsNothing);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('protocol-filter-clear')),
    );
    expect(find.byKey(const ValueKey('protocol-b')), findsOneWidget);

    // Clear in the sheet takes every tag off.
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-filter')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('protocol-tag-travel')),
    );
    // The sheet's Clear, over the list's own.
    await tapAndSettle(tester, find.text('Clear').last);
    await tapAndSettle(tester, find.text('Done'));
    expect(find.text('Filter'), findsOneWidget);
    expect(find.byKey(const ValueKey('protocol-b')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Multi-line: off by default; on, even with one line, it is '
      'headed 1st line and offers the next; Add another starts one for the '
      'same condition', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('f', 'Fever', [
          ['Belladonna 30C'],
        ]),
      ],
    );
    await _edit(tester, 'f');
    expect(find.text('Multi-line protocol'), findsOneWidget);
    expect(find.text('Lines tried in order, e.g. Banerji.'), findsOneWidget);
    expect(find.byKey(const ValueKey('add-line')), findsNothing);
    expect(find.text('1st line'), findsNothing);

    await tapAndSettle(tester, find.byKey(const ValueKey('multi-line')));
    expect(find.text('1st line'), findsOneWidget);
    await reveal(tester, find.byKey(const ValueKey('add-line')));
    expect(find.text('Add 2nd line'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    final saved = (await app.repo.protocol('f'))!;
    expect(saved.isMultiLine, isTrue);
    expect(saved.lines, hasLength(1));
    // Shown as a line of its own, with no tabs for one line.
    expect(find.text('1st line'), findsOneWidget);
    expect(find.text('Tried in order: the next if no change.'), findsNothing);

    // Add another for Fever: For is filled in.
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-menu')));
    await tapAndSettle(tester, find.byKey(const ValueKey('add-another')));
    expect(find.text('New protocol'), findsOneWidget);
    expect(
      tester
          .widget<EditableText>(fieldIn(const ValueKey('protocol-for')))
          .controller
          .text,
      'Fever',
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets('Multi-line off with three lines asks first: Cancel keeps '
      'them; Remove keeps the 1st line only', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('f', 'Fever', [
          ['Belladonna 200C'],
          ['Bryonia 30C'],
          ['Gelsemium 30C'],
        ]).copyWith(favorite: true),
      ],
    );
    await _edit(tester, 'f');
    expect(
      tester
          .widget<SwitchListTile>(find.byKey(const ValueKey('multi-line')))
          .value,
      isTrue,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('multi-line')));
    expect(find.text('Keep only the 1st line?'), findsOneWidget);
    expect(
      find.text('The 2nd and 3rd lines will be removed from this protocol.'),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.text('Cancel').last);
    // Further down the editor: all three lines are still there.
    await reveal(tester, find.text('3rd line'));
    expect(find.text('3rd line'), findsOneWidget);
    await reveal(tester, find.byKey(const ValueKey('multi-line')));

    await tapAndSettle(tester, find.byKey(const ValueKey('multi-line')));
    await tapAndSettle(tester, find.text('Remove 2 lines'));
    expect(find.text('2nd line'), findsNothing);
    expect(find.text('1st line'), findsNothing, reason: 'off: no heading');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    final saved = (await app.repo.protocol('f'))!;
    expect(saved.isMultiLine, isFalse);
    expect(saved.remedies.single.label, 'Belladonna 200C');
    expect(saved.favorite, isTrue, reason: 'editing keeps the star');
    await app.close(tester);
  }, variant: ios);
}
