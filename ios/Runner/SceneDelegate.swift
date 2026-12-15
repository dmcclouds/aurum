import CloudKit
import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  /// An Aurum sharing invitation opened while Aurum is running. One that
  /// launches Aurum arrives in the scene's connection options instead,
  /// which CloudKitChannel receives as a Flutter scene delegate.
  func windowScene(
    _ windowScene: UIWindowScene,
    userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata
  ) {
    (UIApplication.shared.delegate as? AppDelegate)?.cloudKitChannel?.acceptShare(
      cloudKitShareMetadata)
  }
}
