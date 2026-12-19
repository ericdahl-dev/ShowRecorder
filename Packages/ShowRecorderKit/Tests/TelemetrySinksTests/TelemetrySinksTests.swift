import Foundation
import PostHog
import Sentry
import Telemetry
import Testing
@testable import TelemetrySinks

/// The app's sinks (ADR 0007, #1026): what the Sentry SDK is allowed to collect, what PostHog receives, and what each
/// sink asks of its SDK. The SDKs sit behind `ErrorReportingClient` and `AnalyticsClient`, so these tests use fakes
/// and send nothing; the real calls are the few lines in SDKAdapters.swift.
@Suite("Telemetry sinks")
struct TelemetrySinksTests {
    @Test("Sentry sends to the showrecorder GlitchTip project with everything beyond crashes and errors off")
    func sentryOptions() {
        let options = Options()
        SentrySink.configure(options, environment: "testflight")
        #expect(options.dsn == SentrySink.dsn)
        #expect(SentrySink.dsn.hasSuffix("@errors.ericdahl.dev/12"))
        #expect(options.environment == "testflight")
        #expect(options.sendDefaultPii == false)
        #expect(options.tracesSampleRate == 0)
        #expect(options.enableAppHangTracking == false)
        #expect(options.enableAutoBreadcrumbTracking == false)
        #expect(options.enableNetworkTracking == false)
        #expect(options.enableCaptureFailedRequests == false)
    }

    @Test("PostHog makes no person profiles, no automatic events and no feature flag calls")
    func postHogConfig() {
        let config = PostHogConfig(projectToken: PostHogSink.projectToken, host: PostHogSink.host)
        PostHogSink.configure(config)
        #expect(config.personProfiles == .never)
        #expect(config.captureApplicationLifecycleEvents == false)
        #expect(config.captureScreenViews == false)
        #expect(config.preloadFeatureFlags == false)
        #expect(config.sendFeatureFlagEvent == false)
    }

    #if os(iOS) || targetEnvironment(macCatalyst)
    @Test("PostHog's rage-click detection is on by our setting, not the SDK's default (ADR 0007)")
    func postHogRageClicksOn() {
        let config = PostHogConfig(projectToken: PostHogSink.projectToken, host: PostHogSink.host)
        config.rageClickConfig.enabled = false
        PostHogSink.configure(config)
        #expect(config.rageClickConfig.enabled == true)
    }
    #endif

    @Test("PostHog gets the event's properties, tagged as the app")
    func postHogProperties() {
        let properties = PostHogSink.properties(
            for: .takeStopped(seconds: 90, channelCount: 18, dropouts: 1, cause: .stopped)
        )
        #expect(properties["app"] as? String == "showrecorder")
        #expect(properties["seconds"] as? Int == 90)
        #expect(properties["channel_count"] as? Int == 18)
        #expect(properties["dropouts"] as? Int == 1)
        #expect(properties["cause"] as? String == "stopped")
        #expect(properties.count == 5)
    }

    @Test("An event with nothing to add carries only the app tag")
    func postHogAppTagOnly() {
        let properties = PostHogSink.properties(for: .appOpened)
        #expect(properties.count == 1)
        #expect(properties["app"] as? String == "showrecorder")
    }

    @Test("PostHog uses the Owned Sites project, beside showrecorder.app's visits")
    func postHogProject() {
        #expect(PostHogSink.projectToken == "phc_uzsUUTbN2k3EJVDvtTGBtrRgPmdWrRxzxbLZcsw7Vvm4")
        #expect(PostHogSink.host == "https://us.i.posthog.com")
    }

    @Test("The environment names Debug, TestFlight and App Store builds")
    func environments() {
        #expect(TelemetryEnvironment.name(isDebugBuild: true, isTestFlight: false) == "debug")
        #expect(TelemetryEnvironment.name(isDebugBuild: true, isTestFlight: true) == "debug")
        #expect(TelemetryEnvironment.name(isDebugBuild: false, isTestFlight: true) == "testflight")
        #expect(TelemetryEnvironment.name(isDebugBuild: false, isTestFlight: false) == "appstore")
    }
}

