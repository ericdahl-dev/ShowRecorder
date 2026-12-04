import AVFoundation
import Destinations
import Observation
import Recording

/// Plays one finished Take to the speaker or headphones (#1257): every Stem through its own player node into the mixer,
/// all started at one shared time, so they stay in step. `TakePlayback` keeps where playback stands, and ShowKit's
/// `PositionRules` decides every position (ShowKit#30). Only between
/// Takes: the record screen stands the recorder down before playing and stops this whenever the recorder gets Ready or a
/// Take starts, so playback never shares the audio session with a live input.
///
/// Nothing here runs on the audio thread: no completion handlers or taps (a closure made in @MainActor code traps when
/// the audio thread calls it, as the XR18 spike found). The end of the Take is found by reading the node's position.
@MainActor
@Observable
final class TakePlayer {
    private(set) var transport: TakePlayback?
    /// The Take number of the Take loaded, or nil.
    private(set) var takeNumber: Int?
    private(set) var error: String?
    /// The Take `error` is about.
    private(set) var errorTake: Int?
    /// Why playback last stopped or paused on its own, shown under the play bar in Debug builds (#1257).
    private(set) var lastStop: String?
    /// Called once playback has fully stopped and the audio session is released, so the recorder can get Ready again.
    @ObservationIgnored var onStop: (() -> Void)?

    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var players: [(stem: TakeContents.Stem, node: AVAudioPlayerNode, file: AVAudioFile)] = []
    /// The frame the nodes were last started from; their render position counts from here.
    @ObservationIgnored private var startFrame = 0
    @ObservationIgnored private var ticker: Task<Void, Never>?
    /// Held while a Take on the Drive is loaded: its Stems are read throughout playback.
    @ObservationIgnored private var driveAccess: DriveAccess?

    var isPlaying: Bool { transport?.isPlaying ?? false }

    /// Loads `contents` as Take `number`, after stopping whatever was loaded. A Stem file that can't be opened stays
    /// silent; a Take with none that open says so.
    func load(_ contents: TakeContents, take number: Int, driveAccess: DriveAccess?) {
        // Switching Takes isn't the end of playback: the recorder stays down, so `onStop` isn't called.
        stop(notifying: false)
        error = nil
        lastStop = nil
        errorTake = number
        // The session plays before the engine is built: an engine built while the recorder's record-only session was
        // still current was stopped by iOS about half a second into the first Play, when the category then changed
        // (Eric's iPhone, 2026-12-02). The second Play worked, as the session was already set.
        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            driveAccess?.end()
            self.error = "Couldn't play: \(error.localizedDescription)"
            return
        }
        #endif
        let engine = AVAudioEngine()
        var opened: [(stem: TakeContents.Stem, node: AVAudioPlayerNode, file: AVAudioFile)] = []
        for stem in contents.stems {
            guard let file = try? AVAudioFile(forReading: stem.file) else { continue }
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: file.processingFormat)
            opened.append((stem, node, file))
        }
        guard !opened.isEmpty else {
            driveAccess?.end()
            error = "This Take's Stems couldn't be opened."
            return
        }
        self.engine = engine
        players = opened
        self.driveAccess = driveAccess
        transport = TakePlayback.open(contents)
        takeNumber = number
    }

    func togglePlay() {
        guard var transport else { return }
        if transport.isPlaying {
            transport.pause()
            self.transport = transport
            stopNodes()
        } else {
            transport.play()
            self.transport = transport
            guard transport.isPlaying else { return }
            start(at: transport.position)
        }
    }

    /// The back button: the previous Marker, or 10 s back when the Take has no Markers.
    func back() { move { $0.back() } }
    /// The forward button: the next Marker, or 10 s forward when the Take has no Markers.
    func forward() { move { $0.forward() } }

    /// Solos the Stem holding `usbChannel`, or plays every Stem again for nil.
    func solo(_ usbChannel: Int?) {
        guard var transport else { return }
        transport.solo(usbChannel: usbChannel)
        self.transport = transport
        applyVolumes()
    }

    /// Stops playback, unloads the Take and releases the audio session and the Drive. Safe to call at any time.
    /// `notifying` false leaves `onStop` uncalled, for loading another Take.
    func stop(notifying: Bool = true, reason: String = "stopped") {
        guard engine != nil || transport != nil else { return }
        lastStop = "Stopped: \(reason), at \(transport.map { String(format: "%.1f", $0.seconds) } ?? "?") s"
        ticker?.cancel()
        ticker = nil
        stopNodes()
        engine?.stop()
        engine = nil
        players = []
        transport = nil
        takeNumber = nil
        driveAccess?.end()
        driveAccess = nil
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
        if notifying { onStop?() }
    }

    // MARK: - Engine

    private func move(_ change: (inout TakePlayback) -> Void) {
        guard var transport else { return }
        if transport.isPlaying, let played = playedFrame() { transport.reached(frame: played) }
        change(&transport)
        self.transport = transport
        if transport.isPlaying { start(at: transport.position) }
    }

    /// Starts every node at `frame`, at one host time slightly ahead, so all Stems begin on the same sample.
    private func start(at frame: Int) {
        guard let engine else { return }
        do {
            if !engine.isRunning { try engine.start() }
        } catch {
            self.error = "Couldn't play: \(error.localizedDescription)"
            transport?.pause()
            return
        }
        stopNodes()
        for player in players {
            let remaining = player.file.length - AVAudioFramePosition(frame)
            guard remaining > 0 else { continue }
            player.node.scheduleSegment(player.file, startingFrame: AVAudioFramePosition(frame),
                                        frameCount: AVAudioFrameCount(clamping: remaining), at: nil)
        }
        applyVolumes()
        let startTime = AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.05))
        for player in players { player.node.play(at: startTime) }
        startFrame = frame
        startTicker()
    }

    private func stopNodes() {
        for player in players { player.node.stop() }
    }

    private func applyVolumes() {
        guard let transport else { return }
        for player in players { player.node.volume = transport.isAudible(player.stem) ? 1 : 0 }
    }

    /// How far playback has got, in Take frames, from the first node's render position; nil before it starts.
    private func playedFrame() -> Int? {
        guard let node = players.first?.node, let rendered = node.lastRenderTime,
              let time = node.playerTime(forNodeTime: rendered) else { return nil }
        return startFrame + max(Int(time.sampleTime), 0)
    }

    /// Follows the position ten times a second on the main actor, and stops the nodes at the end of the Take.
    private func startTicker() {
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self, var transport = self.transport, transport.isPlaying else { return }
                // iOS stops the engine on a configuration change (another route, headphones out): pause where it was,
                // and Play goes on from there, rather than playing on to the wrong output.
                if self.engine?.isRunning != true {
                    if let played = self.playedFrame() { transport.reached(frame: played) }
                    self.lastStop = String(format: "Paused: the engine stopped, at %.1f s", transport.seconds)
                    transport.pause()
                    self.transport = transport
                    self.stopNodes()
                    return
                }
                if let played = self.playedFrame() { transport.reached(frame: played) }
                self.transport = transport
                if !transport.isPlaying {
                    self.lastStop = String(format: "Ended: reached %.1f s of %.1f s", transport.seconds, transport.lengthSeconds)
                    self.stopNodes()
                    return
                }
            }
        }
    }
}
