import BroadcastWave
import Shows
import TakeFile

/// Where playback of one Take stands on the play bar (#1257): position in frames, playing or paused, and solo. Every
/// position decision (the back and forward buttons, Play at the end, clamping) is ShowKit's `PositionRules`, shared
/// with SoundcheckPlayer (ShowKit#30); this only keeps the state. Pure: `TakePlayer` moves the audio and reports how far
/// it got with `reached(frame:)`.
public struct TakePlayback: Equatable, Sendable {
    public let take: TakeContents
    /// Where every jump, skip and Play lands, for this Take's rate, length and Markers.
    public let rules: PositionRules
    public private(set) var position: Int = 0
    public private(set) var isPlaying = false
    /// The first USB Channel of the soloed Stem, or nil for every Stem.
    public private(set) var soloChannel: Int?

    public init(take: TakeContents, lengthFrames: Int) {
        self.take = take
        rules = PositionRules(take: take, lengthFrames: lengthFrames)
    }

    /// Playback of `take`, as long as its longest Stem file. A Stem that can't be read counts as empty.
    public static func open(_ take: TakeContents) -> TakePlayback {
        let frames = take.stems.compactMap { try? StemFile.inspect($0.file).frameCount }.max() ?? 0
        return TakePlayback(take: take, lengthFrames: Int(clamping: frames))
    }

    /// The Take's length: its longest Stem, in frames.
    public var lengthFrames: Int { rules.lengthFrames }
    public var seconds: Double { Double(position) / rules.sampleRate }
    public var lengthSeconds: Double { Double(lengthFrames) / rules.sampleRate }
    /// With no Markers, the back and forward buttons skip 10 s instead of jumping between Markers.
    public var skipsInsteadOfMarkers: Bool { rules.skipsInsteadOfMarkers }

    /// Plays from the position, or over from 0 at the end.
    public mutating func play() {
        guard lengthFrames > 0 else { return }
        position = rules.playStart(from: position)
        isPlaying = true
    }

    public mutating func pause() { isPlaying = false }

    /// The back button: the previous Marker, or 10 s back with no Markers.
    public mutating func back() { position = rules.back(from: position) }

    /// The forward button: the next Marker, or 10 s forward with no Markers.
    public mutating func forward() { position = rules.forward(from: position) }

    /// What the engine has played up to. At the end, playback stops there.
    public mutating func reached(frame: Int) {
        position = rules.clamped(frame)
        if position >= lengthFrames { isPlaying = false }
    }

    /// Solos the Stem that holds `usbChannel` (both channels of a stereo pair), or plays every Stem again when that
    /// Stem is already soloed or `usbChannel` is nil. A channel with no Stem changes nothing.
    public mutating func solo(usbChannel: Int?) {
        guard let usbChannel else { soloChannel = nil; return }
        guard let stem = take.stem(forUSBChannel: usbChannel), let first = stem.usbChannels.first else { return }
        soloChannel = soloChannel == first ? nil : first
    }

    /// Whether `stem` is heard: every Stem with no solo, else only the soloed one.
    public func isAudible(_ stem: TakeContents.Stem) -> Bool {
        guard let soloChannel else { return true }
        return stem.usbChannels.first == soloChannel
    }
}
