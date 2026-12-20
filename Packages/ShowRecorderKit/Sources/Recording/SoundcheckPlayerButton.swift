import Foundation

/// What the "Play in SoundcheckPlayer" button on a Show looks like and does; nil from `make` means no button.
public struct SoundcheckPlayerButton: Sendable, Equatable {
    public let action: SoundcheckPlayerLink.Action
    public let title: String
    public let systemImage: String
    public let isEnabled: Bool
    /// Shown under the button only while it is disabled.
    public let caption: String?

    public static func make(
        installed: Bool, openOn: Bool, storeOn: Bool, platform: SoundcheckPlayerLink.Platform, folderName: String, takeBusy: Bool
    ) -> SoundcheckPlayerButton? {
        let action = SoundcheckPlayerLink.decide(
            installed: installed, openOn: openOn, storeOn: storeOn, platform: platform, folderName: folderName)
        if action == .hidden { return nil }
        let enabled = SoundcheckPlayerLink.isEnabled(takeBusy: takeBusy)
        return SoundcheckPlayerButton(
            action: action,
            title: installed ? "Play in SoundcheckPlayer" : "Get SoundcheckPlayer",
            systemImage: installed ? "play.circle" : "arrow.down.circle",
            isEnabled: enabled,
            caption: enabled ? nil : "Not during a Take.")
    }
}

/// Debug-only launch flags so the button can be screenshotted in every state without SoundcheckPlayer installed:
/// `-spInstalled`, `-spNotInstalled` (the installed check) and `-spTakeBusy` (shows it disabled). Ignored in Release.
public struct SoundcheckPlayerButtonOverride: Sendable, Equatable {
    public let installed: Bool?
    public let takeBusy: Bool

    public static func parse(arguments: [String], isDebugBuild: Bool) -> SoundcheckPlayerButtonOverride {
        guard isDebugBuild else { return SoundcheckPlayerButtonOverride(installed: nil, takeBusy: false) }
        let installed: Bool? = arguments.contains("-spInstalled") ? true : (arguments.contains("-spNotInstalled") ? false : nil)
        return SoundcheckPlayerButtonOverride(installed: installed, takeBusy: arguments.contains("-spTakeBusy"))
    }

    public static var current: SoundcheckPlayerButtonOverride {
        parse(arguments: CommandLine.arguments, isDebugBuild: LaunchFlags.isDebugBuild)
    }
}
