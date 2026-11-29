import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var appleInferenceChannel: AppleInferenceChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()

    // Dynamically size the window to occupy a generous portion of the screen (e.g., 85% width and height)
    var targetWidth: CGFloat = 1440
    var targetHeight: CGFloat = 900
    if let screen = NSScreen.main {
      let screenFrame = screen.visibleFrame
      targetWidth = screenFrame.width * 0.85
      targetHeight = screenFrame.height * 0.85
    }

    var windowFrame = self.frame
    windowFrame.size = NSSize(width: targetWidth, height: targetHeight)

    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    self.center()

    // Enforce a minimum width of an iPad (768)
    self.minSize = NSSize(width: 768, height: 600)

    RegisterGeneratedPlugins(registry: flutterViewController)
    appleInferenceChannel = AppleInferenceChannel(
      messenger: flutterViewController.engine.binaryMessenger
    )

    // Setup MethodChannel for file association launching
    let channel = FlutterMethodChannel(
      name: "com.kaiwe.app/file_open",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    channel.setMethodCallHandler { (call, result) in
      switch call.method {
      case "getPendingFile":
        if let appDelegate = NSApplication.shared.delegate as? AppDelegate {
          result(appDelegate.pendingFile?.arguments)
        } else {
          result(nil)
        }
      case "acknowledgeFileOpen":
        guard
          let deliveryId = call.arguments as? String,
          let appDelegate = NSApplication.shared.delegate as? AppDelegate
        else {
          result(false)
          return
        }
        result(appDelegate.acknowledgeFileOpen(id: deliveryId))
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    super.awakeFromNib()

    DispatchQueue.main.async {
      self.makeKeyAndOrderFront(nil)
      NSApp.activate(ignoringOtherApps: true)
    }
  }
}
