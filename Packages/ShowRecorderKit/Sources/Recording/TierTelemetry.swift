import Foundation
import Telemetry

/// The plan as owned on usage events and as a tag on crashes and failures (ADR 0007): `Licensing.telemetryTier`, sent at
/// launch and whenever the App Store's answer changes it (`refresh()`).
///
/// Test first (#1413): today it is sent only then, so a Trial that runs out on the clock is still sent as "trial" until
/// the App Store next answers.
@MainActor
public final class TierTelemetry {
    private let licensing: (Date) -> Licensing
    private let now: () -> Date
    private let sleep: (Duration) async throws -> Void
    private let send: (TelemetryTier?) -> Void
    /// The wait for the Trial's end, while one is pending.
    private(set) var waiting: Task<Void, Never>?

    /// - Parameters:
    ///   - licensing: the License module at a date, from what the App Store last said.
    ///   - now: the device clock.
    ///   - sleep: waits for a time to pass.
    ///   - send: sets the tier on the telemetry sinks.
    public init(
        licensing: @escaping (Date) -> Licensing, now: @escaping () -> Date = Date.init,
        sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        send: @escaping (TelemetryTier?) -> Void
    ) {
        self.licensing = licensing
        self.now = now
        self.sleep = sleep
        self.send = send
    }

    /// Sends the tier now: at launch, and when the App Store's answer changed it.
    public func refresh() {
        send(licensing(now()).telemetryTier)
    }
}
