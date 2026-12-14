import 'package:aurum/domain/expiry_reminders.dart';
import 'package:aurum/domain/product.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

Product _expiring(
  String id,
  String name,
  CalendarDate date, {
  StockLevel? level,
}) => testProduct(
  id,
  name,
  potency: '30C',
  level: level,
).copyWith(expiresOn: () => date);

void main() {
  final now = DateTime(2026, 3, 10, 14);

  test('one reminder per month that has something expiring, on the 1st at '
      '9:00', () {
    final plan = planExpiryReminders([
      _expiring('a', 'Arnica montana', const CalendarDate(2026, 5, 20)),
      _expiring('b', 'Sepia', const CalendarDate(2026, 5)),
      _expiring('c', 'Bryonia alba', const CalendarDate(2026, 8, 3)),
    ], now);
    expect(plan.map((r) => r.id), ['expiry-2026-05', 'expiry-2026-08']);
    expect(plan.first.fireAt, DateTime(2026, 5, 1, 9));
    expect(plan.first.titles, ['Arnica montana 30C', 'Sepia 30C']);
  });

  test('skips this month once its 1st has passed, and anything already '
      'expired', () {
    final plan = planExpiryReminders([
      _expiring('a', 'Arnica montana', const CalendarDate(2026, 3, 28)),
      _expiring('b', 'Sepia', const CalendarDate(2025, 1)),
    ], now);
    expect(plan, isEmpty);
  });

  test('covers twelve months ahead, no further', () {
    final plan = planExpiryReminders([
      _expiring('a', 'Arnica montana', const CalendarDate(2027, 3, 5)),
      _expiring('b', 'Sepia', const CalendarDate(2027, 4, 5)),
    ], now);
    expect(plan.map((r) => r.id), ['expiry-2027-03']);
  });

  test('leaves out products marked Empty', () {
    final plan = planExpiryReminders([
      _expiring(
        'a',
        'Arnica montana',
        const CalendarDate(2026, 5),
        level: StockLevel.empty,
      ),
    ], now);
    expect(plan, isEmpty);
  });

  test('says plainly what expires', () {
    ExpiryReminder of(List<String> titles) =>
        ExpiryReminder(year: 2026, month: 5, titles: titles);
    expect(of(['Arnica montana 30C']).title, 'Expiring in May');
    expect(
      of(['Arnica montana 30C']).body,
      'Arnica montana 30C expires in May.',
    );
    expect(of(['A', 'B']).body, 'A and B expire in May.');
    expect(of(['A', 'B', 'C', 'D']).body, 'A, B and 2 more expire in May.');
  });
}
