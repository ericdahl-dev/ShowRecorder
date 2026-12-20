import AudioIO
@testable import Recording
import Testing

/// Which USB Channels carried signal in a Take, one by one, for the routing check's rows (#1400): the same threshold
/// the Soundcheck counts with, from the same peaks.
@Suite("Take signal per USB Channel")
struct TakeSignalPerChannelTests {
    @Test("Each USB Channel that peaked above -50 dBFS is named, from 1; silence and a peak at or under it aren't",
          arguments: [44_100, 48_000, 88_200, 96_000])
    func usbChannelsWithSignal(sampleRate: Int) {
        // About 30 meter windows a second, as the meter reads them at this rate.
        let frames = sampleRate / 30
        var levels = TakeLevels(channelCount: 4)
        for _ in 0..<30 {
            levels.add([
                ChannelLevel(peak: 0.5, meanRectified: 0.2, frames: frames),
                ChannelLevel(peak: 0, meanRectified: 0, frames: frames),
                ChannelLevel(peak: 0.003, meanRectified: 0.001, frames: frames),  // -50.5 dBFS
                ChannelLevel(peak: 0.01, meanRectified: 0.004, frames: frames),   // -40 dBFS
            ])
        }
        #expect(levels.usbChannelsWithSignal() == [1, 4])
        #expect(levels.usbChannelsWithSignal().count == levels.channelsWithSignal())
    }

    @Test("A Take of silence names no USB Channel; a TakeSignal made without them doesn't know them")
    func noneAndUnknown() {
        var levels = TakeLevels(channelCount: 2)
        levels.add([ChannelLevel(peak: 0, meanRectified: 0, frames: 1_600), ChannelLevel(peak: 0, meanRectified: 0, frames: 1_600)])
        #expect(levels.usbChannelsWithSignal().isEmpty)
        #expect(TakeSignal(recorded: 2, withSignal: 0).usbChannelsWithSignal == nil)
        #expect(TakeSignal(recorded: 2, withSignal: 1, usbChannelsWithSignal: [2]).usbChannelsWithSignal == [2])
    }
}
