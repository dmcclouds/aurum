import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  // Held for the app's lifetime: a channel object released here would stop
  // answering Dart with no error on either side.
  // Not private: SceneDelegate hands it accepted sharing invitations.
  var cloudKitChannel: CloudKitChannel?
  private var textRecognitionChannel: TextRecognitionChannel?
  private var meaningChannel: MeaningChannel?
  private var openedFilesChannel: OpenedFilesChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Each custom channel gets its messenger from its own registrar, the
    // same way VeraLume registers its CloudKit channel.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "CloudKitChannel") {
      let channel = CloudKitChannel(messenger: registrar.messenger())
      cloudKitChannel = channel
      // Receives the launch options of a scene opened from a sharing
      // invitation (Flutter replays them to delegates added after launch).
      registrar.addSceneDelegate(channel)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "TextRecognitionChannel") {
      textRecognitionChannel = TextRecognitionChannel(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "MeaningChannel") {
      meaningChannel = MeaningChannel(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "OpenedFilesChannel") {
      let channel = OpenedFilesChannel(messenger: registrar.messenger())
      openedFilesChannel = channel
      // Receives files opened in Aurum, at launch and while running.
      registrar.addSceneDelegate(channel)
    }
  }
}
