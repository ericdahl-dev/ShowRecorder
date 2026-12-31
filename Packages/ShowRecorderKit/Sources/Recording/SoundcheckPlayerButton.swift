import Foundation

/// What the "Open in SoundcheckPlayer" button on a Show looks like and does; nil from `make` means no button.
public struct SoundcheckPlayerButton: Sendable, Equatable {
    public let action: SoundcheckPlayerLink.Action
    public let title: String
    public let systemImage: String
    public let isEnabled: Bool
    /// Shown under the button only while it is disabled.
    public let caption: String?
    /// Stop ShowRecorder's own Take playback, but only once the system says SoundcheckPlayer opened. A failed open leaves
    /// playback alone. SoundcheckPlayer's link only shows the Show's Take list; it never plays. Never the recorder.
    public let stopsPlaybackAfterOpen: Bool
    /// Where in the Show it sits: Open at the top, Get below the Takes.
    public let placement: Placement
    /// What VoiceOver reads after the title: the reason when disabled, else what the tap does.
    public let accessibilityHint: String

    public enum Placement: Sendable, Equatable { case top, belowTakes }
    /// The note ShowRecorder shows, staying in the app, if the action fails.
    public let failureMessage: String

    /// What the system's answer to the tap leads to.
    public enum Outcome: Sendable, Equatable {
        /// SoundcheckPlayer opened: stop ShowRecorder's own Take playback.
        case stopPlayback
        /// It didn't open: show `failureMessage` and leave playback alone.
        case showFailure
        /// The store page opened: nothing more to do.
        case nothing
    }

    /// Decision F: playback stops only after the system accepted an open of SoundcheckPlayer, never on a failed open and
    /// never for the store page.
    public func outcome(openAccepted: Bool) -> Outcome {
        guard openAccepted else { return .showFailure }
        return stopsPlaybackAfterOpen ? .stopPlayback : .nothing
    }

    public static let openFailedMessageIOS = "Couldn't open SoundcheckPlayer. Open it from the Home Screen."
    public static let openFailedMessageMac = "Couldn't open SoundcheckPlayer. Open it from Applications."
    public static let storeFailedMessage = "Couldn't open the App Store. Check your internet connection and try again."

    public static func make(
        installed: Bool, openOn: Bool, storeOn: Bool, platform: SoundcheckPlayerLink.Platform, folderName: String, takeBusy: Bool
    ) -> SoundcheckPlayerButton? {
        let action = SoundcheckPlayerLink.decide(
            installed: installed, openOn: openOn, storeOn: storeOn, platform: platform, folderName: folderName)
        if action == .hidden { return nil }
        // Disabled, not hidden, during a Take: SoundcheckPlayer's audio session can interrupt the recording.
        let enabled = !takeBusy
        let opens: Bool
        if case .open = action { opens = true } else { opens = false }
        return SoundcheckPlayerButton(
            action: action,
            title: installed ? "Open in SoundcheckPlayer" : "Get SoundcheckPlayer",
            systemImage: installed ? "arrow.up.forward.app" : "arrow.down.circle",
            isEnabled: enabled,
            caption: enabled ? nil : "Not during a Take.",
            stopsPlaybackAfterOpen: opens,
            placement: installed ? .top : .belowTakes,
            accessibilityHint: !enabled ? "Not during a Take." : (installed ? "Opens SoundcheckPlayer at this Show." : "Opens the App Store page."),
            failureMessage: opens ? (platform == .macOS ? openFailedMessageMac : openFailedMessageIOS) : storeFailedMessage)
    }
}

/// Debug-only launch flags so the button can be screenshotted in every state without SoundcheckPlayer installed:
/// `-spInstalled`, `-spNotInstalled` (the installed check), `-spTakeBusy` (shows it disabled) and
/// `-soundcheckPlayerOpenFails` (the open and the store page fail). Ignored in Release.
public struct SoundcheckPlayerButtonOverride: Sendable, Equatable {
    public let installed: Bool?
    public let takeBusy: Bool
    /// `-soundcheckPlayerOpenFails`: the open reports "not accepted" and the store page fails to load, so the
    /// failure note can be screenshotted.
    public let opensFail: Bool

    public static func parse(arguments: [String], isDebugBuild: Bool) -> SoundcheckPlayerButtonOverride {
        guard isDebugBuild else { return SoundcheckPlayerButtonOverride(installed: nil, takeBusy: false, opensFail: false) }
        let installed: Bool? = arguments.contains("-spInstalled") ? true : (arguments.contains("-spNotInstalled") ? false : nil)
        return SoundcheckPlayerButtonOverride(
            installed: installed, takeBusy: arguments.contains("-spTakeBusy"),
            opensFail: arguments.contains("-soundcheckPlayerOpenFails"))
    }

    public static var current: SoundcheckPlayerButtonOverride {
        parse(arguments: CommandLine.arguments, isDebugBuild: LaunchFlags.isDebugBuild)
    }
}