@MainActor
@Suite("Sentry sink")
struct SentrySinkTests {
    @Test("start() starts Sentry for the environment, with the install ID as the user")
    func start() {
        let client = FakeErrorReporting()
        let sink = SentrySink(environment: "debug", client: client)
        let id = UUID()
        sink.start(installID: id)
        #expect(client.calls == ["start debug", "user \(id.uuidString)"])
    }

    @Test("A plan learned before Sentry starts, or before the switch is turned back on, is tagged again at start")
    func tierTagAtStart() {
        let client = FakeErrorReporting()
        let sink = SentrySink(environment: "debug", client: client)
        sink.setTier(.pro)
        let id = UUID()
        sink.start(installID: id)
        #expect(client.calls == ["tag tier pro", "start debug", "user \(id.uuidString)", "tag tier pro"])
    }

    @Test("stop() closes Sentry")
    func stop() {
        let client = FakeErrorReporting()
        SentrySink(environment: "debug", client: client).stop()
        #expect(client.calls == ["close"])
    }

    @Test("A usage event becomes a breadcrumb, so a crash shows what came before")
    func breadcrumb() {
        let client = FakeErrorReporting()
        SentrySink(environment: "debug", client: client).capture(.takeStarted(channelCount: 18, destinations: .both, mixerFamily: nil))
        #expect(client.calls == ["breadcrumb usage take_started"])
    }

    @Test("The plan is a tag on everything Sentry sends after, crashes included; unknown removes it")
    func tierTag() {
        let client = FakeErrorReporting()
        let sink = SentrySink(environment: "debug", client: client)
        sink.setTier(.free)
        sink.setTier(nil)
        #expect(client.calls == ["tag tier free", "untag tier"])
    }

    @Test("A handled failure is sent with its area, error type, domain and code as tags")
    func failure() {
        let client = FakeErrorReporting()
        let failure = TelemetryFailure(area: .repair, error: NSError(domain: "TestDomain", code: 7))
        SentrySink(environment: "debug", client: client).capture(failure)
        #expect(client.calls == ["message \(failure.summary)"])
        #expect(client.tags == [
            "area": "repair", "error_type": failure.errorType, "error_domain": "TestDomain", "error_code": "7",
        ])
    }

    @Test("Failure tags go on the failures reported inside, never after, and can't replace the four every failure has (#992)")
    func failureTags() {
        let client = FakeErrorReporting()
        let sink = SentrySink(environment: "debug", client: client)
        let failure = TelemetryFailure(area: .driveWrite, error: CocoaError(.fileWriteOutOfSpace))
        let standard = [
            "area": "drive_write", "error_type": failure.errorType, "error_domain": NSCocoaErrorDomain, "error_code": "640",
        ]

        sink.withFailureTags(["destination": "drive", "free_bytes_important": "1234", "free_bytes_available": "5678", "area": "x"]) {
            sink.capture(failure)
        }
        #expect(client.tags == standard.merging(
            ["destination": "drive", "free_bytes_important": "1234", "free_bytes_available": "5678"]) { kept, _ in kept })

        sink.capture(failure)
        #expect(client.tags == standard)
    }
}

@MainActor
@Suite("PostHog sink")
struct PostHogSinkTests {
    @Test("The first start() sets PostHog up once; events go out with the install ID as distinct ID")
    func firstStart() {
        let client = FakeAnalytics()
        let sink = PostHogSink(client: client)
        let id = UUID()
        sink.start(installID: id)
        sink.capture(.appOpened)
        #expect(client.calls == ["setup", "capture app_opened \(id.uuidString)"])
        #expect(client.lastProperties?["app"] as? String == "showrecorder")
    }

