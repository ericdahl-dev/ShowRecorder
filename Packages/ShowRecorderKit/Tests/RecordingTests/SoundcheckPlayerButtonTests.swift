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

    @Test("Installed: Play in SoundcheckPlayer, enabled, no caption")
    func installed() {
        let button = make(installed: true)
        #expect(button?.title == "Play in SoundcheckPlayer")
        #expect(button?.systemImage == "play.circle")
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

    @Test("Only opening SoundcheckPlayer stops ShowRecorder's own playback first; the store page leaves it alone")
    func stopsPlaybackFirst() {
        #expect(make(installed: true)?.stopsPlaybackFirst == true)
        #expect(make(installed: true, platform: .macOS)?.stopsPlaybackFirst == true)
        #expect(make(installed: false, platform: .iOS)?.stopsPlaybackFirst == false)
        #expect(make(installed: false, platform: .macOS)?.stopsPlaybackFirst == false)
    }

    @Test("If the action fails, the note says which: SoundcheckPlayer, or the App Store and the connection")
    func failureMessage() {
        let openFailed = "Couldn't open SoundcheckPlayer."
        let storeFailed = "Couldn't open the App Store. Check your internet connection and try again."
        #expect(make(installed: true)?.failureMessage == openFailed)
        #expect(make(installed: true, platform: .macOS)?.failureMessage == openFailed)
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
