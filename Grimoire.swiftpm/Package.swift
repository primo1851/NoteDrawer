// swift-tools-version: 5.9
import PackageDescription
import AppleProductTypes
let package = Package(name: "Grimoire", platforms: [.iOS(.v17)], products: [.iOSApplication(name: "Grimoire", targets: ["AppModule"], bundleIdentifier: "com.primo.grimoire", teamIdentifier: "", displayVersion: "0.2.0", bundleVersion: "97", appIcon: .asset("AppIcon"), accentColor: .presetColor(.purple), supportedDeviceFamilies: [.pad], supportedInterfaceOrientations: [.portrait, .landscapeLeft, .landscapeRight, .portraitUpsideDown], capabilities: [.camera(purposeString: "Scan the pages of your paper notebooks. Pictures stay on this iPad.")])], targets: [.executableTarget(name: "AppModule", path: "Sources", resources: [.copy("Fonts")])])
