// swift-tools-version: 5.9
import PackageDescription
import AppleProductTypes
let package = Package(name: "Grimoire", platforms: [.iOS(.v17)], products: [.iOSApplication(name: "Grimoire", targets: ["AppModule"], bundleIdentifier: "com.grimoire.production", teamIdentifier: "", displayVersion: "0.2.0", bundleVersion: "96", appIcon: .placeholder(icon: .star), accentColor: .presetColor(.purple), supportedDeviceFamilies: [.pad], supportedInterfaceOrientations: [.portrait, .landscapeLeft, .landscapeRight, .portraitUpsideDown])], targets: [.executableTarget(name: "AppModule", path: "Sources")])
