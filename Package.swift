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
  targets: [
    .executableTarget(
      name: "BeamMac",
      path: "Sources/BeamMac"
    ),
    // Design drafts with sample data. script/design_lab.sh runs them; the app never contains them.
    .executableTarget(
      name: "DesignLab",
      path: "Sources/DesignLab",
      exclude: ["Localizable.xcstrings", "Icon"]
    ),
  ]
)
