import Foundation
@testable import Recording
import Testing

@Suite("SoundcheckPlayer button")
struct SoundcheckPlayerButtonTests {
    private func make(installed: Bool, openOn: Bool = true, storeOn: Bool = true, platform: SoundcheckPlayerLink.Platform = .iOS,
                      takeBusy: Bool = false) -> SoundcheckPlayerButton? {
        SoundcheckPlayerButton.make(installed: installed, openOn: openOn, storeOn: storeOn, platform: platform,
                                    folderName: "Friday Gig", takeBusy: takeBusy)
    }

    @Test("Installed: Open in SoundcheckPlayer, enabled, no caption")
    func installed() {
        let button = make(installed: true)
        #expect(button?.title == "Open in SoundcheckPlayer")
        #expect(button?.systemImage == "arrow.up.forward.app")
        #expect(button?.isEnabled == true)
        #expect(button?.caption == nil)
        #expect(button?.action == .open(URL(string: "soundcheckplayer://show?name=Friday%20Gig")!))
    }

    @Test("Not installed: Get SoundcheckPlayer, with the store action per platform")
    func notInstalled() {
        #expect(make(installed: false)?.title == "Get SoundcheckPlayer")
        #expect(make(installed: false)?.systemImage == "arrow.down.circle")
        #expect(make(installed: false, platform: .iOS)?.action
            == .showStorePage(appID: "6841945879", campaignToken: "sr-show", providerToken: "117729664"))
        #expect(make(installed: false, platform: .macOS)?.action == .openStoreURL(SoundcheckPlayerLink.macStoreURL))
    }

    /// Every input the decision reads, so the table below covers every button that can appear.
    private static let decisionInputs: [(installed: Bool, openOn: Bool, storeOn: Bool, platform: SoundcheckPlayerLink.Platform)] =
        [true, false].flatMap { installed in [true, false].flatMap { openOn in [true, false].flatMap { storeOn in
            [SoundcheckPlayerLink.Platform.iOS, .macOS].map { (installed, openOn, storeOn, $0) } } } }

    @Test("A Take disables every visible button, with the caption, and changes nothing else about it")
    func takeBusyTable() {
        for input in Self.decisionInputs {
            let idle = make(installed: input.installed, openOn: input.openOn, storeOn: input.storeOn, platform: input.platform)
            let busy = make(installed: input.installed, openOn: input.openOn, storeOn: input.storeOn, platform: input.platform,
                            takeBusy: true)
            // A Take never shows or hides the button: SoundcheckPlayer's audio session could interrupt it, so it is off.
            #expect((idle == nil) == (busy == nil), "\(input)")
            guard let idle, let busy else { continue }
            #expect(idle.isEnabled && idle.caption == nil, "\(input)")
            #expect(!busy.isEnabled && busy.caption == "Not during a Take.", "\(input)")
            #expect(busy.action == idle.action && busy.title == idle.title && busy.systemImage == idle.systemImage, "\(input)")
        }
    }

    @Test("Only a successful open of SoundcheckPlayer stops ShowRecorder's own playback; the store page leaves it alone")
    func stopsPlaybackAfterOpen() {
        #expect(make(installed: true)?.stopsPlaybackAfterOpen == true)
        #expect(make(installed: true, platform: .macOS)?.stopsPlaybackAfterOpen == true)
        #expect(make(installed: false, platform: .iOS)?.stopsPlaybackAfterOpen == false)
        #expect(make(installed: false, platform: .macOS)?.stopsPlaybackAfterOpen == false)
    }

    @Test("What the system's answer to the tap does: playback stops only after an accepted open of SoundcheckPlayer")
    func outcomeOfTheOpen() throws {
        for platform in [SoundcheckPlayerLink.Platform.iOS, .macOS] {
            let open = try #require(make(installed: true, platform: platform))
            #expect(open.outcome(openAccepted: true) == .stopPlayback, "\(platform)")
            // A failed open never stops playback: it shows the note and leaves the Show as it was.
            #expect(open.outcome(openAccepted: false) == .showFailure, "\(platform)")

            // The store page never stops playback, whether it opened or not.
            let store = try #require(make(installed: false, platform: platform))
            #expect(store.outcome(openAccepted: true) == .nothing, "\(platform)")
            #expect(store.outcome(openAccepted: false) == .showFailure, "\(platform)")
        }
    }

    @Test("Open stays at the top of the Show; Get goes below the Takes")
    func placement() {
        #expect(make(installed: true)?.placement == .top)
        #expect(make(installed: true, platform: .macOS)?.placement == .top)
        #expect(make(installed: false, platform: .iOS)?.placement == .belowTakes)
        #expect(make(installed: false, platform: .macOS)?.placement == .belowTakes)
    }

    @Test("The hint says what the tap does; disabled, it gives the reason")
    func accessibilityHint() {
        #expect(make(installed: true)?.accessibilityHint == "Opens SoundcheckPlayer at this Show.")
        #expect(make(installed: false)?.accessibilityHint == "Opens the App Store page.")
        #expect(make(installed: true, takeBusy: true)?.accessibilityHint == "Not during a Take.")
        #expect(make(installed: false, takeBusy: true)?.accessibilityHint == "Not during a Take.")
    }

    @Test("If the action fails, the note says which: SoundcheckPlayer, or the App Store and the connection")
    func failureMessage() {
        let openFailedIOS = "Couldn't open SoundcheckPlayer. Open it from the Home Screen."
        let openFailedMac = "Couldn't open SoundcheckPlayer. Open it from Applications."
        let storeFailed = "Couldn't open the App Store. Check your internet connection and try again."
        #expect(make(installed: true, platform: .iOS)?.failureMessage == openFailedIOS)
        #expect(make(installed: true, platform: .macOS)?.failureMessage == openFailedMac)
        #expect(make(installed: false, platform: .iOS)?.failureMessage == storeFailed)
        #expect(make(installed: false, platform: .macOS)?.failureMessage == storeFailed)
    }

    @Test("Hidden when the rule is off")
    func hidden() {
        #expect(make(installed: true, openOn: false) == nil)
        #expect(make(installed: false, storeOn: false) == nil)
        #expect(make(installed: true, openOn: false, takeBusy: true) == nil)
    }

    @Test("Labels have no em dashes")
    func noEmDash() {
        for installed in [true, false] {
            let button = make(installed: installed, takeBusy: true)
            #expect(button?.title.contains("\u{2014}") == false)
            #expect(button?.caption?.contains("\u{2014}") == false)
            #expect(button?.failureMessage.contains("\u{2014}") == false)
            #expect(button?.accessibilityHint.contains("\u{2014}") == false)
        }
    }
}

