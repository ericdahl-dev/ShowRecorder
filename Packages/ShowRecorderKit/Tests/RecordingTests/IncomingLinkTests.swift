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

    @Test("The scheme is showrecorder")
    func scheme() {
        #expect(IncomingLink.scheme == "showrecorder")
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
