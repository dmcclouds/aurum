import 'package:aurum/domain/reference_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a whole web address is a link; www. gets https', () {
    expect(
      referenceLink(' https://example.com/fever ').toString(),
      'https://example.com/fever',
    );
    expect(referenceLink('HTTP://example.com')?.host, 'example.com');
    expect(
      referenceLink('www.example.com/p60').toString(),
      'https://www.example.com/p60',
    );
  });

  test('a page, a lesson, words around a link, or no host are not links', () {
    for (final text in [
      'p. 60',
      'Lesson 3, 41:20',
      'see https://example.com',
      'https://localhost',
      'www.example',
      'example.com',
    ]) {
      expect(referenceLink(text), isNull, reason: text);
    }
  });
}
