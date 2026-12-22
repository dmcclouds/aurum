import 'dart:async';
import 'dart:convert';

import 'package:aurum/app/app.dart';
import 'package:aurum/app/providers.dart';
import 'package:aurum/app/services.dart';
import 'package:aurum/data/inventory_repository.dart';
import 'package:aurum/domain/protocol_share.dart';
import 'package:aurum/features/capture/capture.dart';
import 'package:aurum/features/common/form_rows.dart';
import 'package:aurum/features/common/widgets.dart';
import 'package:aurum/features/protocols/protocol_sharing.dart';
import 'package:aurum/features/protocols/protocols_screen.dart';
import 'package:aurum/features/protocols/step_cards.dart';
import 'package:aurum/infrastructure/app_group_summary.dart';
import 'package:aurum/infrastructure/meaning.dart';
import 'package:aurum/infrastructure/open_fda_client.dart';
import 'package:aurum/infrastructure/opened_files.dart';
import 'package:aurum/infrastructure/text_recognition.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes.dart';

class FakeTextRecognizer implements TextRecognizer {
  String? text;
  Rect? lastRegion;

  @override
  Future<String?> recognize(String imagePath, {Rect? region}) async {
    lastRegion = region;
    return text;
  }
}

/// Stands in for the device's language model: [near] are the texts that
/// count as close in meaning to any search.
class FakeMeaningRanker implements MeaningRanker {
  final near = <String>{};

  @override
  Future<List<double>?> distances(String query, List<String> texts) async => [
    for (final t in texts) near.any(t.contains) ? 0.3 : 1.2,
  ];
}

/// Stands in for files opened in Aurum from Messages or Mail: [open]
/// one as the system would.
class FakeOpenedFiles implements OpenedFiles {
  final _waiting = <OpenedFile>[];
  final _events = StreamController<void>.broadcast();

  /// An Aurum file that launched Aurum, before it was ready.
  void waitAtLaunch(String text) => _waiting.add(OpenedFile.text(text));

  /// An Aurum file opened while Aurum is running.
  void open(String text) => openFile(OpenedFile.text(text));

  /// Any file opened while Aurum is running, such as a backup.
  void openFile(OpenedFile file) {
    _waiting.add(file);
    _events.add(null);
  }

  @override
  Stream<void> get opened => _events.stream;

  @override
  Future<OpenedFile?> take() async =>
      _waiting.isEmpty ? null : _waiting.removeAt(0);
}

class RecordingSummaryWriter implements SummaryWriter {
  Map<String, Object?>? last;

  @override
  Future<void> write(Map<String, Object?> summary) async => last = summary;
}

/// The real app on an in-memory database, with fake iCloud, App Store, FDA
/// directory and camera text.
class TestApp {
  TestApp._(this.services, this.purchases, this.cloud, this.clock);

  final AppServices services;
  final FakePurchases purchases;
  final FakeCloud cloud;
  final TestClock clock;

  /// What the barcode scanner reads next; null is a cancelled scan.
  String? scannedCode;

  /// Each file the share sheet was given, in place of the sheet.
  final shared = <SharedItems>[];

  InventoryRepository get repo => services.repository;

  static TestApp create({
    bool pro = false,
    Map<String, Map<String, Object?>> fda = const {},
    FakeCloud? cloud,
  }) {
    final clock = TestClock(DateTime(2026, 3, 1, 9));
    final db = memoryDatabase();
    final purchases = FakePurchases(isPro: pro);
    cloud ??= FakeCloud();
    final services = AppServices(
      database: db,
      repository: InventoryRepository(db, clock: clock.call),
      purchases: purchases,
      transport: cloud,
      sharing: cloud,
      openFda: OpenFdaClient(
        client: MockClient((request) async {
          final search = request.url.queryParameters['search'] ?? '';
          for (final entry in fda.entries) {
            if (search.contains(entry.key)) {
              return http.Response.bytes(
                _json({
                  'results': [entry.value],
                }),
                200,
                headers: {'content-type': 'application/json; charset=utf-8'},
              );
            }
          }
          return http.Response('{"error":{"code":"NOT_FOUND"}}', 404);
        }),
      ),
      textRecognizer: FakeTextRecognizer(),
      summaryWriter: RecordingSummaryWriter(),
      meaning: FakeMeaningRanker(),
      openedFiles: FakeOpenedFiles(),
    );
    return TestApp._(services, purchases, cloud, clock);
  }

  Future<void> launch(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appServicesProvider.overrideWithValue(services),
          clockProvider.overrideWithValue(clock.call),
          barcodeScannerProvider.overrideWithValue((_) async => scannedCode),
          shareItemsProvider.overrideWithValue((items) async {
            shared.add(items);
          }),
        ],
        child: const AurumApp(),
      ),
    );
    await settle(tester);
  }

  /// Unmounts the app and closes the database, so no stream or timer
  /// outlives the test.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await services.database.close();
  }
}

List<int> _json(Object value) => utf8.encode(jsonEncode(value));

