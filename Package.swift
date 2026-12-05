// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "Termich", platforms: [.macOS(.v13)], dependencies: [.package(path: "Vendor/SwiftTerm")], targets: [.executableTarget(name: "Termich", dependencies: [.product(name: "SwiftTerm", package: "SwiftTerm")])])
