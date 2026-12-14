import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  // Held for the app's lifetime: a channel object released here would stop
  // answering Dart with no error on either side.
  private var cloudKitChannel: CloudKitChannel?
  private var textRecognitionChannel: TextRecognitionChannel?
  private var remindersChannel: RemindersChannel?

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
      cloudKitChannel = CloudKitChannel(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "TextRecognitionChannel") {
      textRecognitionChannel = TextRecognitionChannel(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "RemindersChannel") {
      remindersChannel = RemindersChannel(messenger: registrar.messenger())
    }
  }
}
