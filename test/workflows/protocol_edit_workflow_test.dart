import 'package:aurum/domain/protocol.dart';
import 'package:aurum/domain/protocol_text.dart';
import 'package:flutter/cupertino.dart';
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
        ProtocolStep(remedies: [StepRemedy.read('Bryonia 30')]),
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
  testWidgets('a remedy of an Or group, tapped, takes its own How often; '
      'the page shows each under its remedy; cleared, the group takes one '
      'again; a mix offers none of its own', (tester) async {
    StepRemedy r(String t) => StepRemedy.read(t);
    final app = await launchWithProtocols(
      tester,
      protocols: [
        Protocol(
          id: 't',
          conditions: const ['Burns'],
          lines: [
            ProtocolLine(
              steps: [
                ProtocolStep(
                  taken: Taken.together,
                  remedies: [
                    r('Arnica montana 30C').withFrequency('2D'),
                    r('Cantharis 200C')
                        .groupWith([r('Arsenicum album 200C')], Taken.either)
                        .withFrequency('e3H'),
                  ],
                ),
                ProtocolStep(
                  onlyIf: 'worse',
                  frequency: '1D',
                  remedies: [
                    r('Thuja 30C'),
                    r('Sepia 30C').groupWith([r('Ledum 30C')], Taken.mixed),
                  ],
                ),
              ],
            ),
          ],
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      ],
    );
    String? shown(Finder of) => tester
        .widget<Text>(find.descendant(of: of, matching: find.byType(Text)))
        .data;
    await _edit(tester, 't');

    // Arsenicum, in the group: its own How often, the group's in grey.
    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-0-0-1-1')));
    final field = find.byKey(const ValueKey('remedy-frequency'));
    expect(tester.widget<TextField>(field).decoration!.hintText, 'e3H');
    await enter(tester, fieldIn(const ValueKey('remedy-frequency')), 'e4H');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    // Each of the group's remedies has its own now; the group none.
    expect(find.byKey(const ValueKey('group-frequency-0-0-1')), findsNothing);
    for (final (p, f) in [(0, 'e3H'), (1, 'e4H')]) {
      expect(
        find.descendant(
          of: find.byKey(ValueKey('remedy-0-0-1-$p')),
          matching: find.text(f),
        ),
        findsOneWidget,
      );
    }

    // A mix is one dose: no How often of its own for its remedies.
    await reveal(tester, find.byKey(const ValueKey('remedy-0-1-1-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-0-1-1-0')));
    expect(find.byKey(const ValueKey('remedy-frequency')), findsNothing);
    await tester.tapAt(const Offset(20, 20));
    await settle(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    final step = (await app.repo.protocol('t'))!.lines.single.steps.first;
    final group = step.remedies.last;
    expect(group.frequency, isNull);
    expect(group.parts.map((p) => p.frequency), ['e3H', 'e4H']);

    // The page: each under its remedy, none in the heading.
    expect(find.byKey(const ValueKey('frequency-of-1')), findsNothing);
    expect(shown(find.byKey(const ValueKey('frequency-of-1-0'))), 'e3H');
    expect(shown(find.byKey(const ValueKey('frequency-of-1-1'))), 'e4H');

    // The group's ⋯: no How often of its own while each remedy has one.
    await tapAndSettle(tester, find.byKey(const ValueKey('edit-protocol')));
    await tapAndSettle(tester, find.byKey(const ValueKey('group-menu-0-0-1')));
    expect(find.byKey(const ValueKey('remedy-frequency')), findsNothing);
    await tester.tapAt(const Offset(20, 20));
    await settle(tester);

    // Clear each remedy's own; then the group's ⋯ gives it one again.
    for (final p in [1, 0]) {
      await tapAndSettle(tester, find.byKey(ValueKey('remedy-0-0-1-$p')));
      await enter(tester, fieldIn(const ValueKey('remedy-frequency')), '');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
    }
    for (final f in ['e3H', 'e4H']) {
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('group-0-0-1')),
          matching: find.text(f),
        ),
        findsNothing,
      );
    }
    await tapAndSettle(tester, find.byKey(const ValueKey('group-menu-0-0-1')));
    await enter(tester, fieldIn(const ValueKey('remedy-frequency')), 'e3H');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('group-frequency-0-0-1')),
        matching: find.text('e3H'),
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    final again = (await app.repo.protocol('t'))!.lines.single.steps.first;
    expect(again.remedies.last.frequency, 'e3H');
    expect(again.remedies.last.partsTimed, isFalse);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a group with its own How often shows it in the group '
      'heading, not under its first remedy, in the editor and on the '
      'page', (tester) async {
    StepRemedy r(String t) => StepRemedy.read(t);
    final app = await launchWithProtocols(
      tester,
      protocols: [
        Protocol(
          id: 'f',
          conditions: const ['Burns'],
          lines: [
            ProtocolLine(
              steps: [
                ProtocolStep(
                  taken: Taken.together,
                  remedies: [
                    r('Arnica montana 30C').withFrequency('2D'),
                    r('Cantharis 200C')
                        .groupWith([r('Arsenicum album 200C')], Taken.mixed)
                        .withFrequency('e3H'),
                  ],
                ),
              ],
            ),
          ],
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      ],
    );
    String? shown(Finder of) => tester
        .widget<Text>(find.descendant(of: of, matching: find.byType(Text)))
        .data;
    Finder inGroup(Finder group) =>
        find.descendant(of: group, matching: find.text('e3H'));

    // The page: in the group's heading, once.
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-f')));
    expect(shown(find.byKey(const ValueKey('frequency-of-1'))), 'e3H');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('group-1')),
        matching: find.byKey(const ValueKey('frequency-of-1')),
      ),
      findsOneWidget,
    );
    // Once on the card; the Shorthand list spells it out.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('step-card-0')),
        matching: find.text('e3H'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('remedy-line-cantharis|200C')),
        matching: find.text('e3H'),
      ),
      findsNothing,
    );
    expect(shown(find.byKey(const ValueKey('frequency-of-0'))), '2D');

    // The editor: the same, beside the group's ⋯.
    await tapAndSettle(tester, find.byKey(const ValueKey('edit-protocol')));
    final group = find.byKey(const ValueKey('group-0-0-1'));
    expect(
      find.descendant(
        of: group,
        matching: find.byKey(const ValueKey('group-frequency-0-0-1')),
      ),
      findsOneWidget,
    );
    expect(inGroup(group), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('remedy-0-0-1-0')),
        matching: find.text('e3H'),
      ),
      findsNothing,
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets('Edit: change a remedy, give a line a note; lines are '
      'numbered and never renamed; Reference is kept', (tester) async {
    final app = await launchWithProtocols(tester, protocols: [_written()]);
    await _edit(tester, 'w');

    // Change remedy: search every remedy; the potency stays.
    await tapAndSettle(tester, remedyRow('Bryonia alba 30C'));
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
    expect(remedyRow('Rhus toxicodendron 30C'), findsOneWidget);

    await enter(tester, fieldIn(const ValueKey('protocol-reference')), 'p. 60');

    // One line has no heading and no ⋯; Multi-line brings both.
    expect(find.byKey(const ValueKey('line-menu-0')), findsNothing);
    expect(find.byKey(const ValueKey('add-instructions-0')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('multi-line')));
    await tapAndSettle(tester, find.byKey(const ValueKey('add-line')));
    expect(find.text('1st line'), findsOneWidget);

    await reveal(tester, find.byKey(const ValueKey('add-more-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('add-more-0')));
    // Named for its line, so its level is plain.
    expect(find.text('Note for the 1st line'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('add-instructions-0')),
    );
    expect(find.text('Note for the 1st line'), findsOneWidget);
    await enter(
      tester,
      fieldIn(const ValueKey('line-note-0')),
      'Next line if no change in 2 days',
    );
    // A line's ⋯ moves or removes it; it is never renamed.
    await reveal(tester, find.byKey(const ValueKey('line-menu-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('line-menu-0')));
    expect(find.byKey(const ValueKey('line-down')), findsOneWidget);
    expect(find.text('Rename'), findsNothing);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    final saved = (await app.repo.protocol('w'))!;
    expect(saved.reference, 'p. 60');
    expect(saved.lines.first.note, 'Next line if no change in 2 days');
    expect(saved.lineHeading(0), '1st line');
    expect(saved.remedies.map((r) => r.label), ['Rhus toxicodendron 30C']);
    expect(
      saved.lines.first.steps.single.remedies.single.written,
      'Bryonia 30',
      reason: 'what was written is kept',
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets("notes say their level and come off: ✕ removes a line's "
      'note; going to one line moves the 1st line\'s note to the protocol '
      "note; ⓧ clears the protocol note", (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        Protocol(
          id: 'n',
          conditions: const ['Joint pain'],
          multiLine: true,
          notes: 'Worse in damp weather.',
          lines: [
            ProtocolLine(
              note: 'Next line if no change in 2 days',
              steps: [
                ProtocolStep(remedies: [StepRemedy.read('Rhus tox 30C')]),
              ],
            ),
            ProtocolLine(
              note: 'For a week',
              steps: [
                ProtocolStep(remedies: [StepRemedy.read('Ruta 6C')]),
              ],
            ),
          ],
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      ],
    );
    await _edit(tester, 'n');
    expect(find.text('Note for the 1st line'), findsOneWidget);
    await reveal(tester, find.text('Note for the 2nd line'));
    expect(find.text('Note for the 2nd line'), findsOneWidget);

    // ✕ takes the 2nd line's note away, card and all.
    await reveal(tester, find.byKey(const ValueKey('remove-note-1')));
    await tapAndSettle(tester, find.byKey(const ValueKey('remove-note-1')));
    expect(find.text('Note for the 2nd line'), findsNothing);

    // One line: the 1st line's note joins the protocol note, as it says.
    await reveal(tester, find.byKey(const ValueKey('multi-line')));
    await tapAndSettle(tester, find.byKey(const ValueKey('multi-line')));
    expect(
      find.textContaining("The 1st line's note moves to the protocol note."),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.text('Remove 1 line'));
    expect(find.text('Note for the 1st line'), findsNothing);
    expect(
      fieldWithText(
        'Worse in damp weather.\n\nNext line if no change in 2 days',
      ),
      findsOneWidget,
    );

    // iOS's clear button, while typing in it.
    await reveal(tester, find.byKey(const ValueKey('protocol-notes')));
    expect(find.text('PROTOCOL NOTE'), findsOneWidget);
    await tester.tap(fieldIn(const ValueKey('protocol-notes')));
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.bySemanticsLabel('Clear').last);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    final saved = (await app.repo.protocol('n'))!;
    expect(saved.notes, isNull);
    expect(saved.isMultiLine, isFalse);
    expect(saved.lines.single.note, isNull);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Group with: two of three remedies mixed, alternating with '
      'the third; the group set in with its own join; a group is never '
      'taken as its step is; Separate takes it apart', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        Protocol(
          id: 'm',
          conditions: const ['Burns'],
          lines: [
            ProtocolLine(
              steps: [
                ProtocolStep(
                  taken: Taken.alternately,
                  frequency: 'e3H',
                  remedies: [
                    StepRemedy.read('Thuja 30C'),
                    StepRemedy.read('Cantharis 200C'),
                    StepRemedy.read('Arsenicum album 200C'),
                  ],
                ),
              ],
            ),
          ],
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      ],
    );
    await _edit(tester, 'm');
    await tapAndSettle(tester, remedyRow('Cantharis 200C'));
    await tapAndSettle(tester, find.byKey(const ValueKey('group-with')));
    expect(find.text('Group Cantharis 200C with'), findsOneWidget);
    // The step alternates: a group alternating inside it is refused.
    expect(find.byKey(const ValueKey('group-taken-alternately')), findsNothing);
    final go = find.byKey(const ValueKey('group-go'));
    expect(tester.widget<FilledButton>(go).onPressed, isNull);
    // All the others ticked: one must stay outside.
    await tapAndSettle(tester, find.byKey(const ValueKey('group-choice-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('group-choice-2')));
    expect(find.byKey(const ValueKey('group-too-many')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('group-choice-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('group-taken-mixed')));
    await tapAndSettle(tester, go);
    expect(find.byKey(const ValueKey('group-0-0-1')), findsOneWidget);
    // The step can no longer be taken Mixed, as its group is: the choice
    // stays in view, greyed, with why.
    final taken = tester.widget<CupertinoSlidingSegmentedControl<Taken>>(
      find.byType(CupertinoSlidingSegmentedControl<Taken>),
    );
    expect(taken.disabledChildren, {Taken.mixed});
    expect(find.text('Used by the group: Mixed.'), findsOneWidget);
    expect(find.byKey(const ValueKey('join-together')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    final step = (await app.repo.protocol('m'))!.lines.single.steps.single;
    expect(step.taken, Taken.alternately);
    expect(step.remedies, hasLength(2));
    expect(step.remedies.last.isGroup, isTrue);
    expect(step.remedies.last.label, 'Cantharis 200C + Arsenicum album 200C');
    // The page: the group set in, MIXED between its remedies.
    expect(find.byKey(const ValueKey('group-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('join-mixed')), findsOneWidget);
    expect(find.byKey(const ValueKey('join-alternate')), findsOneWidget);

    // The group's ⋯ opens its sheet, which offers Separate.
    await tapAndSettle(tester, find.byKey(const ValueKey('edit-protocol')));
    await tapAndSettle(tester, find.byKey(const ValueKey('group-menu-0-0-1')));
    // Its How often is the group's, and says so.
    expect(find.text('Type to give the group its own'), findsOneWidget);
    expect(find.text('Type to give each remedy its own'), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('ungroup')));
    expect(find.byKey(const ValueKey('group-0-0-1')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    final apart = (await app.repo.protocol('m'))!.lines.single.steps.single;
    expect(apart.remedies.map((r) => r.label), [
      'Thuja occidentalis 30C',
      'Cantharis 200C',
      'Arsenicum album 200C',
    ]);
    await app.close(tester);
  }, variant: ios);

  testWidgets('one remedy of a group, tapped, is its own: '
      'it comes out of the group, or it goes; a group left with '
      'one is that remedy again', (tester) async {
    StepRemedy r(String t) => StepRemedy.read(t);
    final app = await launchWithProtocols(
      tester,
      protocols: [
        Protocol(
          id: 'g',
          conditions: const ['Joint pain'],
          lines: [
            ProtocolLine(
              steps: [
                ProtocolStep(
                  taken: Taken.alternately,
                  frequency: 'e3H',
                  remedies: [
                    r('Arnica montana 30C'),
                    r('Rhus toxicodendron 30C').groupWith([
                      r('Ruta graveolens 30C'),
                      r('Bryonia alba 30C'),
                    ], Taken.mixed),
                  ],
                ),
              ],
            ),
          ],
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      ],
    );
    await _edit(tester, 'g');

    // Its own sheet: no Separate, which is the group's.
    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-0-0-1-1')));
    expect(find.byKey(const ValueKey('ungroup')), findsNothing);
    expect(find.byKey(const ValueKey('take-out')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('take-out')));
    // Ruta follows the group, on its own.
    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-0-0-2')));
    await tapAndSettle(tester, find.byKey(const ValueKey('remove-remedy')));

    // Bryonia goes: Rhus tox alone is no group, and keeps the step's way.
    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-0-0-1-1')));
    await tapAndSettle(tester, find.byKey(const ValueKey('remove-remedy')));
    expect(find.byKey(const ValueKey('group-0-0-1')), findsNothing);

    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    final step = (await app.repo.protocol('g'))!.lines.single.steps.single;
    expect(step.remedies.map((r) => r.label), [
      'Arnica montana 30C',
      'Rhus toxicodendron 30C',
    ]);
    expect(step.remedies.any((r) => r.isGroup), isFalse);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Mix with: inside a group, two of its remedies mixed as one '
      'side of it, in a box of their own, kept and shown on the page; one '
      'stays beside the mix; Separate puts them back in the group', (
    tester,
  ) async {
    StepRemedy r(String t) => StepRemedy.read(t);
    final app = await launchWithProtocols(
      tester,
      protocols: [
        Protocol(
          id: 'x',
          conditions: const ['Joint pain'],
          lines: [
            ProtocolLine(
              steps: [
                ProtocolStep(
                  frequency: 'e3H',
                  remedies: [
                    r('Arnica montana 30C'),
                    StepRemedy.group([
                      r('Bryonia alba 30C'),
                      r('Rhus toxicodendron 30C'),
                      r('Ruta graveolens 30C'),
                    ], Taken.alternately),
                  ],
                ),
              ],
            ),
          ],
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      ],
    );
    await _edit(tester, 'x');

    // A remedy beside the group has no Mix with: that is Group with.
    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-0-0-0')));
    expect(find.byKey(const ValueKey('mix-in')), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Rhus tox, in the group: Mix with asks which, Mixed already chosen.
    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-0-0-1-1')));
    await tapAndSettle(tester, find.byKey(const ValueKey('mix-in')));
    expect(find.text('Mix Rhus toxicodendron 30C with'), findsOneWidget);
    expect(find.byKey(const ValueKey('group-taken')), findsNothing);
    final go = find.byKey(const ValueKey('group-go'));
    expect(tester.widget<FilledButton>(go).onPressed, isNull);
    // Both others ticked: one must stay beside the mix.
    await tapAndSettle(tester, find.byKey(const ValueKey('group-choice-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('group-choice-2')));
    expect(find.byKey(const ValueKey('group-too-many')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('group-choice-0')));
    await tapAndSettle(tester, go);
    expect(find.byKey(const ValueKey('group-0-0-1-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('remedy-0-0-1-1-1')), findsOneWidget);
    // Two left in the group, one a mix: nothing more to mix.
    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-0-0-1-0')));
    expect(find.byKey(const ValueKey('mix-in')), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    final step = (await app.repo.protocol('x'))!.lines.single.steps.single;
    final group = step.remedies.last;
    expect(group.groupTaken, Taken.alternately);
    expect(
      group.label,
      'Bryonia alba 30C ⇄ (Rhus toxicodendron 30C + Ruta '
      'graveolens 30C)',
    );
    // The page: the mix in its own box inside the group.
    expect(find.byKey(const ValueKey('group-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('group-1-1')), findsOneWidget);
    expect(find.text('MIXED TOGETHER'), findsOneWidget);
    expect(find.text('ALTERNATING'), findsOneWidget);

    // The mix's ⋯: Separate puts its remedies back in the group.
    await tapAndSettle(tester, find.byKey(const ValueKey('edit-protocol')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('group-menu-0-0-1-1')),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('ungroup')));
    expect(find.byKey(const ValueKey('group-0-0-1-1')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    final apart = (await app.repo.protocol('x'))!.lines.single.steps.single;
    expect(apart.remedies.last.parts.map((r) => r.label), [
      'Bryonia alba 30C',
      'Rhus toxicodendron 30C',
      'Ruta graveolens 30C',
    ]);
    expect(apart.remedies.last.groupTaken, Taken.alternately);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Or another potency makes "30C or 200C"; One potency only '
      'brings it back; the How often hint shows only while typing', (
    tester,
  ) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        Protocol(
          id: 'h',
          conditions: const ['Nerve pain'],
          lines: [
            ProtocolLine(
              steps: [
                ProtocolStep(
                  remedies: [
                    StepRemedy.read('Hypericum perforatum 30C'),
                    StepRemedy.read('Arnica montana 30C'),
                  ],
                ),
              ],
            ),
          ],
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      ],
    );
    await _edit(tester, 'h');

    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-0-0-0')));
    expect(find.text('Any of them will do: 30C or …'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('or-potency')));
    await enter(tester, find.byType(TextField).last, '200C');
    await tapAndSettle(tester, find.text('Add').last);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('remedy-0-0-0')),
        matching: find.text('30C or 200C'),
      ),
      findsOneWidget,
    );

    // The hint: not there until the step's How often is typed in.
    expect(find.byKey(const ValueKey('frequency-hint')), findsNothing);
    await tester.tap(fieldIn(const ValueKey('frequency-0-0')));
    await tester.pumpAndSettle();
    expect(find.text('To give one remedy its own, tap it.'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    final remedy = (await app.repo.protocol('h'))!.remedies.first;
    expect(remedy.potencyText, '30C or 200C');
    // Written as the text format writes it, and read back the same.
    final text = writeProtocolText([(await app.repo.protocol('h'))!]);
    expect(text, contains('Hypericum perforatum 30C or 200C'));

    await tapAndSettle(tester, find.byKey(const ValueKey('edit-protocol')));
    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-0-0-0')));
    expect(find.text('One potency only'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a form is chosen from the remedy, shown after its name on '
      'the editor and the page, and taken off again', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('f', 'Bruising', [
          ['Arnica montana 200C'],
        ]),
      ],
    );
    await _edit(tester, 'f');
    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-0-0-0')));
    expect(find.text('Form'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('change-form')));
    await tapAndSettle(tester, find.byKey(const ValueKey('form-Liquid')));
    final shown = find.textContaining(
      'Arnica montana · liquid',
      findRichText: true,
    );
    expect(shown, findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    expect((await app.repo.protocol('f'))!.remedies.single.form, 'Liquid');
    expect(shown, findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('edit-protocol')));
    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-0-0-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('change-form')));
    await tapAndSettle(tester, find.byKey(const ValueKey('form-none')));
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    expect((await app.repo.protocol('f'))!.remedies.single.form, isNull);

    await app.close(tester);
  }, variant: ios);

  testWidgets('a dose is typed on the remedy, shown under its name on the '
      'editor and the page, and cleared again', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('d', 'Confusion', [
          ['Helleborus niger 30C'],
        ]),
      ],
    );
    await _edit(tester, 'd');
    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-0-0-0')));
    expect(find.text('Not said'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('change-dose')));
    await enter(tester, find.byType(TextField).last, 'two drops');
    await tapAndSettle(tester, find.text('Save').last);
    expect(find.byKey(const ValueKey('remedy-dose')), findsOneWidget);
    expect(find.text('two drops'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    expect((await app.repo.protocol('d'))!.remedies.single.dose, 'two drops');
    // On the page, under the name.
    expect(find.byKey(const ValueKey('remedy-dose')), findsOneWidget);
    expect(find.text('two drops'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('edit-protocol')));
    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-0-0-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('change-dose')));
    await enter(tester, find.byType(TextField).last, '');
    await tapAndSettle(tester, find.text('Save').last);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    expect((await app.repo.protocol('d'))!.remedies.single.dose, isNull);
    expect(find.byKey(const ValueKey('remedy-dose')), findsNothing);

    await app.close(tester);
  }, variant: ios);

  testWidgets('a combination product Aurum knows is added by name, shown as '
      'COMBO with no potency to choose, and checked against the shelf', (
    tester,
  ) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('m', 'Hay fever', [
          ['Arsenicum album 6C'],
        ]),
      ],
    );
    await _edit(tester, 'm');
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('add-remedy-open-0-0')),
    );
    await enter(
      tester,
      fieldIn(const ValueKey('remedy-entry-0-0')),
      'Boiron AllergyCalm',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-remedy-0-0')));
    // Added at once: no potency to pick.
    expect(find.byKey(const ValueKey('potency-picker-0-0')), findsNothing);
    expect(find.text('COMBO'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    final step = (await app.repo.protocol('m'))!.lines.single.steps.single;
    expect(step.remedies.last.name, 'AllergyCalm');
    expect(step.remedies.last.isCombination, isTrue);
    // The page: the product, missing until it is on the shelf.
    expect(find.text('COMBO'), findsOneWidget);
    expect(find.text('AllergyCalm'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('in plain words: a join explains itself; the shorthand is '
      'spelled out once at the end; the editor says how How often will '
      'read', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        Protocol(
          id: 'p',
          conditions: const ['Burns'],
          lines: [
            ProtocolLine(
              steps: [
                ProtocolStep(
                  taken: Taken.alternately,
                  frequency: 'e3H until VMB',
                  remedies: [
                    StepRemedy.read('Cantharis 30C'),
                    StepRemedy.read('Urtica urens 30C'),
                  ],
                ),
                ProtocolStep(
                  onlyIf: 'blisters',
                  frequency: 'Every hour',
                  remedies: [StepRemedy.read('Apis 30C')],
                ),
                ProtocolStep(
                  after: 'after a day',
                  taken: Taken.either,
                  frequency: 'Every hour',
                  remedies: [
                    StepRemedy.read('Arnica 30C'),
                    StepRemedy.read('Calendula 6C'),
                  ],
                ),
              ],
            ),
          ],
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-p')));

    // How they are taken is behind ⓘ on the join, not said on the card.
    expect(find.byKey(const ValueKey('step-plain')), findsNothing);
    // As written, still, at the top of the card.
    expect(find.text('e3H until VMB'), findsOneWidget);

    await reveal(tester, find.byKey(const ValueKey('shorthand-key')));
    for (final text in ['e3H', 'every 3 hours', 'VMB', 'very much better']) {
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('shorthand-key')),
          matching: find.text(text),
        ),
        findsOneWidget,
      );
    }

    final join = find.byKey(const ValueKey('join-info-alternate'));
    await reveal(tester, join);
    expect(tester.getSize(join).height, greaterThanOrEqualTo(44));
    await tapAndSettle(tester, join);
    expect(find.text('How they are taken'), findsOneWidget);
    expect(find.byKey(const ValueKey('meaning-alternately')), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('taken-meanings-done')),
    );

    // Writing How often: how it will read, and what will show as typed.
    await tapAndSettle(tester, find.byKey(const ValueKey('edit-protocol')));
    final field = fieldIn(const ValueKey('frequency-0-0'));
    await reveal(tester, field);
    await enter(tester, field, '2D');
    expect(
      find.text('Reads as: twice a day (morning and evening)'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('frequency-unknown')), findsNothing);
    await enter(tester, field, '2D until BP');
    expect(
      find.text(
        '“BP” is shown as typed: Aurum can’t spell it out. Write it in '
        'full if someone new will read this.',
      ),
      findsOneWidget,
    );
    await enter(tester, field, 'Twice a day');
    expect(find.byKey(const ValueKey('frequency-reads-as')), findsNothing);
    expect(find.byKey(const ValueKey('frequency-unknown')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a long How often has a line of its own under the heading, '
      'short ones stay beside it', (tester) async {
    const long = 'Every 15 minutes for the first hour, then every 2 hours';
    final app = await launchWithProtocols(
      tester,
      protocols: [
        Protocol(
          id: 'l',
          conditions: const ['Sprains'],
          lines: [
            ProtocolLine(
              steps: [
                ProtocolStep(
                  taken: Taken.alternately,
                  frequency: long,
                  remedies: [
                    StepRemedy.read('Arnica 200C'),
                    StepRemedy.read('Ruta 30C'),
                  ],
                ),
                ProtocolStep(
                  onlyIf: 'stiff',
                  frequency: 'Twice a day',
                  remedies: [StepRemedy.read('Rhus tox 30C')],
                ),
              ],
            ),
          ],
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-l')));
    Finder inCard(int card, Key key) => find.descendant(
      of: find.byKey(ValueKey('step-card-$card')),
      matching: find.byKey(key),
    );
    expect(inCard(0, const ValueKey('step-frequency-long')), findsOneWidget);
    expect(inCard(0, const ValueKey('step-frequency')), findsNothing);
    expect(find.text(long), findsOneWidget);
    // Short: beside the heading, as before.
    expect(inCard(1, const ValueKey('step-frequency')), findsOneWidget);
    expect(inCard(1, const ValueKey('step-frequency-long')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a join inside a group explains itself too, the way of the group '
      'marked', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        Protocol(
          id: 'g',
          conditions: const ['Sprains'],
          lines: [
            ProtocolLine(
              steps: [
                ProtocolStep(
                  taken: Taken.alternately,
                  frequency: 'e4H',
                  remedies: [
                    StepRemedy.group([
                      StepRemedy.read('Rhus tox 30C'),
                      StepRemedy.read('Ruta 30C'),
                    ], Taken.mixed),
                    StepRemedy.read('Arnica 30C'),
                  ],
                ),
              ],
            ),
          ],
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-g')));

    final inGroup = find.descendant(
      of: find.byKey(const ValueKey('group-0')),
      matching: find.byKey(const ValueKey('join-info-mixed')),
    );
    await reveal(tester, inGroup);
    expect(tester.getSize(inGroup).height, greaterThanOrEqualTo(44));
    await tapAndSettle(tester, inGroup);
    expect(find.text('How they are taken'), findsOneWidget);
    Color? shade(String name) =>
        (tester
                    .widget<Container>(find.byKey(ValueKey('meaning-$name')))
                    .decoration!
                as BoxDecoration)
            .color;
    expect(shade('mixed'), isNotNull);
    expect(shade('alternately'), isNull);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('taken-meanings-done')),
    );
    // Between the group and Arnica: the step's own way.
    expect(find.byKey(const ValueKey('join-info-alternate')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Group is in view with three remedies or more: two or more '
      'ticked, at least one left out; ⓘ by Taken says what each way means', (
    tester,
  ) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        Protocol(
          id: 'm',
          conditions: const ['Burns'],
          lines: [
            ProtocolLine(
              steps: [
                ProtocolStep(
                  taken: Taken.alternately,
                  frequency: 'e3H',
                  remedies: [
                    StepRemedy.read('Thuja 30C'),
                    StepRemedy.read('Cantharis 200C'),
                    StepRemedy.read('Arsenicum album 200C'),
                  ],
                ),
              ],
            ),
          ],
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      ],
    );
    await _edit(tester, 'm');

    // What each way of taking means, a tap away.
    final info = find.byKey(const ValueKey('taken-info'));
    await reveal(tester, info);
    await tapAndSettle(tester, info);
    expect(find.byKey(const ValueKey('taken-meanings')), findsOneWidget);
    expect(find.text('Take each one, separately.'), findsOneWidget);
    expect(
      find.text('Take one, then the other at the next dose, in turn.'),
      findsOneWidget,
    );
    expect(
      find.text('Take them together: mixed in one dose, or at the same time.'),
      findsOneWidget,
    );
    expect(find.text('Choose one.'), findsOneWidget);
    expect(tester.getSize(info).height, greaterThanOrEqualTo(44));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('taken-meanings-done')),
    );
    expect(find.byKey(const ValueKey('taken-meanings')), findsNothing);

    // Group, in view: pick any of the step's remedies.
    final open = find.byKey(const ValueKey('group-open-0-0'));
    await reveal(tester, open);
    await tapAndSettle(tester, open);
    expect(find.text('Group remedies'), findsOneWidget);
    final go = find.byKey(const ValueKey('group-go'));
    await tapAndSettle(tester, find.byKey(const ValueKey('group-taken-mixed')));
    // One alone is no group.
    await tapAndSettle(tester, find.byKey(const ValueKey('group-choice-1')));
    expect(tester.widget<FilledButton>(go).onPressed, isNull);
    // All three leave none outside.
    await tapAndSettle(tester, find.byKey(const ValueKey('group-choice-2')));
    await tapAndSettle(tester, find.byKey(const ValueKey('group-choice-0')));
    expect(find.byKey(const ValueKey('group-too-many')), findsOneWidget);
    expect(tester.widget<FilledButton>(go).onPressed, isNull);
    await tapAndSettle(tester, find.byKey(const ValueKey('group-choice-0')));
    await tapAndSettle(tester, go);
    expect(find.byKey(const ValueKey('group-0-0-1')), findsOneWidget);
    // Nothing left to group: Group goes.
    expect(open, findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    final step = (await app.repo.protocol('m'))!.lines.single.steps.single;
    expect(step.remedies.map((r) => r.label), [
      'Thuja occidentalis 30C',
      'Cantharis 200C + Arsenicum album 200C',
    ]);
    expect(step.remedies.last.groupTaken, Taken.mixed);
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
        protocol(
          'o',
          'Flu',
          [
            ['Gelsemium 30C'],
          ],
          source: 'Dr Lee',
        ).copyWith(reference: () => 'https://example.com/flu'),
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

    // Under the title, once: the source, and its Reference, a web
    // address as a link.
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-o')));
    expect(
      tester
          .widget<SelectableText>(find.byKey(const ValueKey('protocol-title')))
          .data,
      'Flu',
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('source-text'))).data,
      'Dr Lee',
    );
    expect(find.text('Dr Lee'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('source-view'))).dy,
      greaterThan(
        tester.getTopLeft(find.byKey(const ValueKey('protocol-title'))).dy,
      ),
    );
    expect(find.byKey(const ValueKey('reference-link')), findsOneWidget);
    expect(find.text('https://example.com/flu'), findsOneWidget);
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

  testWidgets('the Protocols list counts its protocols under search, and '
      'how many are found while searching', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('a', 'Cough', [
          ['Bryonia 200C'],
        ]),
        protocol('b', 'Sunburn', [
          ['Cantharis 30C'],
        ]),
        protocol('c', 'Bruising', [
          ['Arnica 30C'],
        ]),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    String count() =>
        tester.widget<Text>(find.byKey(const ValueKey('count-line'))).data!;
    expect(count(), '3 protocols');
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('count-line'))).dy,
      greaterThan(
        tester.getBottomLeft(find.byKey(const ValueKey('protocol-search'))).dy,
      ),
    );
    await enter(tester, fieldIn(const ValueKey('protocol-search')), 'Sunburn');
    expect(count(), '1 of 3 protocols');
    await app.close(tester);
  }, variant: ios);

  testWidgets('a remedy lists every protocol with it, at any potency, '
      'each showing its potency', (tester) async {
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
        protocol('d', 'Bruising', [
          ['Arnica 30C'],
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
    await reveal(tester, find.byKey(const ValueKey('remedy-in-protocols')));
    expect(sectionHeading('In protocols'), findsOneWidget);
    for (final id in ['a', 'b', 'c']) {
      expect(find.byKey(ValueKey('in-protocol-$id')), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('in-protocol-d')), findsNothing);
    String subtitle(String id) => tester
        .widget<Text>(
          find
              .descendant(
                of: find.byKey(ValueKey('in-protocol-$id')),
                matching: find.byType(Text),
              )
              .last,
        )
        .data!;
    expect(subtitle('a'), '200C');
    expect(subtitle('b'), 'Any potency');
    expect(subtitle('c'), '30C');
    // By condition: Cough, Fever, Flu.
    double y(String id) =>
        tester.getTopLeft(find.byKey(ValueKey('in-protocol-$id'))).dy;
    expect(y('a'), lessThan(y('c')));
    expect(y('c'), lessThan(y('b')));

    await tapAndSettle(tester, find.byKey(const ValueKey('in-protocol-c')));
    expect(find.byKey(const ValueKey('protocol-title')), findsOneWidget);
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
