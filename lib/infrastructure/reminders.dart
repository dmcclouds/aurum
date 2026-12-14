import 'package:flutter/services.dart';

import '../domain/expiry_reminders.dart';

/// Local notifications for expiry reminders, scheduled on the device by
/// iOS (`ios/Runner/RemindersChannel.swift`). Nothing is sent anywhere.
abstract interface class ReminderScheduler {
  /// Asks for permission to notify. Returns whether it is granted.
  Future<bool> requestPermission();

  /// Replaces every scheduled expiry reminder with [reminders]. An empty
  /// list cancels them all.
  Future<void> replace(List<ExpiryReminder> reminders);
}

class NativeReminderScheduler implements ReminderScheduler {
  static const _channel = MethodChannel('com.xaleth.aurum/reminders');

  @override
  Future<bool> requestPermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestPermission') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> replace(List<ExpiryReminder> reminders) async {
    try {
      await _channel.invokeMethod<void>('replace', {
        'reminders': [
          for (final reminder in reminders)
            {
              'id': reminder.id,
              'year': reminder.year,
              'month': reminder.month,
              'day': 1,
              'hour': reminderHour,
              'title': reminder.title,
              'body': reminder.body,
            },
        ],
      });
    } on PlatformException {
      // Reminders are a convenience; failing to schedule never affects
      // the inventory.
    } on MissingPluginException {
      // Not on iOS (tests, other platforms).
    }
  }
}