    @Test("stop() opts out and sends nothing more; start() again opts back in with the new ID, without a second setup")
    func stopAndRestart() {
        let client = FakeAnalytics()
        let sink = PostHogSink(client: client)
        sink.start(installID: UUID())
        sink.stop()
        sink.capture(.appOpened)
        let second = UUID()
        sink.start(installID: second)
        sink.capture(.showCreated)
        #expect(client.calls == ["setup", "optOut", "optIn", "capture show_created \(second.uuidString)"])
    }

    @Test("Once the plan is known, every event says it: free, trial or pro")
    func tierOnEvents() {
        let client = FakeAnalytics()
        let sink = PostHogSink(client: client)
        sink.start(installID: UUID())
        sink.capture(.appOpened)
        #expect(client.lastProperties?["tier"] == nil)
        sink.setTier(.trial)
        sink.capture(.appOpened)
        #expect(client.lastProperties?["tier"] as? String == "trial")
        sink.setTier(.pro)
        sink.capture(.appOpened)
        #expect(client.lastProperties?["tier"] as? String == "pro")
    }

    @Test("Every event says the build it came from: debug, testflight or appstore, the same name Sentry gets")
    func environmentOnEvents() {
        let client = FakeAnalytics()
        let sink = PostHogSink(environment: "appstore", client: client)
        sink.start(installID: UUID())
        sink.capture(.appOpened)
        #expect(client.lastProperties?["environment"] as? String == "appstore")
        sink.capture(.showCreated)
        #expect(client.lastProperties?["environment"] as? String == "appstore")
    }

    @Test("The app's sink takes the environment and calls the PostHog SDK only once started")
    func appSinkBeforeStart() {
        // The real SDK client: before start() nothing reaches it, so this sends nothing.
        let sink = PostHogSink(environment: "testflight")
        sink.setTier(.pro)
        sink.capture(.appOpened)
        sink.capture(.showCreated)
    }

    @Test("Nothing is sent before start()")
    func beforeStart() {
        let client = FakeAnalytics()
        PostHogSink(client: client).capture(.appOpened)
        #expect(client.calls.isEmpty)
    }

    @Test("A rage-click the SDK makes by itself goes out with the install ID as its distinct ID")
    func rageClickInstallID() {
        let client = FakeAnalytics()
        let sink = PostHogSink(client: client)
        let id = UUID()
        sink.start(installID: id)
        let sent = client.beforeSend(PostHogOutgoingEvent(name: "$rageclick", distinctId: "sdk-anonymous-id", properties: [:]))
        #expect(sent?.distinctId == id.uuidString)
    }

    @Test("With the switch off, a rage-click is dropped")
    func rageClickAfterStop() {
        let client = FakeAnalytics()
        let sink = PostHogSink(client: client)
        sink.start(installID: UUID())
        sink.stop()
        #expect(client.beforeSend(PostHogOutgoingEvent(name: "$rageclick", distinctId: "sdk-anonymous-id", properties: [:])) == nil)
    }

    @Test("A rage-click says which side the landscape transport column is on")
    func rageClickTransportSide() throws {
        let defaults = try #require(UserDefaults(suiteName: "rageClickTransportSide"))
        defaults.removePersistentDomain(forName: "rageClickTransportSide")
        let client = FakeAnalytics()
        let sink = PostHogSink(client: client, defaults: defaults)
        sink.start(installID: UUID())
        #expect(client.beforeSend(rageClick())?.properties["transport_leading"] as? Bool == false)
        defaults.set(true, forKey: "transportLeading")
        #expect(client.beforeSend(rageClick())?.properties["transport_leading"] as? Bool == true)
    }

    @Test("A rage-click says whether a Take is running")
    func rageClickTakeRunning() {
        let client = FakeAnalytics()
        let sink = PostHogSink(client: client)
        sink.start(installID: UUID())
        #expect(client.beforeSend(rageClick())?.properties["take_running"] as? Bool == false)
        sink.capture(.takeStarted(channelCount: 18, destinations: .both, mixerFamily: nil))
        #expect(client.beforeSend(rageClick())?.properties["take_running"] as? Bool == true)
        sink.capture(.takeStopped(seconds: 90, channelCount: 18, dropouts: 0, cause: .stopped))
        #expect(client.beforeSend(rageClick())?.properties["take_running"] as? Bool == false)
    }

