import Foundation
@testable import Recording
import Testing

@Suite("SoundcheckPlayer link availability")
struct SoundcheckPlayerLinkAvailabilityTests {
    @Test("Opening starts at Debug + TestFlight, the store page at Debug only")
    func levels() {
        #expect(SoundcheckPlayerLinkAvailability.openLevel == .debugAndTestFlight)
        #expect(SoundcheckPlayerLinkAvailability.storeLevel == .debugOnly)
    }

    @Test("Open: Debug and TestFlight builds, not the App Store build or an unanswered Release build")
    func openRules() {
        #expect(SoundcheckPlayerLinkAvailability.isOpenOn(isDebugBuild: true, environment: nil))
        #expect(SoundcheckPlayerLinkAvailability.isOpenOn(isDebugBuild: false, environment: .sandbox))
        #expect(!SoundcheckPlayerLinkAvailability.isOpenOn(isDebugBuild: false, environment: .production))
        #expect(!SoundcheckPlayerLinkAvailability.isOpenOn(isDebugBuild: false, environment: nil))
        #expect(!SoundcheckPlayerLinkAvailability.isOpenOn(isDebugBuild: false, environment: .unknown))
    }

    @Test("Store page: Debug builds only, never TestFlight or the App Store build")
    func storeRules() {
        #expect(SoundcheckPlayerLinkAvailability.isStoreOn(isDebugBuild: true, environment: nil))
        #expect(SoundcheckPlayerLinkAvailability.isStoreOn(isDebugBuild: true, environment: .production))
        #expect(!SoundcheckPlayerLinkAvailability.isStoreOn(isDebugBuild: false, environment: .sandbox))
        #expect(!SoundcheckPlayerLinkAvailability.isStoreOn(isDebugBuild: false, environment: .production))
        #expect(!SoundcheckPlayerLinkAvailability.isStoreOn(isDebugBuild: false, environment: nil))
    }
}

@Suite("SoundcheckPlayer link: decision")
struct SoundcheckPlayerLinkDecisionTests {
    private func decide(
        installed: Bool, openOn: Bool, storeOn: Bool, platform: SoundcheckPlayerLink.Platform, name: String = "Friday"
    ) -> SoundcheckPlayerLink.Action {
        SoundcheckPlayerLink.decide(installed: installed, openOn: openOn, storeOn: storeOn, platform: platform, showName: name)
    }

    @Test("Installed and open on: open that Show's Takes, on both platforms, whatever the store level")
    func installedOpens() throws {
        let url = try #require(URL(string: "soundcheckplayer://show?name=Friday"))
        for platform in [SoundcheckPlayerLink.Platform.iOS, .macOS] {
            for storeOn in [false, true] {
                #expect(decide(installed: true, openOn: true, storeOn: storeOn, platform: platform) == .open(url))
            }
        }
    }

    @Test("Installed but open off: hidden, and the store page is not offered for an app already installed")
    func installedOpenOff() {
        for platform in [SoundcheckPlayerLink.Platform.iOS, .macOS] {
            for storeOn in [false, true] {
                #expect(decide(installed: true, openOn: false, storeOn: storeOn, platform: platform) == .hidden)
            }
        }
    }

    @Test("Not installed, store on, iOS: the in-app store page with the campaign and provider tokens")
    func notInstalledIOS() {
        for openOn in [false, true] {
            #expect(
                decide(installed: false, openOn: openOn, storeOn: true, platform: .iOS)
                    == .showStorePage(appID: "6841945879", campaignToken: "sr-show", providerToken: "117729664")
            )
        }
    }

    @Test("Not installed, store on, Mac: the macappstore URL")
    func notInstalledMac() throws {
        let url = try #require(URL(string: "macappstore://apps.apple.com/app/id6841945879?pt=117729664&ct=sr-show&mt=12"))
        for openOn in [false, true] {
            #expect(decide(installed: false, openOn: openOn, storeOn: true, platform: .macOS) == .openStoreURL(url))
        }
    }

    @Test("Not installed, store off: hidden")
    func notInstalledStoreOff() {
        for platform in [SoundcheckPlayerLink.Platform.iOS, .macOS] {
            for openOn in [false, true] {
                #expect(decide(installed: false, openOn: openOn, storeOn: false, platform: platform) == .hidden)
            }
        }
    }

    @Test("The constants and store URLs are exactly these strings")
    func storeURLStrings() {
        #expect(SoundcheckPlayerLink.macStoreURL.absoluteString == "macappstore://apps.apple.com/app/id6841945879?pt=117729664&ct=sr-show&mt=12")
        #expect(SoundcheckPlayerLink.webStoreURL.absoluteString == "https://apps.apple.com/app/id6841945879?pt=117729664&ct=sr-show&mt=8")
        #expect(SoundcheckPlayerLink.appID == "6841945879")
        #expect(SoundcheckPlayerLink.campaignToken == "sr-show")
        #expect(SoundcheckPlayerLink.providerToken == "117729664")
        #expect(SoundcheckPlayerLink.scheme == "soundcheckplayer")
    }
}

@Suite("SoundcheckPlayer link: Show name in the URL")
struct SoundcheckPlayerLinkURLTests {
    @Test("Exact strings for plain, spaced, reserved-character, emoji and empty names")
    func exactStrings() {
        let cases: [(String, String)] = [
            ("Friday", "soundcheckplayer://show?name=Friday"),
            ("Friday Night", "soundcheckplayer://show?name=Friday%20Night"),
            ("A&B", "soundcheckplayer://show?name=A%26B"),
            ("Q#1?", "soundcheckplayer://show?name=Q%231%3F"),
            ("a/b", "soundcheckplayer://show?name=a%2Fb"),
            ("1+1=2", "soundcheckplayer://show?name=1%2B1%3D2"),
            ("100%", "soundcheckplayer://show?name=100%25"),
            ("Caf\u{E9}", "soundcheckplayer://show?name=Caf%C3%A9"),
            ("Rock \u{1F3B8}", "soundcheckplayer://show?name=Rock%20%F0%9F%8E%B8"),
            ("", "soundcheckplayer://show?name="),
        ]
        for (name, expected) in cases {
            #expect(SoundcheckPlayerLink.openURL(showName: name).absoluteString == expected, "name: \(name)")
        }
    }

    @Test("The name comes back unchanged when the URL is read")
    func roundTrip() throws {
        let names = ["Friday", "Friday Night", "A&B", "Q#1?", "a/b", "1+1=2", "100%", "Caf\u{E9}", "Rock \u{1F3B8}", "", "x=y&z=w#f?"]
        for name in names {
            let url = SoundcheckPlayerLink.openURL(showName: name)
            let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
            #expect(components.scheme == "soundcheckplayer")
            #expect(components.host == "show")
            #expect(components.queryItems?.count == 1)
            #expect(components.queryItems?.first?.name == "name")
            #expect((components.queryItems?.first?.value ?? "") == name, "name: \(name)")
        }
    }
}

@Suite("SoundcheckPlayer link: enabled")
struct SoundcheckPlayerLinkEnabledTests {
    @Test("Disabled during a Take, enabled otherwise")
    func takeBusy() {
        #expect(!SoundcheckPlayerLink.isEnabled(takeBusy: true))
        #expect(SoundcheckPlayerLink.isEnabled(takeBusy: false))
    }
}
