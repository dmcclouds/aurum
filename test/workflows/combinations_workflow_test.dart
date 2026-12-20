import 'package:aurum/domain/combination_directory.dart';
import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/product.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';
import 'protocols_workflow_test.dart' show launchWithProtocols;

Future<void> _openAdd(TestApp app, WidgetTester tester) async {
  await app.launch(tester);
  await tapAndSettle(tester, find.text('Add a remedy'));
}

Product _combination(
  String id,
  String name,
  List<(String, String)> ingredients,
) => testProduct(id, name).copyWith(
  kind: ProductKind.combination,
  ingredients: [
    for (final (remedy, potency) in ingredients)
      Ingredient(name: remedy, potency: Potency.tryParse(potency)),
  ],
);

/// Whether every suggestion with [single] in it is above every one with
/// [combination].
void _singleFirst(WidgetTester tester, String single, String combination) {
  final singles = find.textContaining(single);
  final combinations = find.textContaining(combination);
  expect(singles, findsWidgets);
  expect(combinations, findsWidgets);
  final lowestSingle = singles
      .evaluate()
      .map((e) => tester.getRect(find.byWidget(e.widget)).bottom)
      .reduce((a, b) => a > b ? a : b);
  final highestCombination = combinations
      .evaluate()
      .map((e) => tester.getRect(find.byWidget(e.widget)).top)
      .reduce((a, b) => a < b ? a : b);
  expect(lowestSingle, lessThanOrEqualTo(highestCombination));
}

