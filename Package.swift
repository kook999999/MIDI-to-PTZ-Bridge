// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MIDIToPTZBridge",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "MIDIToPTZBridge", targets: ["MIDIToPTZBridge"])],
    targets: [.executableTarget(name: "MIDIToPTZBridge")]
)
