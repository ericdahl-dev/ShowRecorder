import Foundation

/// What ShowRecorder does with an incoming link (Eric, 2026-12-19): a `showrecorder://` link, for example from
/// SoundcheckPlayer, only brings ShowRecorder to the front. It reads no path, host, query or fragment, so nothing a
/// link carries can start, stop or arm a Take, change a setting or touch a file. Any other link is ignored.
public enum IncomingLink {
    /// The URL scheme ShowRecorder answers to.
    public static let scheme = "showrecorder"

    /// Everything a link can do. Only two things, on purpose: a new case is a new power for anyone who can send the
    /// app a link, so it needs its own review.
    public enum Action: CaseIterable, Sendable, Equatable {
        case bringToFront
        case ignore
    }

    public static func action(for url: URL) -> Action {
        url.scheme?.lowercased() == scheme ? .bringToFront : .ignore
    }
}
