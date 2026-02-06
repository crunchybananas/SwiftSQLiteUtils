// swift-tools-version: 6.0

import PackageDescription

let package = Package(
  name: "SwiftSQLiteUtils",
  platforms: [
    .macOS(.v14),
    .iOS(.v17),
    .tvOS(.v17),
    .watchOS(.v10),
  ],
  products: [
    .library(name: "SwiftSQLiteUtils", targets: ["SwiftSQLiteUtils"]),
  ],
  targets: [
    .target(
      name: "SwiftSQLiteUtils",
      linkerSettings: [.linkedLibrary("sqlite3")]
    ),
    .testTarget(
      name: "SwiftSQLiteUtilsTests",
      dependencies: ["SwiftSQLiteUtils"]
    ),
  ]
)
