import CloudKit
import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  /// An Aurum sharing invitation opened while Aurum is running. One that
  /// launches Aurum arrives in the scene's connection options instead,
  /// which CloudKitChannel receives as a Flutter scene delegate.
  ///
  /// FlutterSceneDelegate implements this too (passing it on to plugins),
  /// so this overrides it and still calls it. CloudKitChannel does not take
  /// that plugin call, so the invitation is accepted once.
  override func windowScene(
    _ windowScene: UIWindowScene,
    userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata
  ) {
    super.windowScene(windowScene, userDidAcceptCloudKitShareWith: cloudKitShareMetadata)
    (UIApplication.shared.delegate as? AppDelegate)?.cloudKitChannel?.acceptShare(
      cloudKitShareMetadata)
  }
}
