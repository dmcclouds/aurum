import Flutter
import UIKit

/// Aurum protocol files ("Fever.aurum") opened in Aurum, from Messages,
/// Mail, Files or AirDrop. Each file's text waits here until Dart takes it
/// ("take"); "opened" tells Dart one is waiting. A file that launched Aurum
/// waits until Dart is ready to ask.
class OpenedFilesChannel: NSObject {
  private let channel: FlutterMethodChannel
  private var pending: [String] = []

  /// Larger is not a file of protocols: left unread.
  private static let maxBytes = 5_000_000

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
        result(self.pending.isEmpty ? nil : self.pending.removeFirst())
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Reads each Aurum file among [contexts]. True when it took one.
  func open(_ contexts: Set<UIOpenURLContext>) -> Bool {
    var took = false
    for context in contexts where context.url.pathExtension.lowercased() == "aurum" {
      let url = context.url
      let scoped = url.startAccessingSecurityScopedResource()
      defer { if scoped { url.stopAccessingSecurityScopedResource() } }
      guard let data = try? Data(contentsOf: url), data.count <= Self.maxBytes,
        let text = String(data: data, encoding: .utf8)
      else { continue }
      pending.append(text)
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
