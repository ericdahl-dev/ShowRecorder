// swift-tools-version: 6.2
import PackageDescription

/// A module from ShowKit, the package shared with SoundcheckPlayer (ShowKit#3).
func showKit(_ name: String) -> Target.Dependency { .product(name: name, package: "ShowKit") }

let package = Package(
    name: "ShowRecorderKit",
    platforms: [.iOS("26.0"), .macOS("26.0"), .watchOS("26.0")],
    products: [
        .library(name: "Recording", targets: ["Recording"]),
        .library(name: "ShowReport", targets: ["ShowReport"]),
        .library(name: "TakeActivity", targets: ["TakeActivity"]),
        .library(name: "WatchRemote", targets: ["WatchRemote"]),
        .library(name: "TelemetrySinks", targets: ["TelemetrySinks"]),
    ],
    // ShowKit (ShowRecorder #531, ShowKit#3): the modules shared with SoundcheckPlayer. Pinned exactly; a change there is a
    // ShowKit release and then a bump here. Sentry and PostHog: only TelemetrySinks uses these (ADR 0007), pinned exactly:
    // a new SDK version is its own reviewed change.
    dependencies: [
        .package(url: "https://github.com/ericdahl-dev/ShowKit", exact: "0.9.11"),
        .package(url: "https://github.com/getsentry/sentry-cocoa", exact: "9.32.0"),
        .package(url: "https://github.com/PostHog/posthog-ios", exact: "3.93.3"),
    ],
    targets: [
        // The recorder: Ready state, meters, Shows and Takes. No platform audio frameworks.
        .target(name: "Recording", dependencies: [showKit("AudioIO"), showKit("BroadcastWave"), showKit("MixerLink"), "ShowReport", "ProjectExport", showKit("Destinations"), showKit("TakeFile"), showKit("Shows"), showKit("AutoGain"), "WatchRemote", showKit("Telemetry"), showKit("Meters"), showKit("Appearance")]),
        // The Show report (Report.html and Channels.csv) built from a Show folder's Take.json files and Stems.
        .target(name: "ShowReport", dependencies: [showKit("TakeFile"), showKit("Destinations"), showKit("BroadcastWave")]),
        // DAW projects (Reaper first) from a Show's Takes. Pure rendering, no file access.
        .target(name: "ProjectExport", dependencies: [showKit("MixerLink")]),
        // The running Take as a Live Activity: what it shows and when it starts, updates and ends. Shared by the
        // app and its widget extension, so it depends on nothing else here.
        .target(name: "TakeActivity"),
        // The Apple Watch remote (#100): what the watch shows and the three commands it sends, and how each side
        // handles them. Pure logic, no WatchConnectivity, so the iPhone app and the watch app share it.
        .target(name: "WatchRemote"),
        // The app's Telemetry sinks: crashes and handled failures to GlitchTip (Sentry SDK), usage to PostHog.
        .target(name: "TelemetrySinks", dependencies: [
            showKit("Telemetry"),
            // Sentry-Dynamic, not Sentry: the static "Sentry" xcframework still lands in the app as Sentry.framework
            // but ships no dSYMs, so every upload warned "Upload Symbols Failed" (v1.3.2). Sentry-Dynamic carries
            // its dSYMs, which Xcode copies into the archive. Same module (`import Sentry`), same pinned release.
            .product(name: "Sentry-Dynamic", package: "sentry-cocoa"),
            .product(name: "PostHog", package: "posthog-ios"),
        ]),
        .testTarget(name: "TakeActivityTests", dependencies: ["TakeActivity"]),
        .testTarget(name: "WatchRemoteTests", dependencies: ["WatchRemote"]),
        .testTarget(name: "TelemetrySinksTests", dependencies: ["TelemetrySinks", showKit("Telemetry")]),
        .testTarget(name: "RecordingTests", dependencies: ["Recording", showKit("AudioIO"), showKit("MixerLink"), showKit("Destinations"), showKit("AutoGain"), "WatchRemote", showKit("Telemetry")]),
        .testTarget(name: "ShowReportTests", dependencies: ["ShowReport", "Recording", showKit("AudioIO"), showKit("MixerLink"), showKit("BroadcastWave"), "ProjectExport"]),
        .testTarget(name: "ProjectExportTests", dependencies: ["ProjectExport", "Recording", showKit("AudioIO"), showKit("MixerLink")]),
    ]
)
