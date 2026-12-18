import Flutter
import UIKit

/// Aurum files ("Fever.aurum") and backups ("Aurum backup.aurumbackup")
/// opened in Aurum, from Messages, Mail, Files or AirDrop. Each file's
/// extension and bytes wait here until Dart takes them ("take"); "opened"
/// tells Dart one is waiting. A file that launched Aurum waits until Dart
/// is ready to ask.
class OpenedFilesChannel: NSObject {
  private let channel: FlutterMethodChannel
  private var pending: [(String, Data)] = []

  /// The largest file of each kind read; larger is left unread.
  private static let maxBytes = ["aurum": 5_000_000, "aurumbackup": 200_000_000]

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.xaleth.aurum/files", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }
      switch call.method {
      case "take":
        if self.pending.isEmpty {
          result(nil)
        } else {
          let (ext, data) = self.pending.removeFirst()
          result(["extension": ext, "data": FlutterStandardTypedData(bytes: data)])
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Reads each Aurum file and backup among [contexts]. True when it
  /// took one.
  func open(_ contexts: Set<UIOpenURLContext>) -> Bool {
    var took = false
    for context in contexts {
      let url = context.url
      let ext = url.pathExtension.lowercased()
      guard let max = Self.maxBytes[ext] else { continue }
      let scoped = url.startAccessingSecurityScopedResource()
      defer { if scoped { url.stopAccessingSecurityScopedResource() } }
      guard let data = try? Data(contentsOf: url), data.count <= max
      else { continue }
      pending.append((ext, data))
      took = true
    }
    if took { channel.invokeMethod("opened", arguments: nil) }
    return took
  }
}

extension OpenedFilesChannel: FlutterSceneLifeCycleDelegate {
  /// Aurum launched by opening a file. Returns false so Flutter and other
  /// plugins still handle the connection as usual.
  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    if let contexts = connectionOptions?.urlContexts, !contexts.isEmpty {
      _ = open(contexts)
    }
    return false
  }

  /// A file opened while Aurum is running.
  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    return open(URLContexts)
  }
}
