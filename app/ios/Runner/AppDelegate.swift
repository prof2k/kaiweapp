import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private struct FileOpenDelivery {
    let id: String
    let path: String

    var arguments: [String: String] {
      ["id": id, "path": path]
    }
  }

  private var pendingFile: FileOpenDelivery?
  private var fileOpenChannel: FlutterMethodChannel?
  private var appleInferenceChannel: AppleInferenceChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let url = launchOptions?[.url] as? URL {
      _ = handleLearnURL(url, notifyFlutter: false)
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey : Any] = [:]
  ) -> Bool {
    if handleLearnURL(url, notifyFlutter: true) { return true }
    return super.application(app, open: url, options: options)
  }

  func configureFileOpenChannel(binaryMessenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.kaiwe.app/file_open",
      binaryMessenger: binaryMessenger
    )
    channel.setMethodCallHandler { [weak self] (call, result) in
      switch call.method {
      case "getPendingFile":
        result(self?.pendingFile?.arguments)
      case "acknowledgeFileOpen":
        guard let deliveryId = call.arguments as? String else {
          result(false)
          return
        }
        result(self?.acknowledgeFileOpen(id: deliveryId) ?? false)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    fileOpenChannel = channel
  }

  @discardableResult
  func handleLearnURL(_ url: URL, notifyFlutter: Bool) -> Bool {
    // WhatsApp and other apps may hand over a .learn bundle as .zip or with
    // no extension; the importer validates the package contents.
    guard url.isFileURL,
          ["learn", "zip", ""].contains(url.pathExtension.lowercased())
    else { return false }
    do {
      let stagedPath = try stageLearnFile(url)
      let delivery = FileOpenDelivery(id: UUID().uuidString, path: stagedPath)
      pendingFile = delivery
      if notifyFlutter {
        fileOpenChannel?.invokeMethod("onFileOpened", arguments: delivery.arguments)
      }
      return true
    } catch {
      NSLog("Kaiwe could not stage the opened .learn file: %@", String(describing: error))
      return false
    }
  }

  private func acknowledgeFileOpen(id: String) -> Bool {
    guard pendingFile?.id == id else { return false }
    pendingFile = nil
    return true
  }

  private func stageLearnFile(_ sourceURL: URL) throws -> String {
    let accessed = sourceURL.startAccessingSecurityScopedResource()
    defer {
      if accessed { sourceURL.stopAccessingSecurityScopedResource() }
    }

    let supportDirectory = try FileManager.default.url(
      for: .applicationSupportDirectory,
      in: .userDomainMask,
      appropriateFor: nil,
      create: true
    )
    let incomingDirectory = supportDirectory.appendingPathComponent(
      "IncomingLearnFiles",
      isDirectory: true
    )
    try FileManager.default.createDirectory(
      at: incomingDirectory,
      withIntermediateDirectories: true
    )
    let destination = incomingDirectory.appendingPathComponent(
      "\(UUID().uuidString)-\(sourceURL.deletingPathExtension().lastPathComponent).learn"
    )
    try FileManager.default.copyItem(at: sourceURL, to: destination)
    return destination.path
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()
    configureFileOpenChannel(binaryMessenger: messenger)
    appleInferenceChannel = AppleInferenceChannel(messenger: messenger)
  }
}
