// swift-tools-version: 6.4
// The swift-tools-version declares the minimum version of Swift required to build this package.

import Foundation
import PackageDescription

let explicitPlatforms = ProcessInfo.processInfo.environment["DISABLE_EXPLICIT_PLATFORMS"] != "1"

let packagePlatforms: [SupportedPlatform]? = {
  if !explicitPlatforms {
    return nil
  }

  return [
    .macOS(.v15),
    .iOS(.v18),
  ]
}()

func swiftSettings(_ settings: PackageDescription.SwiftSetting...) -> [PackageDescription
  .SwiftSetting]
{
  [
    .swiftLanguageMode(.v6),
    .strictMemorySafety(),
    .defaultIsolation(.none),
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("ImmutableWeakCaptures"),
    .enableUpcomingFeature("InternalImportsByDefault"),
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
  ] + settings
}

let package = Package(
  name: "ChartGallery",
  platforms: packagePlatforms,
  products: [.executable(name: "chart-gallery", targets: ["ChartGallery"])],
  dependencies: [
    .package(name: "swift-tui-charts", path: ".."),
    .package(url: "https://github.com/SwiftTUI/swift-tui.git", exact: "1.0.0-alpha.12"),
    .package(url: "https://github.com/SwiftTUI/swift-tui-core.git", exact: "1.0.0-alpha.13"),
  ],
  targets: [
    .executableTarget(
      name: "ChartGallery",
      dependencies: [
        .product(name: "SwiftTUICharts", package: "swift-tui-charts"),
        .product(name: "SwiftTUI", package: "swift-tui"),
      ],
      swiftSettings: swiftSettings()),
    .testTarget(
      name: "ChartGalleryTests",
      dependencies: [
        "ChartGallery",
        .product(name: "SwiftTUICharts", package: "swift-tui-charts"),
        .product(name: "SwiftTUI", package: "swift-tui"),
        .product(name: "SwiftTUITestSupport", package: "swift-tui-core"),
      ],
      swiftSettings: swiftSettings()),
  ]
)
