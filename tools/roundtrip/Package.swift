// swift-tools-version: 6.0
import PackageDescription

// A package of its own, so that the app never contains any of this.
let package = Package(
    name: "RoundTrip",
    platforms: [.macOS(.v15)],
    dependencies: [.package(name: "NotesCore", path: "../..")],
    targets: [.executableTarget(name: "RoundTrip", dependencies: ["NotesCore"])]
)
