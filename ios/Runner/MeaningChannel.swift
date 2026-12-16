import Flutter
import NaturalLanguage

/// Native side of `lib/infrastructure/meaning.dart`: how close in meaning a
/// search is to each protocol, with Apple's on-device sentence embeddings
/// (NaturalLanguage, iOS 14+). Nothing leaves the phone.
///
/// Written against Apple's documented `NLEmbedding.sentenceEmbedding(for:)`
/// and `distance(between:and:distanceType:)` on a Windows machine and not
/// yet compiled; the next Codemagic build is its first compile.
class MeaningChannel: NSObject {
  init(messenger: FlutterBinaryMessenger) {
    super.init()
    let channel = FlutterMethodChannel(name: "com.xaleth.aurum/meaning", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "distances" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let args = call.arguments as? [String: Any],
        let query = args["query"] as? String,
        let texts = args["texts"] as? [String]
      else {
        result(FlutterError(code: "badArguments", message: "Missing query or texts", details: nil))
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        let distances = Self.distances(query: query, texts: texts)
        DispatchQueue.main.async { result(distances) }
      }
    }
  }

  /// Cosine distance from the query to each text (0 the same, 2 opposite),
  /// or nil when the device has no sentence model for the language.
  private static func distances(query: String, texts: [String]) -> [Double]? {
    let recognizer = NLLanguageRecognizer()
    recognizer.processString(query + " " + texts.prefix(20).joined(separator: " "))
    let language = recognizer.dominantLanguage ?? .english
    guard let embedding = NLEmbedding.sentenceEmbedding(for: language)
      ?? NLEmbedding.sentenceEmbedding(for: .english)
    else { return nil }
    let lowered = query.lowercased()
    return texts.map { text in
      embedding.distance(between: lowered, and: text.lowercased(), distanceType: .cosine)
    }
  }
}
