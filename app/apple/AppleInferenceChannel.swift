import Foundation
import FoundationModels
import FirebaseAILogic
import FirebaseCore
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
    case "localStatus":
      if #available(iOS 26.0, macOS 26.0, *) {
        switch SystemLanguageModel.default.availability {
        case .available:
          result("available")
        case .unavailable(.appleIntelligenceNotEnabled):
          result("disabled")
        case .unavailable(.modelNotReady):
          result("not_ready")
        case .unavailable(.deviceNotEligible):
          result("not_eligible")
        default:
          result("unknown")
        }
      } else {
        result("os_unsupported")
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
        activeRequests[id] == nil
      else {
        result(FlutterError(code: "invalid_request", message: "Invalid Kaiwe inference request.", details: nil))
        return
      }
      let cloudModel = arguments["cloudModel"] as? String
      let cloudLocation = arguments["cloudLocation"] as? String
      let useLimitedUseAppCheckTokens = arguments["useLimitedUseAppCheckTokens"] as? Bool ?? false
      let maximumTokens = arguments["maximumTokens"] as? Int
      let streaming = arguments["streaming"] as? Bool ?? false
      activeRequests[id] = Task { @MainActor in
        defer { activeRequests.removeValue(forKey: id) }
        do {
          try Task.checkCancellation()
          let text = try await generate(
            prompt: prompt,
            instructions: instructions,
            maximumTokens: maximumTokens,
            cloudModel: cloudModel,
            cloudLocation: cloudLocation,
            useLimitedUseAppCheckTokens: useLimitedUseAppCheckTokens,
            onOutput: streaming ? { text in
              self.channel.invokeMethod("output", arguments: ["id": id, "text": text])
            } : nil
          )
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
    maximumTokens: Int?,
    cloudModel: String?,
    cloudLocation: String?,
    useLimitedUseAppCheckTokens: Bool,
    onOutput: ((String) -> Void)?
  ) async throws -> String {
    guard #available(iOS 26.0, macOS 26.0, *) else { throw ModelUnavailable() }

    let session: LanguageModelSession
    if let cloudModel {
      guard #available(iOS 27.0, macOS 27.0, *) else { throw ModelUnavailable() }
      // Flutter initializes the default app and activates its App Check
      // provider before invoking this method.
      guard let app = FirebaseApp.app(), let cloudLocation else { throw ModelUnavailable() }
      let ai = FirebaseAI.firebaseAI(
        app: app,
        backend: .agentPlatform(location: cloudLocation),
        useLimitedUseAppCheckTokens: useLimitedUseAppCheckTokens
      )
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
    if let onOutput {
      var text = ""
      for try await snapshot in session.streamResponse(to: prompt, options: options) {
        try Task.checkCancellation()
        text = snapshot.content
        onOutput(text)
      }
      return text
    }
    return try await session.respond(to: prompt, options: options).content
  }

  private struct ModelUnavailable: Error {}
}
