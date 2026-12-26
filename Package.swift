// swift-tools-version: 6.0

import PackageDescription

let package = Package(
  name: "BeamMac",
  platforms: [
    .macOS(.v14)
  ],
  products: [
    .executable(name: "BeamMac", targets: ["BeamMac"])
  ],
  dependencies: [
    .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.9.2")
  ],
  targets: [
    .executableTarget(
      name: "BeamMac",
      dependencies: [.product(name: "Sparkle", package: "Sparkle")],
      path: "Sources/BeamMac"
    ),
    .testTarget(
      name: "BeamMacTests",
      dependencies: ["BeamMac"],
      path: "Tests/BeamMacTests"
    ),
  ]
)
