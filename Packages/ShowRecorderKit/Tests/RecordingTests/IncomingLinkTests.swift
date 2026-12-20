import Foundation
import Recording
import Testing

/// An incoming `showrecorder://` link only brings ShowRecorder to the front (Eric, 2026-12-19). It reads no path and
/// no query, so nothing in a link can start, stop or arm a Take, change a setting or touch a file.
@Suite("Incoming showrecorder:// links")
struct IncomingLinkTests {
    private func action(_ string: String) throws -> IncomingLink.Action {
        IncomingLink.action(for: try #require(URL(string: string)))
    }

    @Test("A link can only bring the app forward or be ignored: there is no third thing a link can do")
    func onlyTwoActions() {
        #expect(IncomingLink.Action.allCases == [.bringToFront, .ignore])
    }

    @Test("The app's Info.plist registers exactly the scheme these links answer to, and asks about SoundcheckPlayer's only")
    func declaredInInfoPlist() throws {
        // The checked-in App/Info.plist, which xcodegen writes from project.yml: a scheme renamed on one side only would
        // leave links from SoundcheckPlayer going nowhere, or the installed check always false.
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("App/Info.plist"))
        let plist = try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        let urlTypes = try #require(plist["CFBundleURLTypes"] as? [[String: Any]])
        let declared = urlTypes.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        #expect(declared == [IncomingLink.scheme])
        for scheme in declared {
            #expect(try action("\(scheme)://") == .bringToFront)
        }
        #expect(plist["LSApplicationQueriesSchemes"] as? [String] == [SoundcheckPlayerLink.scheme])
    }

    @Test("Our scheme, in any letter case, brings the app forward",
          arguments: ["showrecorder://", "showrecorder:", "ShowRecorder://", "SHOWRECORDER://"])
    func ourScheme(_ link: String) throws {
        #expect(try action(link) == .bringToFront)
    }

    @Test("A path, host, query, fragment or escapes change nothing: the app still only comes forward",
          arguments: [
              "showrecorder://record",
              "showrecorder://take/start",
              "showrecorder:///stop",
              "showrecorder://?start=1&arm=all",
              "showrecorder://settings?sampleRate=96000&destination=file:///etc/passwd",
              "showrecorder://open?path=%2FUsers%2Fx%2FTake.wav",
              "showrecorder://%72%65%63%6F%72%64",
              "showrecorder://x#stop",
              "showrecorder://user:pass@host:8080/a/b/../../c",
          ])
    func extrasIgnored(_ link: String) throws {
        #expect(try action(link) == .bringToFront)
    }

    @Test("A very long link still only brings the app forward")
    func veryLong() throws {
        let path = String(repeating: "a/", count: 32 * 1024)
        let query = String(repeating: "k=v&", count: 4 * 1024)
        #expect(try action("showrecorder://\(path)?\(query)") == .bringToFront)
    }

    @Test("Other schemes, near misses and links with no scheme are ignored",
          arguments: [
              "https://showrecorder.app/",
              "http://showrecorder",
              "file:///Users/x/Take.wav",
              "mailto:support@showrecorder.app",
              "soundcheckplayer://",
              "showrecorderx://",
              "xshowrecorder://",
              "showrecorder-evil://",
              "showrecorder.evil://",
              "/showrecorder",
              "showrecorder",
          ])
    func otherSchemes(_ link: String) throws {
        #expect(try action(link) == .ignore)
    }
}
