import Foundation
import Telemetry

/// The plan as owned on usage events and as a tag on crashes and failures (ADR 0007): `Licensing.telemetryTier`, sent at
/// launch, whenever the App Store's answer changes it (`refresh()`), and when the Trial's end passes while the app runs
/// (#1413), without waiting for the App Store. Nothing is sent again while the tier stays the same.
@MainActor
public final class TierTelemetry {
    private let licensing: @MainActor (Date) -> Licensing
    private let now: @MainActor () -> Date
    private let sleep: @MainActor (Duration) async throws -> Void
    private let send: @MainActor (TelemetryTier?) -> Void
    /// The last tier sent; nil inside means "not known yet" was sent, nil outside that nothing was sent yet.
    private var sent: TelemetryTier??
    /// The wait for the Trial's end, while a Trial runs.
    private(set) var waiting: Task<Void, Never>?

    /// - Parameters:
    ///   - licensing: the License module at a date, from what the App Store last said.
    ///   - now: the device clock.
    ///   - sleep: waits for a time to pass. `Task.sleep` counts time the device spends asleep too.
    ///   - send: sets the tier on the telemetry sinks.
    public init(
        licensing: @escaping @MainActor (Date) -> Licensing, now: @escaping @MainActor () -> Date = { Date() },
        sleep: @escaping @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        send: @escaping @MainActor (TelemetryTier?) -> Void
    ) {
        self.licensing = licensing
        self.now = now
        self.sleep = sleep
        self.send = send
    }

    /// Sends the tier if it changed: at launch, when the App Store's answer changed it, and at the Trial's end. While a
    /// Trial runs, waits for its end to ask again.
    public func refresh() {
        waiting?.cancel()
        waiting = nil
        let at = now()
        let licensing = licensing(at)
        let tier = licensing.telemetryTier
        if sent != .some(tier) {
            sent = .some(tier)
            send(tier)
        }
        // Only a running Trial changes on the clock alone. Its end is judged by the later of the device clock and the
        // newest signed date (#936), so the device clock reaching it is when the Trial ends.
        guard tier == .trial, let end = licensing.ownedPlan.trialEnds, end > at else { return }
        let wait = Duration.seconds(end.timeIntervalSince(at))
        waiting = Task { [weak self] in
            guard let sleep = self?.sleep else { return }
            do { try await sleep(wait) } catch { return }
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }
}
