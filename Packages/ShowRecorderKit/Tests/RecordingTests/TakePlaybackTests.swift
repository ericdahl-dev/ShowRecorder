import Foundation
import Recording
import Testing

/// Where playback of one Take stands on the play bar (#1257, ShowKit#30). Every position decision is ShowKit's
/// `PositionRules`, whose own suite covers the math (Marker grace, clamping, rounding); these check that the play bar
/// asks it, and the two buttons and Play at the end.
@Suite("Take playback")
struct TakePlaybackTests {
    static let rate = 48_000

    static func take(markers: [TakeMetadata.Marker] = [], stems: [(Int, Int)] = [(1, 1), (2, 1), (3, 2)]) -> TakeContents {
        var metadata = TakeMetadata(show: "S", take: 1, startedAt: Date(timeIntervalSince1970: 0), sampleRate: rate,
                                    timeReference: 0, usbChannels: [])
        metadata.markers = markers
        var contents = TakeContents(metadata: metadata, folder: URL(fileURLWithPath: "/nonexistent"), copy: .device,
                                    outcome: .complete)
        contents.stems = stems.map { first, count in
            TakeContents.Stem(file: URL(fileURLWithPath: "/nonexistent/\(first).wav"), name: "Ch \(first)",
                              usbChannels: Array(first ..< first + count))
        }
        return contents
    }

    static let songs: [TakeMetadata.Marker] = [.init(position: 20 * rate, name: "Song 2", origin: .operator),
                                               .init(position: 5 * rate, name: "Song 1", origin: .operator),
                                               .init(position: 12 * rate, name: "Dropout", origin: .dropout)]

    @Test("The rules are the Take's: its rate, its length and its operator's Markers only")
    func rules() {
        let playback = TakePlayback(take: Self.take(markers: Self.songs), lengthFrames: 60 * Self.rate)
        #expect(playback.rules == PositionRules(lengthFrames: 60 * Self.rate, sampleRate: Double(Self.rate),
                                                markers: [5 * Self.rate, 20 * Self.rate]))
        #expect(!playback.skipsInsteadOfMarkers)
    }

    @Test("With no Markers, the two buttons skip 10 s back and forward, kept within the Take")
    func skipsWithoutMarkers() {
        var playback = TakePlayback(take: Self.take(), lengthFrames: 30 * Self.rate)
        #expect(playback.skipsInsteadOfMarkers)
        playback.forward()
        #expect(playback.seconds == 10)
        playback.forward()
        playback.forward()
        playback.forward()
        #expect(playback.position == playback.lengthFrames)
        playback.back()
        #expect(playback.seconds == 20)
        playback.back()
        playback.back()
        playback.back()
        #expect(playback.position == 0)
    }

    @Test("With Markers, the two buttons jump between them, as PositionRules says")
    func markerJumps() {
        var playback = TakePlayback(take: Self.take(markers: Self.songs), lengthFrames: 60 * Self.rate)
        playback.forward()
        #expect(playback.seconds == 5)
        playback.forward()
        #expect(playback.seconds == 20)
        playback.forward()
        #expect(playback.position == playback.lengthFrames)

        playback.reached(frame: 21 * Self.rate)  // 1 s after Song 2: back past it to Song 1
        playback.back()
        #expect(playback.seconds == 5)
        playback.reached(frame: 30 * Self.rate)
        #expect(playback.rules.back(from: playback.position) == 20 * Self.rate)
        playback.back()
        #expect(playback.seconds == 20)
    }

    @Test("Plays and pauses; at the end it stops there, and Play starts over from 0")
    func playAtTheEnd() {
        var playback = TakePlayback(take: Self.take(), lengthFrames: 10 * Self.rate)
        playback.play()
        #expect(playback.isPlaying)
        playback.reached(frame: 4 * Self.rate)
        playback.pause()
        #expect(!playback.isPlaying && playback.seconds == 4)

        playback.play()
        #expect(playback.isPlaying && playback.seconds == 4)
        playback.reached(frame: 11 * Self.rate)
        #expect(!playback.isPlaying && playback.position == playback.lengthFrames)
        playback.play()
        #expect(playback.isPlaying && playback.position == 0)

        // Paused at the end by a skip forward: Play still starts over.
        playback.pause()
        playback.forward()
        #expect(playback.position == playback.lengthFrames)
        playback.play()
        #expect(playback.isPlaying && playback.position == 0)
    }

    @Test("An empty Take never plays")
    func emptyTake() {
        var playback = TakePlayback(take: Self.take(), lengthFrames: 0)
        playback.play()
        #expect(!playback.isPlaying)
    }

    @Test("Solo hears one Stem, a stereo pair by either channel; soloing it again, or nil, hears them all")
    func solo() {
        var playback = TakePlayback(take: Self.take(), lengthFrames: Self.rate)
        let stems = playback.take.stems
        #expect(stems.allSatisfy { playback.isAudible($0) })

        playback.solo(usbChannel: 4)  // the right side of the stereo pair 3-4
        #expect(playback.soloChannel == 3)
        #expect(stems.map { playback.isAudible($0) } == [false, false, true])

        playback.solo(usbChannel: 3)
        #expect(playback.soloChannel == nil)

        playback.solo(usbChannel: 2)
        playback.solo(usbChannel: 9)  // no Stem: nothing changes
        #expect(playback.soloChannel == 2)
        playback.solo(usbChannel: nil)
        #expect(playback.soloChannel == nil)
    }
}