@Suite("SoundcheckPlayer button launch override")
struct SoundcheckPlayerButtonOverrideTests {
    @Test("No flag: nothing overridden")
    func none() {
        let o = SoundcheckPlayerButtonOverride.parse(arguments: ["app"], isDebugBuild: true)
        #expect(o.installed == nil)
        #expect(o.takeBusy == false)
        #expect(o.opensFail == false)
    }

    @Test("-soundcheckPlayerOpenFails makes the open and the store page fail, in a Debug build only")
    func opensFail() {
        #expect(SoundcheckPlayerButtonOverride.parse(arguments: ["-soundcheckPlayerOpenFails"], isDebugBuild: true).opensFail)
        #expect(!SoundcheckPlayerButtonOverride.parse(arguments: ["-soundcheckPlayerOpenFails"], isDebugBuild: false).opensFail)
    }

    @Test("Flags override the installed check and the Take state in a Debug build")
    func flags() {
        #expect(SoundcheckPlayerButtonOverride.parse(arguments: ["-spInstalled"], isDebugBuild: true).installed == true)
        #expect(SoundcheckPlayerButtonOverride.parse(arguments: ["-spNotInstalled"], isDebugBuild: true).installed == false)
        #expect(SoundcheckPlayerButtonOverride.parse(arguments: ["-spTakeBusy"], isDebugBuild: true).takeBusy)
    }

    @Test("Never in a Release build")
    func release() {
        let o = SoundcheckPlayerButtonOverride.parse(arguments: ["-spInstalled", "-spNotInstalled", "-spTakeBusy"], isDebugBuild: false)
        #expect(o.installed == nil)
        #expect(o.takeBusy == false)
    }
}
