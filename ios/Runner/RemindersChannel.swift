import Flutter
import UserNotifications

/// Native side of `lib/infrastructure/reminders.dart`: schedules expiry
/// reminders as local notifications. Everything stays on the device.
///
/// Written against Apple's documented UserNotifications API (iOS 10+) on a
/// Windows machine and not yet compiled; the first Codemagic build is its
/// first compile.
class RemindersChannel: NSObject {
  private static let prefix = "expiry-"

  init(messenger: FlutterBinaryMessenger) {
    super.init()
    let channel = FlutterMethodChannel(
      name: "com.xaleth.aurum/reminders", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "requestPermission":
        Self.requestPermission(result: result)
      case "replace":
        let args = call.arguments as? [String: Any]
        let reminders = args?["reminders"] as? [[String: Any]] ?? []
        Self.replace(reminders, result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func requestPermission(result: @escaping FlutterResult) {
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) {
      granted, _ in
      DispatchQueue.main.async { result(granted) }
    }
  }

  /// Removes every pending expiry reminder, then adds [reminders]. Only
  /// this app's expiry reminders (ids starting "expiry-") are touched.
  private static func replace(_ reminders: [[String: Any]], result: @escaping FlutterResult) {
    let center = UNUserNotificationCenter.current()
    center.getPendingNotificationRequests { pending in
      let old = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
      center.removePendingNotificationRequests(withIdentifiers: old)

      for reminder in reminders {
        guard let id = reminder["id"] as? String,
          let year = reminder["year"] as? Int,
          let month = reminder["month"] as? Int,
          let day = reminder["day"] as? Int,
          let hour = reminder["hour"] as? Int,
          let title = reminder["title"] as? String,
          let body = reminder["body"] as? String
        else { continue }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        // Calendar components with no time zone fire at that wall-clock
        // time wherever the phone is.
        var when = DateComponents()
        when.year = year
        when.month = month
        when.day = day
        when.hour = hour
        when.minute = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
      }
      DispatchQueue.main.async { result(nil) }
    }
  }
}
