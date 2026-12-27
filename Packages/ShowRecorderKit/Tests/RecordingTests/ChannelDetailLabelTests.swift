import Testing

@testable import Recording

/// What the delete button and its confirmation call a Stem (#1499): a mono Stem by its channel, a stereo pair by the name its
/// row shows, with both channels said, because the one file holds both and both are deleted.
@Suite("Stem delete label")
struct ChannelDetailLabelTests {
    @Test("A mono Stem is its channel's file, as before")
    func mono() {
        #expect(ChannelDetail(number: 1, name: "Kick", channels: 1).deleteLabel == "channel 1's file")
    }

    @Test("A stereo pair is named as its row names it, with both channels")
    func stereoPair() {
        #expect(ChannelDetail(number: 1, name: "Stereo", channels: 2).deleteLabel == "Stereo (channels 1 and 2)")
    }

    @Test("A stereo pair with a channel name uses that name")
    func namedPair() {
        #expect(ChannelDetail(number: 1, name: "Keys", channels: 2).deleteLabel == "Keys (channels 1 and 2)")
    }

    @Test("In a Take with mono Stems and a pair, each says its own")
    func mixedTake() {
        let take = [
            ChannelDetail(number: 1, name: "Stereo", channels: 2),
            ChannelDetail(number: 3, name: "Vox", channels: 1),
        ]
        #expect(take.map(\.deleteLabel) == ["Stereo (channels 1 and 2)", "channel 3's file"])
    }
}
