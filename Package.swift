// swift-tools-version: 6.2
import PackageDescription

// The markdown parser, syntax highlighter and HTML renderer, which the app's
// Xcode project (project.yml) links. Plain Swift over Foundation: macOS is
// listed so its tests run with `swift test` on a Mac.
let package = Package(
    name: "MdEditKit",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "MarkdownKit", targets: ["MarkdownKit"]),
    ],
    targets: [
        .target(name: "MarkdownKit"),
        // The spec fixtures are read from disk by path, not bundled.
        .testTarget(name: "MarkdownKitTests", dependencies: ["MarkdownKit"], exclude: ["Fixtures"]),
    ]
)