/// Drift does its work off the test's fake clock; let it finish, then
/// settle the frames that follow.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
  await reveal(tester, finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await settle(tester);
}

Future<void> enter(WidgetTester tester, Finder finder, String text) async {
  await reveal(tester, finder);
  await tester.enterText(finder, text);
  await settle(tester);
}

/// The editable text inside a field found by key.
Finder fieldIn(Key key) =>
    find.descendant(of: find.byKey(key), matching: find.byType(EditableText));

/// An input currently holding exactly [text].
Finder fieldWithText(String text) => find.byWidgetPredicate(
  (widget) => widget is EditableText && widget.controller.text == text,
  description: 'input holding "$text"',
);

/// Aurum ships on iOS first, so workflows run with the iOS look and widgets.
final ios = TargetPlatformVariant.only(TargetPlatform.iOS);

/// Scrolls [finder] into view the way a user would, including items a lazy
/// list has not built yet.
Future<void> reveal(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    try {
      await tester.scrollUntilVisible(finder, 200, scrollable: vertical.first);
    } on StateError {
      await tester.scrollUntilVisible(finder, -200, scrollable: vertical.first);
    }
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

/// Taps the app bar's back button.
Future<void> goBack(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Back').last);
  await settle(tester);
}

/// Switches the Inventory tab to Products, the flat list. It opens on
/// Remedies.
Future<void> showProducts(WidgetTester tester) =>
    tapAndSettle(tester, find.byKey(const ValueKey('view-products')));

/// Answers Add's "Where is it?" (asked on Save when no location was chosen)
/// with No location. With no locations set up it is not asked, so there is
/// nothing to answer (the note Save shows then is checked in
/// locations_outline_workflow_test.dart).
Future<void> answerNoLocation(WidgetTester tester) async {
  if (find.text('Where is it?').evaluate().isNotEmpty) {
    await tapAndSettle(tester, find.text('No location').last);
  }
}

/// A remedy chip on a protocol or guide, by what it reads to VoiceOver:
/// its label, then whether it is on hand ("Belladonna 30C, on hand").
Finder remedyChip(String label, String state) => find.bySemanticsLabel(
  RegExp('^${RegExp.escape(label)}, ${RegExp.escape(state)}'),
);

/// A section heading on a page, such as a condition on the Protocols tab.
Finder sectionHeading(String text) => find.byElementPredicate((element) {
  final widget = element.widget;
  if (widget is! Text) return false;
  if (widget.data == text &&
      element.findAncestorWidgetOfExactType<SectionLabel>() != null) {
    return true;
  }
  // A condition on the Protocols tab: its name, not its closed types.
  if (widget.data == text &&
      widget.key == null &&
      element.findAncestorWidgetOfExactType<ConditionHeading>() != null) {
    return true;
  }
  // A FormCaption (a FormSection's title): in capitals, a heading.
  final heading = element.findAncestorWidgetOfExactType<Semantics>();
  return widget.data == text.toUpperCase() &&
      (heading?.properties.header ?? false) &&
      element.findAncestorWidgetOfExactType<FormCaption>() != null;
}, description: 'section heading "$text"');

/// A remedy in the protocol editor, by its label ("Belladonna 30C").
Finder remedyRow(String label) =>
    find.bySemanticsLabel(RegExp('^${RegExp.escape(label)}, '));

/// A product's row in a list, by its full title ("Arnica montana 30C"):
/// the row shows the potency in its badge and the name beside it.
Finder productRow(String title) => find.byWidgetPredicate(
  (w) => w is ProductRow && w.product.title == title,
  description: 'product row "$title"',
);

/// A count in the header card of a remedy or product page, by its label
/// ("in all", "locations"), showing [value].
Finder headerStat(String value, String label) => find.descendant(
  of: find.byKey(ValueKey('stat-$label')),
  matching: find.text(value),
);

/// A potency's heading on a remedy's page ("30C"), with its badge.
Finder potencyHeading(String potency) =>
    find.byKey(ValueKey('potency-$potency'));

/// A remedy's row on the protocol page, by its label ("Belladonna 30C").
Finder remedyOnPage(String label) => find.byWidgetPredicate(
  (w) => w is StepRemedyLine && w.check.remedy.label == label,
  description: 'remedy row "$label"',
);

/// A step's card header on the protocol page, as it is read out: "Take",
/// "If pain", "Later, after 3 days".
Finder stepTitle(String text) => find.byWidgetPredicate(
  (w) =>
      w is Semantics &&
      w.key == const ValueKey('step-title') &&
      w.properties.label == text,
  description: 'step title "$text"',
);

/// Opens a line's "+ Add…" menu ([line] is its id: '0', 'g0') and chooses
/// [choice]: 'if', 'next' or 'instructions'.
Future<void> addToLine(WidgetTester tester, String line, String choice) async {
  await reveal(tester, find.byKey(ValueKey('add-more-$line')));
  await tapAndSettle(tester, find.byKey(ValueKey('add-more-$line')));
  await tapAndSettle(tester, find.byKey(ValueKey('add-$choice-$line')));
}
