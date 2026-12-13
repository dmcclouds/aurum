import Flutter
import UIKit
import Vision

/// Native side of `lib/infrastructure/text_recognition.dart`: reads the text
/// on a label photo with Apple's Vision framework, entirely on the device.
///
/// Written against Apple's documented `VNRecognizeTextRequest` API (iOS 13+)
/// on a Windows machine and not yet compiled; the first Codemagic build is
/// its first compile.
class TextRecognitionChannel: NSObject {
  init(messenger: FlutterBinaryMessenger) {
    super.init()
    let channel = FlutterMethodChannel(name: "com.xaleth.aurum/text", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "recognize" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let args = call.arguments as? [String: Any],
        let path = args["path"] as? String
      else {
        result(FlutterError(code: "badArguments", message: "Missing path", details: nil))
        return
      }
      Self.recognize(path: path, result: result)
    }
  }

  private static func recognize(path: String, result reply: @escaping FlutterResult) {
    // A failed perform can also invoke the request's completion with the
    // same error; Flutter forbids answering twice, so only the first wins.
    var answered = false
    let result: FlutterResult = { value in
      if answered { return }
      answered = true
      reply(value)
    }
    guard let image = UIImage(contentsOfFile: path), let cgImage = image.cgImage else {
      result(FlutterError(code: "unreadableImage", message: "Could not open the photo", details: nil))
      return
    }

    let request = VNRecognizeTextRequest { request, error in
      if let error = error {
        DispatchQueue.main.async {
          result(FlutterError(code: "recognitionFailed", message: error.localizedDescription, details: nil))
        }
        return
      }
      let observations = request.results as? [VNRecognizedTextObservation] ?? []
      // Top to bottom, as printed (Vision's y axis runs bottom to top).
      let lines = observations
        .sorted { $0.boundingBox.minY > $1.boundingBox.minY }
        .compactMap { $0.topCandidates(1).first?.string }
      DispatchQueue.main.async {
        result(lines.joined(separator: "\n"))
      }
    }
    request.recognitionLevel = .accurate
    // Remedy names are Latin; language correction "fixes" them into English.
    request.usesLanguageCorrection = false

    let orientation = CGImagePropertyOrientation(image.imageOrientation)
    DispatchQueue.global(qos: .userInitiated).async {
      let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
      do {
        try handler.perform([request])
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "recognitionFailed", message: error.localizedDescription, details: nil))
        }
      }
    }
  }
}

extension CGImagePropertyOrientation {
  init(_ orientation: UIImage.Orientation) {
    switch orientation {
    case .up: self = .up
    case .upMirrored: self = .upMirrored
    case .down: self = .down
    case .downMirrored: self = .downMirrored
    case .left: self = .left
    case .leftMirrored: self = .leftMirrored
    case .right: self = .right
    case .rightMirrored: self = .rightMirrored
    @unknown default: self = .up
    }
  }
}