void main() {
  testWidgets('remedy suggestions: single remedies before combinations, '
      'known or your own, in the product form and the protocol editor', (
    tester,
  ) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveProduct(
      _combination('c', 'Arnicare Rub', [('Arnica montana', '30C')]),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('protocols-add-menu')),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-protocol')));
    await enter(tester, fieldIn(const ValueKey('remedy-entry-0-0')), 'arni');
    expect(
      find.byKey(const ValueKey('suggestion-Arnica montana')),
      findsOneWidget,
    );
    _singleFirst(tester, 'Arnica montana', 'Arnicare');
    await app.close(tester);
  }, variant: ios);

  testWidgets('the product form, too: Arnica montana before Arnicare', (
    tester,
  ) async {
    final app = TestApp.create();
    await _openAdd(app, tester);
    await enter(tester, fieldIn(const ValueKey('name')), 'arni');
    _singleFirst(tester, 'Arnica montana', 'Arnicare');
    await app.close(tester);
  }, variant: ios);

  testWidgets('typing a known combination fills in its remedies', (
    tester,
  ) async {
    final app = TestApp.create();
    await _openAdd(app, tester);

    await enter(tester, fieldIn(const ValueKey('name')), 'coldc');
    // Its forms differ, so each formula is its own suggestion.
    expect(find.textContaining('ColdCalm · Boiron · Liquid'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.textContaining('ColdCalm · Boiron · Tablets'),
    );
    expect(fieldWithText('Allium cepa'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    await answerNoLocation(tester);

    final saved = (await app.repo.products()).single;
    expect(saved.kind, ProductKind.combination);
    expect(saved.name, 'ColdCalm');
    expect(saved.maker, 'Boiron');
    expect(saved.ingredients.map((i) => i.label), contains('Allium cepa 3C'));
    await app.close(tester);
  }, variant: ios);

  testWidgets('a barcode not found stays in the form: typing ColdCalm fills '
      'it in, and the next scan finds it', (tester) async {
    final app = TestApp.create()..scannedCode = '0306962607609';
    await _openAdd(app, tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('scan')));
    expect(
      find.text('Barcode not found. Enter it once to remember it.'),
      findsOneWidget,
    );

    await enter(tester, fieldIn(const ValueKey('name')), 'coldc');
    await tapAndSettle(
      tester,
      find.textContaining('ColdCalm · Boiron · Tablets'),
    );
    expect(fieldWithText('Allium cepa'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    await answerNoLocation(tester);

    final saved = (await app.repo.products()).single;
    expect(saved.name, 'ColdCalm');
    expect(saved.barcode, '0306962607609');
    expect((await app.repo.barcode('0306962607609'))?.name, 'ColdCalm');
    await app.close(tester);
  }, variant: ios);

  testWidgets('a known combination typed in full offers to fill it in', (
    tester,
  ) async {
    final app = TestApp.create();
    await _openAdd(app, tester);

    await enter(tester, fieldIn(const ValueKey('name')), 'Camilia');
    expect(find.text("Fill in Camilia's 3 remedies"), findsOneWidget);
    // Right under the name, above Potency: where the eye is while typing.
    final offer = tester.getRect(
      find.byKey(const ValueKey('make-combination')),
    );
    expect(
      offer.top,
      greaterThanOrEqualTo(
        tester.getRect(find.byKey(const ValueKey('name'))).bottom,
      ),
    );
    expect(
      offer.bottom,
      lessThanOrEqualTo(
        tester.getRect(find.byKey(const ValueKey('potency'))).top,
      ),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('make-combination')));
    // The name is done with: its suggestions close.
    expect(find.byKey(const ValueKey('suggestion-Camilia')), findsNothing);
    expect(
      FocusManager.instance.primaryFocus?.context?.widget,
      isNot(isA<EditableText>()),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    await answerNoLocation(tester);

    final saved = (await app.repo.products()).single;
    expect(saved.kind, ProductKind.combination);
    expect(saved.maker, 'Boiron');
    expect(saved.ingredients, isNotEmpty);
    await app.close(tester);
  }, variant: ios);

  testWidgets('any other combination needs only its name', (tester) async {
    final app = TestApp.create();
    await _openAdd(app, tester);

    await enter(tester, fieldIn(const ValueKey('name')), 'Grandma Cold Mix');
    expect(find.text('Combination remedy'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('make-combination')));
    expect(find.text('REMEDIES (OPTIONAL)'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    await answerNoLocation(tester);

    final saved = (await app.repo.products()).single;
    expect(saved.kind, ProductKind.combination);
    expect(saved.name, 'Grandma Cold Mix');
    expect(saved.ingredients, isEmpty);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a known remedy name never offers Combination remedy', (
    tester,
  ) async {
    final app = TestApp.create();
    await _openAdd(app, tester);
    await enter(tester, fieldIn(const ValueKey('name')), 'Arnica montana');
    expect(find.byKey(const ValueKey('make-combination')), findsNothing);
    await enter(tester, fieldIn(const ValueKey('name')), 'Arn');
    expect(find.byKey(const ValueKey('make-combination')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('one remedy at several potencies is one row', (tester) async {
    final app = TestApp.create();
    await _openAdd(app, tester);

    await tapAndSettle(tester, find.text('Combination'));
    await enter(tester, fieldIn(const ValueKey('name')), 'Mix');
    await tapAndSettle(tester, find.byKey(const ValueKey('add-ingredient')));
    await enter(
      tester,
      fieldIn(const ValueKey('ingredient-name-0')),
      'Belladonna',
    );
    await enter(
      tester,
      fieldIn(const ValueKey('ingredient-potency-0')),
      '4X, lots',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    // A mistake is shown before anything is asked.
    expect(find.text('Where is it?'), findsNothing);
    expect(
      find.textContaining('Check the potency of Belladonna'),
      findsOneWidget,
    );
    expect(await app.repo.productCount(), 0);

    await enter(
      tester,
      fieldIn(const ValueKey('ingredient-potency-0')),
      '4X, 30X',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    await answerNoLocation(tester);
    final saved = (await app.repo.products()).single;
    expect(saved.ingredients.map((i) => i.label), [
      'Belladonna 4X',
      'Belladonna 30X',
    ]);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a combination says what it is, lists its remedies with '
      'chips, and shows on the page of each remedy in it', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      _combination('c', 'Mix', [
        ('Belladonna', '4X'),
        ('Belladonna', '30X'),
        ('Arnica montana', '6C'),
      ]).copyWith(maker: () => 'Heel'),
      testProduct('a', 'Arnica montana', potency: '30C'),
    ]);
    await app.launch(tester);

    // Remedies lists single remedies; the combination is under
    // Combinations at the end, with its badge, each remedy counted once.
    final combinations = find.byKey(const ValueKey('section-combinations'));
    await reveal(tester, combinations);
    expect(
      find.descendant(of: combinations, matching: find.text('COMBO')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: combinations,
        matching: find.text('Heel · 2 remedies'),
      ),
      findsOneWidget,
    );
    // Each remedy in it has a card: its own bottles filled, the potency
    // only in the combination outlined with a diamond.
    final arnica = find.byKey(const ValueKey('remedy-Arnica montana'));
    await reveal(tester, arnica);
    expect(
      find.descendant(of: arnica, matching: find.text('30C')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: arnica, matching: find.text('6C ◆')),
      findsOneWidget,
    );
    final belladonna0 = find.byKey(const ValueKey('remedy-Belladonna'));
    await reveal(tester, belladonna0);
    expect(
      find.descendant(of: belladonna0, matching: find.text('4X ◆')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: belladonna0, matching: find.textContaining('×')),
      findsNothing,
      reason: 'no bottles of its own, so no count',
    );

    // Its page: the combination under the potency it holds it at.
    await tapAndSettle(tester, arnica);
    final sixC = find.byKey(const ValueKey('potency-6C'));
    expect(
      find.descendant(of: sixC, matching: find.text('in a combination')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('also-in')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('also-in-c')));

    final belladonna = find.byKey(const ValueKey('ingredient-Belladonna'));
    expect(
      find.descendant(of: belladonna, matching: find.text('4X')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: belladonna, matching: find.text('30X')),
      findsOneWidget,
    );

    // Tapping a remedy of the combination opens that remedy.
    await tapAndSettle(tester, belladonna);
    expect(find.byKey(const ValueKey('remedy-screen')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('remedy-header')),
        matching: find.text('Belladonna'),
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byType(BackButton));

    await tapAndSettle(tester, find.byKey(const ValueKey('edit')));
    expect(fieldWithText('4X, 30X'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a brand whose forms differ: choosing the form switches the '
      'remedies, until the user edits them', (tester) async {
    final app = TestApp.create();
    await _openAdd(app, tester);

    await enter(tester, fieldIn(const ValueKey('name')), 'hemcalm');
    await tapAndSettle(
      tester,
      find.textContaining('HemCalm · Boiron · Tablets'),
    );
    final pellets = knownCombinationNamed('HemCalm', form: 'Pellets')!;
    final ointment = knownCombinationNamed('HemCalm', form: 'Ointment')!;
    expect(fieldWithText(pellets.ingredients.first.$2), findsWidgets);

    await reveal(tester, find.byKey(const ValueKey('form-more')));
    await tapAndSettle(tester, find.byKey(const ValueKey('form-more')));
    await tapAndSettle(tester, find.text('Ointment').last);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    await answerNoLocation(tester);

    final saved = (await app.repo.products()).single;
    expect(saved.form, 'Ointment');
    expect(saved.ingredients.map((i) => (i.name, i.potency?.label)).toList(), [
      for (final (n, p) in ointment.ingredients) (n, p),
    ]);
    await app.close(tester);
  }, variant: ios);

  testWidgets('remedies the user edited stay when the form changes', (
    tester,
  ) async {
    final app = TestApp.create();
    await _openAdd(app, tester);

    await enter(tester, fieldIn(const ValueKey('name')), 'hemcalm');
    await tapAndSettle(
      tester,
      find.textContaining('HemCalm · Boiron · Tablets'),
    );
    await enter(tester, fieldIn(const ValueKey('ingredient-potency-0')), '30C');

    await reveal(tester, find.byKey(const ValueKey('form-more')));
    await tapAndSettle(tester, find.byKey(const ValueKey('form-more')));
    await tapAndSettle(tester, find.text('Ointment').last);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    await answerNoLocation(tester);

    final saved = (await app.repo.products()).single;
    final pellets = knownCombinationNamed('HemCalm')!;
    expect(saved.form, 'Ointment');
    expect(saved.ingredients, hasLength(pellets.ingredients.length));
    expect(saved.ingredients.first.potency?.label, '30C');
    await app.close(tester);
  }, variant: ios);

  testWidgets('Camilia tablets: the list is for the liquid, and Aurum says '
      'so until the user edits it', (tester) async {
    final app = TestApp.create();
    await _openAdd(app, tester);

    await enter(tester, fieldIn(const ValueKey('name')), 'camilia');
    await tapAndSettle(tester, find.textContaining('Camilia · Boiron'));
    final note = find.byKey(const ValueKey('formula-other-form'));
    expect(note, findsNothing, reason: 'filled as Liquid, which it is');

    await reveal(tester, find.byKey(const ValueKey('form-more')));
    await tapAndSettle(tester, find.byKey(const ValueKey('form-more')));
    await tapAndSettle(tester, find.text('Tablets').last);
    // It sits with the remedies, above the form: scroll back to it.
    await tester.ensureVisible(
      find.byKey(const ValueKey('formula-other-form'), skipOffstage: false),
    );
    await settle(tester);
    expect(
      find.text(
        'This list is for Camilia liquid. Check it against your '
        'label.',
      ),
      findsOneWidget,
    );

    // Once the user corrects the list, it is theirs: no note.
    await enter(tester, fieldIn(const ValueKey('ingredient-potency-0')), '6X');
    expect(note, findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('with Tablets chosen first, the fill button names the form its '
      'list is for and keeps Tablets', (tester) async {
    final app = TestApp.create();
    await _openAdd(app, tester);

    await reveal(tester, find.byKey(const ValueKey('form-more')));
    await tapAndSettle(tester, find.byKey(const ValueKey('form-more')));
    await tapAndSettle(tester, find.text('Tablets').last);
    await enter(tester, fieldIn(const ValueKey('name')), 'Camilia');
    final fill = find.byKey(const ValueKey('make-combination'));
    await reveal(tester, fill);
    expect(
      find.descendant(
        of: fill,
        matching: find.text("Fill in Camilia's liquid remedies (3)"),
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, fill);
    await tester.ensureVisible(
      find.byKey(const ValueKey('formula-other-form'), skipOffstage: false),
    );
    await settle(tester);
    expect(find.byKey(const ValueKey('formula-other-form')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    await answerNoLocation(tester);
    final saved = (await app.repo.products()).single;
    expect(saved.form, 'Tablets');
    expect(saved.ingredients, hasLength(3));
    await app.close(tester);
  }, variant: ios);

  testWidgets('two formulas of one name in the same form: Aurum asks which '
      'is on the label, by NDC and potencies, and one remedy at two '
      'potencies fills one row', (tester) async {
    final app = TestApp.create();
    await _openAdd(app, tester);

    await reveal(tester, find.byKey(const ValueKey('form-more')));
    await tapAndSettle(tester, find.byKey(const ValueKey('form-more')));
    await tapAndSettle(tester, find.text('Liquid').last);
    await enter(
      tester,
      fieldIn(const ValueKey('name')),
      'Nervousness - Anxiety',
    );
    // Each is its own suggestion, told apart by its NDC.
    expect(find.textContaining('NDC 55714-2491, 55714-2492'), findsOneWidget);
    expect(find.textContaining('NDC 55714-4783'), findsOneWidget);
    // Or, done typing, the button under the name asks.
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    final fill = find.byKey(const ValueKey('make-combination'));
    await reveal(tester, fill);
    expect(
      find.descendant(
        of: fill,
        matching: find.text("Fill in Nervousness - Anxiety's remedies"),
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, fill);
    expect(find.text('Which is on your label?'), findsOneWidget);
    expect(
      find.text('Liquid, Pellets · NDC 55714-2491, 55714-2492 · 15X, 6X'),
      findsOneWidget,
    );
    expect(find.text('Liquid · NDC 55714-4783 · 20X, 11X'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('formula-55714-2491')),
    );

    // Valeriana officinalis 6X and 15X: one row.
    expect(fieldWithText('Valeriana officinalis'), findsOneWidget);
    expect(fieldWithText('6X, 15X'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    await answerNoLocation(tester);

    final saved = (await app.repo.products()).single;
    expect(saved.form, 'Liquid');
    expect(saved.maker, 'Newton Homeopathics');
    expect(saved.ingredients, hasLength(22));
    expect(
      saved.ingredients
          .where((i) => i.name == 'Valeriana officinalis')
          .map((i) => i.potency?.label),
      ['6X', '15X'],
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets("a combination's remedies: \"arn 30\" fills the name and "
      'potency; the potency field offers potencies, one after a comma too, '
      'and anything can still be typed', (tester) async {
    final app = TestApp.create();
    await _openAdd(app, tester);

    await tapAndSettle(tester, find.text('Combination'));
    await enter(tester, fieldIn(const ValueKey('name')), 'Mix');
    await tapAndSettle(tester, find.byKey(const ValueKey('add-ingredient')));
    await enter(tester, fieldIn(const ValueKey('ingredient-name-0')), 'arn 30');
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('suggestion-Arnica montana 30C')),
    );
    expect(fieldWithText('Arnica montana'), findsOneWidget);
    expect(fieldWithText('30C'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('add-ingredient')));
    await enter(tester, fieldIn(const ValueKey('ingredient-name-1')), 'Bell');
    await tapAndSettle(tester, find.text('Belladonna'));
    await enter(tester, fieldIn(const ValueKey('ingredient-potency-1')), '4');
    await tapAndSettle(tester, find.byKey(const ValueKey('potency-option-4X')));
    expect(fieldWithText('4X'), findsOneWidget);
    await enter(
      tester,
      fieldIn(const ValueKey('ingredient-potency-1')),
      '4X, 3',
    );
    // Only the potency being typed is offered, after the ones before it.
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('potency-option-30X')),
    );
    expect(fieldWithText('4X, 30X'), findsOneWidget);

    await enter(tester, fieldIn(const ValueKey('ingredient-potency-1')), '7X');
    expect(find.byKey(const ValueKey('potency-option-7X')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    await answerNoLocation(tester);
    final saved = (await app.repo.products()).single;
    expect(saved.ingredients.map((i) => i.label), [
      'Arnica montana 30C',
      'Belladonna 7X',
    ]);
    await app.close(tester);
  }, variant: ios);
}
