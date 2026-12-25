// swift-tools-version: 6.0
import PackageDescription

// All of Lacuna's logic. It has no user interface and no dependencies, and is tested on Linux and macOS.
let package = Package(
    name: "LacunaKit",
    platforms: [.iOS("26.0"), .macOS("15.0")],
    products: [.library(name: "LacunaKit", targets: ["LacunaKit"])],
    targets: [
        // On Apple's systems SQLite is a system module; on Linux this gives it a name.
        .systemLibrary(name: "CSQLite", providers: [.apt(["libsqlite3-dev"])]),
        .target(name: "LacunaKit", dependencies: [.target(name: "CSQLite", condition: .when(platforms: [.linux]))]),
        // Prints questions to read by eye: swift run samples meaning 40
        .executableTarget(name: "samples", dependencies: ["LacunaKit"]),
        .testTarget(name: "LacunaKitTests", dependencies: ["LacunaKit"], resources: [.copy("Fixtures")]),
    ],
    swiftLanguageModes: [.v6]
)
