// swift-tools-version: 6.0
// Plattformunabhängige Logik von AnatomyXR (nur Foundation).
// Läuft auch unter Linux: swift test --package-path Packages/AnatomyCore
import PackageDescription

let package = Package(
    name: "AnatomyCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "AnatomyCore", targets: ["AnatomyCore"]),
    ],
    targets: [
        .target(name: "AnatomyCore"),
        .testTarget(name: "AnatomyCoreTests", dependencies: ["AnatomyCore"]),
    ]
)
