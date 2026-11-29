import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    guard let appDelegate = UIApplication.shared.delegate as? AppDelegate else {
      return
    }
    for context in connectionOptions.urlContexts {
      _ = appDelegate.handleLearnURL(context.url, notifyFlutter: false)
    }
  }

  override func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
    guard let appDelegate = UIApplication.shared.delegate as? AppDelegate else {
      super.scene(scene, openURLContexts: contexts)
      return
    }
    var unhandled = Set<UIOpenURLContext>()
    for context in contexts {
      if !appDelegate.handleLearnURL(context.url, notifyFlutter: true) {
        unhandled.insert(context)
      }
    }
    if !unhandled.isEmpty {
      super.scene(scene, openURLContexts: unhandled)
    }
  }
}
