// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "swift-html",
    products: [
        .library(name: "HTML", targets: ["HTML"]),
    ],
    targets: [
        .target(name: "HTML", path: "Sources/HTML"),
        .testTarget(
            name: "HTMLTests",
            dependencies: ["HTML"],
            path: "Tests",
            resources: [.copy("Conformance")]
        ),
    ]
)