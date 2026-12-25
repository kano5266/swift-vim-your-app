import Testing
import UIKit

final class App: UIResponder, UIApplicationDelegate {}

@objc(Scene) final class Scene: UIResponder, UIWindowSceneDelegate {
  func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
    Task {
      try? await Task.sleep(for: .milliseconds(500))
      let code: CInt = await Testing.__swiftPMEntryPoint(passing: nil)
      exit(code)
    }
  }
}

UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(App.self))
