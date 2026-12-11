// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "ComposeProjectClaimKit",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .tvOS(.v16),
        .watchOS(.v9)
    ],
    products: [
        .library(name: "ComposeProjectClaimKit", targets: ["ComposeProjectClaimKit"]),
        .executable(name: "ComposeProjectClaimDemo", targets: ["ComposeProjectClaimDemo"])
    ],
    targets: [
        .target(name: "ComposeProjectClaimKit"),
        .executableTarget(name: "ComposeProjectClaimDemo", dependencies: ["ComposeProjectClaimKit"]),
        .testTarget(name: "ComposeProjectClaimKitTests", dependencies: ["ComposeProjectClaimKit"],
                    resources: [.copy("Blind"), .copy("Oracle")])
    ],
    swiftLanguageModes: [.v6]
)
