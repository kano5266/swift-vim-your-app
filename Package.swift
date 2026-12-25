// swift-tools-version:6.2
import PackageDescription

let package = Package(
  name: "VimYourApp",
  platforms: [.macOS(.v14), .iOS("17.4")],
  products: [.library(name: "VimYourApp", targets: ["VimYourApp"])],
  targets: [
    .target(name: "VimYourApp", swiftSettings: [.defaultIsolation(MainActor.self)]),
    .executableTarget(name: "VimYourAppDemo", dependencies: ["VimYourApp"], path: "Examples/VimYourAppDemo",
                      swiftSettings: [.defaultIsolation(MainActor.self)]),
    .testTarget(name: "VimYourAppTests", dependencies: ["VimYourApp"], swiftSettings: [.defaultIsolation(MainActor.self)]),
  ]
)
