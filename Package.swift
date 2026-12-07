// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "Termich", platforms: [.macOS(.v13)], dependencies: [.package(path: "Vendor/SwiftTerm")], targets: [.binaryTarget(name: "Sparkle", path: "Vendor/Sparkle/Sparkle.xcframework"), .executableTarget(name: "Termich", dependencies: [.product(name: "SwiftTerm", package: "SwiftTerm"), "Sparkle"], linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])])])
