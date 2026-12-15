// swift-tools-version: 6.0
// The app's logic: the site's data, its rules and the follow check. Plain
// Foundation, so it builds and tests on Linux as well as for iOS, and the
// app and its widgets share one copy.
import PackageDescription

let package = Package(
    name: "MergersKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "MergersKit", targets: ["MergersKit"]),
    ],
    targets: [
        .target(name: "MergersKit"),
        .testTarget(
            name: "MergersKitTests",
            dependencies: ["MergersKit"],
            resources: [.copy("Resources")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
