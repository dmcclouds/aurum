import 'package:aurum/features/common/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<TextStyle> _styleAt(
  WidgetTester tester,
  String title, {
  required double scale,
  double width = 300,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: PageTitleText(
                title,
                textKey: const ValueKey('t'),
                style: const TextStyle(fontSize: 34),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return tester.widget<SelectableText>(find.byKey(const ValueKey('t'))).style!;
}

double _wordWidth(String word, TextStyle style, double scale) {
  final painter = TextPainter(
    text: TextSpan(text: word, style: style),
    textScaler: TextScaler.linear(scale),
    textDirection: TextDirection.ltr,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

void main() {
  testWidgets('a long word at 200% shrinks the title until it fits, never '
      'breaking inside the word', (tester) async {
    final style = await _styleAt(tester, 'Anaphylaxis', scale: 2, width: 300);
    expect(style.fontSize, lessThan(34));
    expect(_wordWidth('Anaphylaxis', style, 2), lessThanOrEqualTo(300));
  });

  testWidgets('words that fit keep the size, wrapping between words', (
    tester,
  ) async {
    final style = await _styleAt(
      tester,
      'Colds and Flu › First Sign',
      scale: 1,
    );
    expect(style.fontSize, 34);
  });

  testWidgets('types show on one line, as many as fit, then how many more', (
    tester,
  ) async {
    const types = [
      'Abdominal',
      'Back',
      'Chest',
      'Face',
      'Heels',
      'Joints',
      'Knee',
      'Lower Back',
      'Neck',
      'Ovulation',
      'Stomach',
      'Teeth',
    ];
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 400,
              child: TypesPreview(types, style: TextStyle(fontSize: 14)),
            ),
          ),
        ),
      ),
    );
    final line = tester.widget<Text>(
      find.descendant(
        of: find.byType(TypesPreview),
        matching: find.byType(Text),
      ),
    );
    expect(line.data, startsWith('Abdominal · '));
    expect(line.data, matches(RegExp(r' and \d+ more$')));
    expect(line.maxLines, 1);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TypesPreview(['Gagging', 'Phlegm'], style: TextStyle()),
        ),
      ),
    );
    expect(find.text('Gagging · Phlegm'), findsOneWidget);
  });
}
