import Foundation
import FoundationModels
import FirebaseAILogic
#if os(macOS)
import FlutterMacOS
#elseif os(iOS)
import Flutter
#endif

/// One Foundation Models bridge used by the iOS and macOS runners.
final class AppleInferenceChannel {
  private let channel: FlutterMethodChannel
  private var activeRequests: [String: Task<Void, Never>] = [:]

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.kaiwe.app/apple_inference",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "localAvailable":
      if #available(iOS 26.0, macOS 26.0, *) {
        result(SystemLanguageModel.default.isAvailable)
      } else {
        result(false)
      }
    case "cloudAdapterAvailable":
      if #available(iOS 27.0, macOS 27.0, *) {
        result(true)
      } else {
        result(false)
      }
    case "cancel":
      if let id = call.arguments as? String {
        activeRequests[id]?.cancel()
      }
      result(nil)
    case "generate":
      guard
        let arguments = call.arguments as? [String: Any],
        let id = arguments["id"] as? String,
        let prompt = arguments["prompt"] as? String,
        let instructions = arguments["instructions"] as? String,
        let streaming = arguments["streaming"] as? Bool,
        activeRequests[id] == nil
      else {
        result(FlutterError(code: "invalid_request", message: "Invalid Kaiwe inference request.", details: nil))
        return
      }
      let cloudModel = arguments["cloudModel"] as? String
      let maximumTokens = arguments["maximumTokens"] as? Int
      activeRequests[id] = Task { @MainActor in
        defer { activeRequests.removeValue(forKey: id) }
        do {
          try Task.checkCancellation()
          let text = try await generate(
            prompt: prompt,
            instructions: instructions,
            streaming: streaming,
            maximumTokens: maximumTokens,
            cloudModel: cloudModel
          ) { accumulatedText in
            channel.invokeMethod("output", arguments: ["id": id, "text": accumulatedText])
          }
          try Task.checkCancellation()
          result(text)
        } catch is CancellationError {
          result(FlutterError(code: "cancelled", message: nil, details: nil))
        } catch {
          let code = cloudModel == nil ? "local_unavailable" : "cloud_unavailable"
          let message = cloudModel == nil ? "The Apple on-device model could not finish this request."
            : "Firebase AI Logic could not finish this request. Check cloud availability and App Check."
          result(FlutterError(code: code, message: message, details: nil))
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  @MainActor
  private func generate(
    prompt: String,
    instructions: String,
    streaming: Bool,
    maximumTokens: Int?,
    cloudModel: String?,
    onOutput: (String) -> Void
  ) async throws -> String {
    guard #available(iOS 26.0, macOS 26.0, *) else { throw ModelUnavailable() }

    let session: LanguageModelSession
    if let cloudModel {
      guard #available(iOS 27.0, macOS 27.0, *) else { throw ModelUnavailable() }
      let ai = FirebaseAI.firebaseAI(backend: .googleAI())
      session = LanguageModelSession(
        model: ai.geminiLanguageModel(name: cloudModel),
        instructions: instructions
      )
    } else {
      let model = SystemLanguageModel.default
      guard model.isAvailable else { throw ModelUnavailable() }
      session = LanguageModelSession(model: model, instructions: instructions)
    }

    let options = GenerationOptions(maximumResponseTokens: maximumTokens)
    if !streaming {
      return try await session.respond(to: prompt, options: options).content
    }

    var text = ""
    for try await snapshot in session.streamResponse(to: prompt, options: options) {
      try Task.checkCancellation()
      text = snapshot.content
      onOutput(text)
    }
    return text
  }

  private struct ModelUnavailable: Error {}
}
