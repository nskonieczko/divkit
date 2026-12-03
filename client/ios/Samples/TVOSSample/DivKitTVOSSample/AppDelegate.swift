import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
  func application(
    _: UIApplication,
    configurationForConnecting connectingSceneSession: UISceneSession,
    options _: UIScene.ConnectionOptions
  ) -> UISceneConfiguration {
    UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
  }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?

  func scene(
    _ scene: UIScene,
    willConnectTo _: UISceneSession,
    options _: UIScene.ConnectionOptions
  ) {
    guard let windowScene = scene as? UIWindowScene else { return }
    let window = UIWindow(windowScene: windowScene)
    // Unit tests hosted by the app create their own windows.
    if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
      window.rootViewController = DivHostViewController()
    } else {
      window.rootViewController = UIViewController()
    }
    window.makeKeyAndVisible()
    self.window = window
  }
}
