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
        installed: Bool, openOn: Bool, storeOn: Bool, platform: SoundcheckPlayerLink.Platform, folderName: String = "2026-12-19 Show"
    ) -> SoundcheckPlayerLink.Action {
        SoundcheckPlayerLink.decide(installed: installed, openOn: openOn, storeOn: storeOn, platform: platform, folderName: folderName)
    }

    @Test("Installed and open on: open that Show's Takes, on both platforms, whatever the store level")
    func installedOpens() throws {
        let url = try #require(URL(string: "soundcheckplayer://show?name=2026-12-19%20Show"))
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

@Suite("SoundcheckPlayer link: Show folder name in the URL")
struct SoundcheckPlayerLinkURLTests {
    /// The shared vectors with SoundcheckPlayer's tests: the Show's folder name (`ShowSummary.name`) and the exact URL.
    static let sharedVectors: [(folderName: String, url: String)] = [
        ("2026-12-19 Show", "soundcheckplayer://show?name=2026-12-19%20Show"),
        ("2026-12-19 Bar & Grill #2?", "soundcheckplayer://show?name=2026-12-19%20Bar%20%26%20Grill%20%232%3F"),
        ("2026-12-19 Rock \u{1F3B8} Night", "soundcheckplayer://show?name=2026-12-19%20Rock%20%F0%9F%8E%B8%20Night"),
        ("2026-12-19 Caf\u{E9} 100%", "soundcheckplayer://show?name=2026-12-19%20Caf%C3%A9%20100%25"),
        ("2026-12-19 A+B Show 2", "soundcheckplayer://show?name=2026-12-19%20A%2BB%20Show%202"),
        ("2026-12-19 AC-DC", "soundcheckplayer://show?name=2026-12-19%20AC-DC"),
    ]

    @Test("The shared vectors give exactly these URLs")
    func sharedVectorsExact() {
        for (folderName, url) in Self.sharedVectors {
            #expect(SoundcheckPlayerLink.openURL(folderName: folderName)?.absoluteString == url, "folder: \(folderName)")
        }
    }

    @Test("An NFD folder name encodes the same as its NFC form")
    func nfd() {
        let nfd = "2026-12-19 Cafe\u{301} 100%"
        #expect(nfd.unicodeScalars.count != "2026-12-19 Caf\u{E9} 100%".unicodeScalars.count)
        #expect(SoundcheckPlayerLink.openURL(folderName: nfd)?.absoluteString == Self.sharedVectors[3].url)
    }

    @Test("The encoder escapes a slash and a plus, and a space is %20, never +")
    func encoderEdges() {
        #expect(SoundcheckPlayerLink.openURL(folderName: "a/b")?.absoluteString == "soundcheckplayer://show?name=a%2Fb")
        #expect(SoundcheckPlayerLink.openURL(folderName: "a b+c")?.absoluteString == "soundcheckplayer://show?name=a%20b%2Bc")
        #expect(SoundcheckPlayerLink.openURL(folderName: "A~z-0._")?.absoluteString == "soundcheckplayer://show?name=A~z-0._")
    }

    @Test("The folder name comes back unchanged when the URL is read, and there is one parameter only")
    func roundTrip() throws {
        let names = Self.sharedVectors.map(\.folderName) + ["a/b", "x=y&z=w#f?", "1+1=2"]
        for name in names {
            let url = try #require(SoundcheckPlayerLink.openURL(folderName: name))
            let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
            #expect(components.scheme == "soundcheckplayer")
            #expect(components.host == "show")
            #expect(components.path.isEmpty)
            #expect(components.queryItems?.count == 1)
            #expect(components.queryItems?.first?.name == "name")
            #expect(components.queryItems?.first?.value == name.precomposedStringWithCanonicalMapping, "folder: \(name)")
        }
    }

    @Test("An empty folder name gives no URL, and the button is hidden")
    func emptyName() {
        #expect(SoundcheckPlayerLink.openURL(folderName: "") == nil)
        #expect(SoundcheckPlayerLink.decide(installed: true, openOn: true, storeOn: true, platform: .iOS, folderName: "") == .hidden)
        #expect(SoundcheckPlayerLink.decide(installed: false, openOn: true, storeOn: true, platform: .macOS, folderName: "") != .hidden)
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
