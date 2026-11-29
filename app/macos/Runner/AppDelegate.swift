import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  struct FileOpenDelivery {
    let id: String
    let path: String

    var arguments: [String: String] {
      ["id": id, "path": path]
    }
  }

  var pendingFile: FileOpenDelivery?

  override func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.setActivationPolicy(.regular)
    NSApp.activate(ignoringOtherApps: true)
    if ProcessInfo.processInfo.environment["KAIWE_GEMMA_SMOKE"] == "1" {
      ProcessInfo.processInfo.disableAutomaticTermination("Kaiwe Gemma smoke test")
    }
  }
  
  override func application(_ sender: NSApplication, openFile filename: String) -> Bool {
    if filename.hasSuffix(".learn") {
      let delivery = FileOpenDelivery(id: UUID().uuidString, path: filename)
      pendingFile = delivery

      // If the app is already running and MainFlutterWindow is initialized, notify Flutter
      if let window = NSApplication.shared.windows.first(where: { $0 is MainFlutterWindow }),
         let controller = window.contentViewController as? FlutterViewController {
        let channel = FlutterMethodChannel(
          name: "com.kaiwe.app/file_open",
          binaryMessenger: controller.engine.binaryMessenger
        )
        channel.invokeMethod("onFileOpened", arguments: delivery.arguments)
      }
      return true
    }
    return false
  }

  func acknowledgeFileOpen(id: String) -> Bool {
    guard pendingFile?.id == id else { return false }
    pendingFile = nil
    return true
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return ProcessInfo.processInfo.environment["KAIWE_GEMMA_SMOKE"] != "1"
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
