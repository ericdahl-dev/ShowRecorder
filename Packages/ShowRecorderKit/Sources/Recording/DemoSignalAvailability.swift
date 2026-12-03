import Foundation
#if canImport(StoreKit)
import StoreKit
#endif

/// Which App Store environment the running build was distributed through.
public enum DistributionEnvironment: Sendable, Equatable {
    /// The App Store build.
    case production
    /// A TestFlight build, or (expected) a build under App Review.
    case sandbox
    /// Anything else (Xcode, local testing, or an environment this app doesn't know).
    case unknown
}

/// Where the Demo signal input is offered: Debug builds, and TestFlight builds, so a tester
/// without a mixer can still record a Take. The App Store build never offers it.
///
/// The environment comes from StoreKit's `AppTransaction`, which is async, so it starts out
/// unknown (no Demo signal in a Release build) and `resolveEnvironment()` fills it in.
public enum DemoSignalAvailability {
    /// Where it is offered; moving it up a level is this one line.
    public static let level: AvailabilityLevel = .debugAndTestFlight

    /// `environment` is nil until the answer has arrived. Only a sandbox (TestFlight) answer
    /// offers the Demo signal in a Release build; every other answer, or none, does not.
    public static func isAvailable(isDebugBuild: Bool, environment: DistributionEnvironment?) -> Bool {
        level.isOn(isDebugBuild: isDebugBuild, environment: environment)
    }

    private static let resolved = Resolved()

    /// What StoreKit has answered so far in this launch. Internal so tests can feed it answers: StoreKit can't run there.
    final class Resolved: @unchecked Sendable {
        private let lock = NSLock()
        private var value: DistributionEnvironment?

        init() {}

        /// The environment kept so far; nil before the first answer.
        var environment: DistributionEnvironment? { lock.withLock { value } }

        /// Takes a fresh answer from StoreKit and returns the environment kept. A failed or unverified answer
        /// (`.unknown`) never replaces a verified `.sandbox` or `.production` found earlier in this launch, so a check
        /// that fails offline doesn't hide the TestFlight features mid-run (#994). A verified answer replaces an earlier
        /// `.unknown`, so a launch that starts offline picks it up once StoreKit answers. Two verified answers that
        /// differ shouldn't happen; the newer one is kept, since StoreKit keeps its own transaction up to date.
        func remember(_ fresh: DistributionEnvironment) -> DistributionEnvironment {
            lock.withLock {
                if fresh != .unknown || value == nil { value = fresh }
                return value ?? fresh
            }
        }
    }

    /// The last verified environment, saved on the device for a launch where StoreKit can't answer: a TestFlight build
    /// opened on a mixer's Wi-Fi with no internet (#994). Internal so tests can feed it answers.
    enum LastVerified {
        private static let key = "distributionEnvironment.lastVerified"
        /// The receipt file's name in a TestFlight build; the App Store build's is `receipt`.
        private static let testFlightReceipt = "sandboxReceipt"
        private static let appStoreReceipt = "receipt"

        /// Settles one StoreKit answer. `fresh` is nil when StoreKit couldn't answer, and `.unknown` when it answered
        /// but the answer was unverified or named no known environment.
        /// - A verified answer is saved and returned: it always replaces the saved one.
        /// - `.unknown` is returned as it is and saves nothing: an unverified answer never turns TestFlight features on.
        /// - With no answer, the saved one is used. A saved TestFlight answer counts only while the receipt is also
        ///   named as TestFlight names it, so the App Store build installed over a TestFlight one never offers TestFlight
        ///   features from it; there it is dropped. Any other receipt name, or none, reads as unknown.
        static func settle(_ fresh: DistributionEnvironment?, receiptName: String?, defaults: UserDefaults) -> DistributionEnvironment {
            switch fresh {
            case .sandbox:
                defaults.set("sandbox", forKey: key)
                return .sandbox
            case .production:
                defaults.set("production", forKey: key)
                return .production
            case .unknown:
                return .unknown
            case nil:
                switch defaults.string(forKey: key) {
                case "production":
                    return .production
                case "sandbox":
                    if receiptName == testFlightReceipt { return .sandbox }
                    if receiptName == appStoreReceipt { defaults.removeObject(forKey: key) }
                    return .unknown
                default:
                    return .unknown
                }
            }
        }
    }

    /// The environment `resolveEnvironment()` has found so far; nil before it has answered.
    public static var environment: DistributionEnvironment? { resolved.environment }

    /// The answer for the running app, from what `resolveEnvironment()` has found so far.
    public static var isAvailableInThisBuild: Bool { level.isOnInThisBuild }

    /// Asks StoreKit which environment this build came from, remembers it, and returns the environment kept (the
    /// same as `environment` afterwards). An unverified or failed answer is not trusted: it leaves the Demo signal off
    /// in a Release build, unless a verified answer arrived earlier in this launch, which it then keeps. When StoreKit
    /// can't answer at all (no network), the last verified answer saved on this device stands in (`LastVerified`).
    @discardableResult
    public static func resolveEnvironment() async -> DistributionEnvironment {
        settle(await currentEnvironment(), receiptName: receiptName, defaults: .standard, into: resolved)
    }

    /// One StoreKit answer through both rules: the saved answer across launches (`LastVerified`), then what this launch
    /// has kept (`Resolved`). Internal so tests can feed it answers.
    static func settle(
        _ fresh: DistributionEnvironment?, receiptName: String?, defaults: UserDefaults, into resolved: Resolved
    ) -> DistributionEnvironment {
        resolved.remember(LastVerified.settle(fresh, receiptName: receiptName, defaults: defaults))
    }

    /// The App Store receipt file's name: `sandboxReceipt` in a TestFlight build, `receipt` in the App Store build. A
    /// local path, so it needs no network. Deprecated since iOS 18 in favor of `AppTransaction`, which is what can't
    /// answer here; it is only ever a second signal beside a saved verified answer, never one on its own.
    #if canImport(StoreKit)
    private static var receiptName: String? { Bundle.main.appStoreReceiptURL?.lastPathComponent }
    #else
    private static let receiptName: String? = nil
    #endif

    /// Nil when StoreKit couldn't answer; `.unknown` for an unverified answer or an environment this app doesn't know.
    private static func currentEnvironment() async -> DistributionEnvironment? {
        #if canImport(StoreKit)
        guard let answer = try? await AppTransaction.shared else { return nil }
        guard case .verified(let transaction) = answer else { return .unknown }
        switch transaction.environment {
        case .production: return .production
        case .sandbox: return .sandbox
        default: return .unknown
        }
        #else
        return .unknown
        #endif
    }
}
