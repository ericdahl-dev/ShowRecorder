import Foundation

/// Each channel's peak and average level over a Take, built from the windows the meter reads (about 30 a
/// second), so it needs no extra pass over the audio.
///
/// The average is the power average of the VU levels, weighted by frames: the square root of the mean of
/// the squares of each window's level (its average rectified level times the VU form factor). That is an
/// RMS-style figure, in dBFS, the same scale the meter shows (docs/adr/0005-level-meter-scale.md).
struct TakeLevels {
    struct Summary: Equatable {
        var peakDbfs: Double
        var averageDbfs: Double
    }

    private var peaks: [Float]
    private var powerSums: [Double]
    private var frames: [Int]

    init(channelCount: Int) {
        peaks = Array(repeating: 0, count: channelCount)
        powerSums = Array(repeating: 0, count: channelCount)
        frames = Array(repeating: 0, count: channelCount)
    }

    mutating func add(_ windows: [ChannelLevel]) {
        for (channel, window) in windows.enumerated() where peaks.indices.contains(channel) {
            peaks[channel] = max(peaks[channel], window.peak)
            let level = Double(window.meanRectified) * VUMeter.formFactor
            powerSums[channel] += level * level * Double(window.frames)
            frames[channel] += window.frames
        }
    }

    var summary: [Summary] {
        peaks.indices.map { channel in
            let average = frames[channel] > 0 ? (powerSums[channel] / Double(frames[channel])).squareRoot() : 0
            return Summary(peakDbfs: Self.dbfs(Double(peaks[channel])), averageDbfs: Self.dbfs(average))
        }
    }

    /// The level of `channels` (from 0) taken together, as a stereo pair's (#1245): the loudest peak of any of them, and the
    /// power average of all their windows, weighted by frames, as one channel's is. Nil when none of them was captured.
    func summary(of channels: Range<Int>) -> Summary? {
        let channels = channels.clamped(to: peaks.indices)
        guard !channels.isEmpty else { return nil }
        let frameCount = channels.reduce(0) { $0 + frames[$1] }
        let average = frameCount > 0 ? (channels.reduce(0) { $0 + powerSums[$1] } / Double(frameCount)).squareRoot() : 0
        return Summary(peakDbfs: Self.dbfs(Double(channels.map { peaks[$0] }.max() ?? 0)), averageDbfs: Self.dbfs(average))
    }

    /// The USB Channel (from 1) that peaked loudest, and its peak; nil with no channels.
    func loudest() -> TakeSignal.Loudest? {
        summary.enumerated().max { $0.element.peakDbfs < $1.element.peakDbfs }
            .map { TakeSignal.Loudest(usbChannel: $0.offset + 1, peakDbfs: $0.element.peakDbfs) }
    }

    /// How many channels peaked above `thresholdDbfs` during the Take: the ones carrying signal, recorded or not.
    func channelsWithSignal(thresholdDbfs: Double = TakeSignal.thresholdDbfs) -> Int {
        summary.filter { $0.peakDbfs > thresholdDbfs }.count
    }

    /// The USB Channels (from 1) that peaked above `thresholdDbfs` during the Take, recorded or not: the routing check's
    /// rows say which carried signal (#1400).
    func usbChannelsWithSignal(thresholdDbfs: Double = TakeSignal.thresholdDbfs) -> Set<Int> {
        Set(summary.enumerated().filter { $0.element.peakDbfs > thresholdDbfs }.map { $0.offset + 1 })
    }

    private static func dbfs(_ linear: Double) -> Double {
        linear > 0 ? max(20 * log10(linear), VUMeter.floorDbfs) : VUMeter.floorDbfs
    }
}
