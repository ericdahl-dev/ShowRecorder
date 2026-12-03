// Color(RGB), the appearanceMode environment value and secondaryText() are in ShowKit's Appearance module.
import Recording
import SwiftUI

extension AppearanceMode {
    var title: String {
        switch self {
        case .system: "System"
        case .dark: "Dark"
        case .sunlight: "Sunlight"
        }
    }

    /// Dark forces the dark scheme and Sunlight the light one; System follows the device.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .dark: .dark
        case .sunlight: .light
        }
    }

    var footnote: String {
        switch self {
        case .system: "Follows the device's light or dark setting."
        case .dark: "A dark screen for a dark room."
        case .sunlight: "White background, black text and strong colors, for a bright stage or outdoors."
        }
    }
}

/// Applies the chosen appearance to a whole window: the color scheme, the background and the environment value.
struct AppearanceRoot: ViewModifier {
    let mode: AppearanceMode

    func body(content: Content) -> some View {
        content
            .environment(\.appearanceMode, mode)
            // `-lightScheme` (Debug only): the light screenshots on a Mac set to Dark, without changing the Mac.
            .preferredColorScheme(mode == .system && launchFlag("-lightScheme") ? .light : mode.colorScheme)
            .background {
                if mode != .system { Color(Palette.background(mode)).ignoresSafeArea() }
            }
    }
}

/// Error and warning text inside sheets and Settings: 4.5:1 or better on the sheet in every appearance (#252), where
/// the system's red and orange are not.
struct InlineText: ViewModifier {
    let tone: Palette.InlineTone
    @Environment(\.appearanceMode) private var mode
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.foregroundStyle(Color(Palette.inlineText(tone, mode: mode, systemDark: scheme == .dark)))
    }
}

extension View {
    func errorText() -> some View { modifier(InlineText(tone: .error)) }
    func warningText() -> some View { modifier(InlineText(tone: .warning)) }
    func inlineText(_ tone: Palette.InlineTone) -> some View { modifier(InlineText(tone: tone)) }
}