    @Test("A rage-click drops what ADR 0007 doesn't name: the tapped elements, which can hold text, and the screen name")
    func rageClickDropsUnnamed() {
        let client = FakeAnalytics()
        let sink = PostHogSink(client: client)
        sink.start(installID: UUID())
        let sent = client.beforeSend(rageClick())?.properties ?? [:]
        #expect(sent["$elements_chain"] == nil)
        #expect(sent["$event_type"] == nil)
        #expect(sent["$screen_name"] == nil)
        #expect(sent["$touch_x"] as? Double == 120)
        #expect(sent["$touch_y"] as? Double == 300)
        #expect(sent["$screen_width"] as? Double == 402)
        #expect(sent["$device_model"] as? String == "iPhone17,1")
    }

    @Test("Our own events pass the filter as they are")
    func ownEventsUnchanged() {
        let client = FakeAnalytics()
        let sink = PostHogSink(client: client)
        let id = UUID()
        sink.start(installID: id)
        let sent = client.beforeSend(PostHogOutgoingEvent(name: "app_opened", distinctId: id.uuidString, properties: ["app": "showrecorder"]))
        #expect(sent?.name == "app_opened")
        #expect(sent?.distinctId == id.uuidString)
        #expect(sent?.properties.count == 1)
    }

    @Test("Handled failures go to GlitchTip only, never PostHog")
    func failuresIgnored() {
        let client = FakeAnalytics()
        let sink = PostHogSink(client: client)
        sink.start(installID: UUID())
        sink.capture(TelemetryFailure(area: .driveWrite, error: CocoaError(.fileWriteOutOfSpace)))
        #expect(client.calls == ["setup"])
    }
}

/// A `$rageclick` as the PostHog SDK builds it: its own properties plus the context every event carries.
private func rageClick() -> PostHogOutgoingEvent {
    PostHogOutgoingEvent(name: "$rageclick", distinctId: "sdk-anonymous-id", properties: [
        "$touch_x": 120.0, "$touch_y": 300.0,
        "$screen_name": "UIHostingController<ModifiedContent<AnyView, RootModifier>>",
        "$event_type": "touch", "$elements_chain": "SwiftUI.Text:text=\"Friday at the Ryman\"",
        "$screen_width": 402.0, "$screen_height": 874.0, "$device_model": "iPhone17,1", "$os_name": "iOS",
    ])
}

@MainActor
final class FakeErrorReporting: ErrorReportingClient {
    var calls: [String] = []
    var tags: [String: String] = [:]

    func start(environment: String) { calls.append("start \(environment)") }
    func setUser(id: String) { calls.append("user \(id)") }
    func close() { calls.append("close") }
    func addBreadcrumb(category: String, message: String) { calls.append("breadcrumb \(category) \(message)") }
    func setTag(_ key: String, value: String?) { calls.append(value.map { "tag \(key) \($0)" } ?? "untag \(key)") }
    func captureMessage(_ message: String, tags: [String: String]) {
        calls.append("message \(message)")
        self.tags = tags
    }
}

@MainActor
final class FakeAnalytics: AnalyticsClient {
    var calls: [String] = []
    var lastProperties: [String: Any]?
    var filter: PostHogEventFilter?

    func setup(filter: PostHogEventFilter) {
        calls.append("setup")
        self.filter = filter
    }

    /// What the SDK's `beforeSend` hands on for this event: nil when it is dropped.
    func beforeSend(_ event: PostHogOutgoingEvent) -> PostHogOutgoingEvent? {
        filter?.filter(event)
    }

    func optIn() { calls.append("optIn") }
    func optOut() { calls.append("optOut") }
    func capture(_ event: String, distinctId: String, properties: [String: Any]) {
        calls.append("capture \(event) \(distinctId)")
        lastProperties = properties
    }
}
