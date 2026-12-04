// Color(RGB), the appearanceMode environment value, secondaryText(), AppearanceRoot and each mode's title, footnote and
// color scheme are in ShowKit's Appearance module (ShowKit#34).
import Recording
import SwiftUI

extension View {
    /// ShowKit's `AppearanceRoot` for a window, screen or sheet. `-lightScheme` (Debug only) makes System light: the
    /// light screenshots on a Mac set to Dark, without changing the Mac.
    func showRecorderAppearance(_ mode: AppearanceMode) -> some View {
        modifier(AppearanceRoot(mode: mode, systemScheme: launchFlag("-lightScheme") ? .light : nil))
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
