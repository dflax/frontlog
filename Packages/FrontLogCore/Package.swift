// swift-tools-version: 6.2
import PackageDescription

let package = Package(
	name: "FrontLogCore",
	platforms: [.iOS("27.0"), .macOS("27.0")],
	products: [.library(name: "FrontLogCore", targets: ["FrontLogCore"])],
	targets: [
		.target(name: "FrontLogCore"),
		.testTarget(name: "FrontLogCoreTests", dependencies: ["FrontLogCore"], resources: [.copy("Fixtures")]),
	]
)
