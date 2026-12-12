// swift-tools-version: 6.2
import PackageDescription

// Measures the short workout over the REAL engine. ShortWorkout.swift is a
// SYMLINK to the app's file, never a copy, so the rule measured is the rule
// shipped. Swift settings mirror the app target (see android/tools/swift-backup-probe).
// Run in the DEBUG configuration (the default of `swift run`): main.swift uses
// `@testable import DredfitCore` for the sanitizer and the band-entry dose, and
// only a debug build is compiled with testing enabled.
let package = Package(
    name: "session-floor",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(path: "../../ios/DredfitCore")
    ],
    targets: [
        .executableTarget(
            name: "SessionFloor",
            dependencies: [.product(name: "DredfitCore", package: "DredfitCore")],
            swiftSettings: [
                .defaultIsolation(MainActor.self),
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
                .enableUpcomingFeature("InferIsolatedConformances"),
                .enableUpcomingFeature("MemberImportVisibility")
            ]
        )
    ],
    swiftLanguageModes: [.v6]
)
