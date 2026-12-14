import 'package:meta/meta.dart';

import 'product.dart';

/// One expiry reminder: on the 1st of a month at 9:00, naming what expires
/// in that month. Off unless the user turns reminders on, because many
/// people keep remedies well past the printed date.
@immutable
class ExpiryReminder {
  const ExpiryReminder({
    required this.year,
    required this.month,
    required this.titles,
  });

  final int year;
  final int month;

  /// What expires that month, A to Z.
  final List<String> titles;

  /// Unique per month, so rescheduling replaces rather than duplicates.
  String get id => 'expiry-$year-${month.toString().padLeft(2, '0')}';

  /// Local time: the 1st of the month at 9:00.
  DateTime get fireAt => DateTime(year, month, 1, reminderHour);

  String get title => 'Expiring in ${_monthNames[month - 1]}';

  /// "Arnica montana 30C, Sepia 200C and 3 more expire in March."
  String get body {
    final when = _monthNames[month - 1];
    if (titles.length == 1) return '${titles.single} expires in $when.';
    if (titles.length == 2) {
      return '${titles[0]} and ${titles[1]} expire in $when.';
    }
    return '${titles[0]}, ${titles[1]} and ${titles.length - 2} more '
        'expire in $when.';
  }

  @override
  bool operator ==(Object other) =>
      other is ExpiryReminder &&
      other.year == year &&
      other.month == month &&
      _sameList(other.titles, titles);

  @override
  int get hashCode => Object.hash(year, month, Object.hashAll(titles));
}

bool _sameList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// The hour reminders arrive, local time.
const reminderHour = 9;

/// How many months ahead reminders are scheduled. iOS keeps at most 64
/// pending notifications per app; a year is well inside that, and the plan
/// is refreshed every time the app opens or the inventory changes.
const reminderMonthsAhead = 12;

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// The reminders to schedule from [now]: one for each coming month in which
/// something expires, skipping a month whose reminder time has passed.
/// Products already marked Empty are left out; they are finished.
List<ExpiryReminder> planExpiryReminders(
  Iterable<Product> products,
  DateTime now, {
  int monthsAhead = reminderMonthsAhead,
}) {
  final byMonth = <(int, int), List<String>>{};
  for (final product in products) {
    final expires = product.expiresOn;
    if (expires == null || product.level == StockLevel.empty) continue;
    byMonth
        .putIfAbsent((expires.year, expires.month), () => [])
        .add(product.title);
  }

  final reminders = <ExpiryReminder>[];
  for (var step = 0; step <= monthsAhead; step++) {
    final first = DateTime(now.year, now.month + step);
    final titles = byMonth[(first.year, first.month)];
    if (titles == null) continue;
    final reminder = ExpiryReminder(
      year: first.year,
      month: first.month,
      titles: titles.toSet().toList()..sort(),
    );
    if (!reminder.fireAt.isAfter(now)) continue;
    reminders.add(reminder);
  }
  return reminders;
}
