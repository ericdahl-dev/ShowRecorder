import Foundation

/// What the "Play in SoundcheckPlayer" button on a Show does: open that Show's Takes in SoundcheckPlayer when it is
/// installed, otherwise offer its App Store page, or show nothing. Pure: the app feeds it what it found.
public enum SoundcheckPlayerLink {
    public enum Platform: Sendable, Equatable {
        case iOS
        case macOS
    }

    public enum Action: Sendable, Equatable {
        /// SoundcheckPlayer is installed: open this URL.
        case open(URL)
        /// iOS, not installed: present the in-app store page (`SKStoreProductViewController`) with these parameters.
        case showStorePage(appID: String, campaignToken: String, providerToken: String)
        /// Mac, not installed: open this App Store URL.
        case openStoreURL(URL)
        /// No button.
        case hidden
    }

    public static let scheme = "soundcheckplayer"
    public static let appID = "6841945879"
    public static let campaignToken = "sr-show"
    public static let providerToken = "117729664"

    /// The Mac App Store page for SoundcheckPlayer, tagged for campaign counting.
    public static let macStoreURL = URL(
        string: "macappstore://apps.apple.com/app/id\(appID)?pt=\(providerToken)&ct=\(campaignToken)&mt=12"
    )!

    /// The iOS fallback if the in-app store page fails to load.
    public static let webStoreURL = URL(
        string: "https://apps.apple.com/app/id\(appID)?pt=\(providerToken)&ct=\(campaignToken)&mt=8"
    )!

    /// PLACEHOLDER until SoundcheckPlayer's team confirms the address: `soundcheckplayer://show?name=<folder name>`, with
    /// no other parameter. `folderName` is the Show's folder name, `ShowSummary.name` (not the name typed at creation, not
    /// Show.json's). It is normalized to NFC, then every UTF-8 byte but `A-Z a-z 0-9 - . _ ~` is percent-encoded (a space
    /// is `%20`, never `+`). Nil for an empty name.
    public static func openURL(folderName: String) -> URL? {
        guard !folderName.isEmpty else { return nil }
        let normalized = folderName.precomposedStringWithCanonicalMapping
        let encoded = normalized.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
        return URL(string: "\(scheme)://show?name=\(encoded)")
    }

    private static let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )

    /// - Parameters:
    ///   - folderName: the Show's folder name, `ShowSummary.name`.
    ///   - installed: SoundcheckPlayer is on this device.
    ///   - openOn / storeOn: the two levels of `SoundcheckPlayerLinkAvailability`.
    public static func decide(
        installed: Bool, openOn: Bool, storeOn: Bool, platform: Platform, folderName: String
    ) -> Action {
        if installed {
            guard openOn, let url = openURL(folderName: folderName) else { return .hidden }
            return .open(url)
        }
        guard storeOn else { return .hidden }
        switch platform {
        case .iOS: return .showStorePage(appID: appID, campaignToken: campaignToken, providerToken: providerToken)
        case .macOS: return .openStoreURL(macStoreURL)
        }
    }

    /// The button is disabled, not hidden, during a Take: SoundcheckPlayer's audio session can interrupt the recording.
    public static func isEnabled(takeBusy: Bool) -> Bool { !takeBusy }
}
