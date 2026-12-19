import CloudKit
import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  /// An Aurum sharing invitation opened while Aurum is running. One that
  /// launches Aurum arrives in the scene's connection options instead,
  /// which CloudKitChannel receives as a Flutter scene delegate.
  ///
  /// `override` only because FlutterSceneDelegate adopts
  /// UIWindowSceneDelegate, whose optional methods Swift lists as the
  /// class's own. Flutter does not implement this one (checked in 3.44.4's
  /// FlutterSceneDelegate.mm), so it must never call super: that sends a
  /// message nothing answers, and iOS ends the app (unrecognized
  /// selector), which crashed accepting an invitation.
  override func windowScene(
    _ windowScene: UIWindowScene,
    userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata
  ) {
    (UIApplication.shared.delegate as? AppDelegate)?.cloudKitChannel?.acceptShare(
      cloudKitShareMetadata)
  }
}
