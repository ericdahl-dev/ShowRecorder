import AudioIO
import Foundation
import MixerLink
import Testing

@testable import Recording

/// Mixing Station adds an icon number to an X Air channel's name ("Kick_04"); ShowKit 0.9.4's `Source.displayName` drops it.
/// Screens and Stem names show `displayName`; Take.json and rename detection keep the raw `name` (ShowRecorder #1386).
@MainActor
@Suite("Channel display names (#1386)")
struct ChannelDisplayNameTests {
    /// A Source as an X Air gives it: the raw name from the Mixer and the name to show.
    static func xAir(_ raw: String, shown: String, routedFrom: String? = nil) -> Source {
        var source = Source(name: raw, color: .off)
        source.displayName = shown
        source.routedFrom = routedFrom
        return source
    }

    static let sources = [xAir("Kick_04", shown: "Kick"), Source.fallback(usbChannel: 2), xAir("Vox Lead_12", shown: "Vox Lead")]

    @Test("The channel names page and the record screen show the display name: the row's hint, the name, and the naming box's start")
    func screens() {
        let naming = ChannelNaming(typed: [3: "Lead"])
        #expect(naming.mixerName(1, sources: Self.sources) == "Kick")
        #expect(naming.hint(1, sources: Self.sources) == "Kick")
        #expect(naming.displayName(1, sources: Self.sources) == "Kick")
        #expect(naming.editText(1, sources: Self.sources) == "Kick")
        #expect(naming.rows(channelCount: 3, sources: Self.sources).map(\.hint) == ["Kick", "USB 02", "Vox Lead"])
        #expect(ChannelNaming().displayName(3, sources: Self.sources) == "Vox Lead")
        #expect(naming.displayName(3, sources: Self.sources) == "Lead", "a typed name still wins")
    }

    @Test("At the press a Mixer Source keeps its raw name and its display name; a name typed by hand is both, exactly as typed")
    func takeSources() {
        let naming = ChannelNaming(typed: [1: "Mic_2", 2: "Snare_16"])
        let sources = naming.sources(for: Self.sources, channelCount: 3, allowance: nil)
        #expect(sources[0].name == "Mic_2" && sources[0].displayName == "Mic_2", "typing \"Mic_2\" shows \"Mic_2\"")
        #expect(sources[1].name == "Snare_16" && sources[1].displayName == "Snare_16", "never cleaned up")
        #expect(sources[2].name == "Vox Lead_12" && sources[2].displayName == "Vox Lead")
        let untyped = ChannelNaming().sources(for: Self.sources, channelCount: 1, allowance: nil)
        #expect(untyped[0].name == "Kick_04" && untyped[0].displayName == "Kick")
    }

    @Test("Free's generic names have the same name and display name")
    func free() {
        let free = ChannelNaming().sources(for: Self.sources, channelCount: 2, allowance: Entitlement.allowance(for: .free, channelCount: 2))
        #expect(free.map(\.displayName) == ["USB 01", "USB 02"])
    }

    @Test("Rename detection stays on the raw name: a change in the icon number alone is a rename, though the shown name is the same")
    func suffixOnlyRename() {
        var naming = ChannelNaming()
        naming.takeStarted(with: [Self.xAir("Kick_04", shown: "Kick", routedFrom: "In 1")])
        let events = naming.mixerOffered([Self.xAir("Kick_05", shown: "Kick", routedFrom: "In 1")])
        #expect(events == [.renamed(channel: 1, from: "Kick_04", to: "Kick_05")])
        #expect(naming.mixerOffered([Self.xAir("Kick_05", shown: "Kick", routedFrom: "In 1")]).isEmpty, "a repeat is nothing")
        #expect(naming.mixerOffered([Self.xAir("Kick_05", shown: "Kick In", routedFrom: "In 1")]).isEmpty,
                "a change of the shown name alone is not a rename: the Mixer's name did not change")
    }

    @Test("A late name keeps its raw name for Take.json and its display name for the Stem's file")
    func lateNames() {
        var naming = ChannelNaming(typed: [2: "Snare_9"])
        naming.takeStarted(with: [Source.fallback(usbChannel: 1), Source.fallback(usbChannel: 2)])
        naming.mixerOffered([Self.xAir("Kick_04", shown: "Kick"), Self.xAir("Snr_03", shown: "Snr")])
        let end = naming.takeEnded(allowance: nil, onFiles: [1: "USB 01", 2: "USB 02"])
        #expect(end.names == [1: "Kick_04", 2: "Snare_9"])
        #expect(end.late == [1])
        #expect(naming.lateShownNames == [1: "Kick"])
    }

    @Test("The routing check names a channel by its display name")
    func routingCheckNames() {
        #expect(RoutingCheck.names(from: Self.sources) == [1: "Kick", 3: "Vox Lead"])
    }
}

/// The same, through a recorded Take.
@MainActor
@Suite("Display names on a Take (#1386)")
struct DisplayNameTakeTests {
    let root = FileManager.default.temporaryDirectory.appending(path: "DisplayNameTakeTests-\(UUID().uuidString)")
    var take: URL { root.appending(path: "2026-10-06 Show/Take 01") }

    func record(startSources: [Source] = [], typed: [Int: String] = [:], during: (Recorder) -> Void = { _ in }) async throws {
        let device = FakeAudioDevice(inputChannelCount: 2)
        let recorder = Recorder(deviceFolder: root, now: { RecordingTakeTests.showDay })
        try recorder.getReady(device)
        for (number, name) in typed { _ = recorder.setChannelName(name, forChannel: number) }
        try recorder.startTake(sources: startSources)
        device.deliver(Array(repeating: [0], count: 2))
        during(recorder)
        try await recorder.stopTake()
        await recorder.waitForRepair()
    }

    static let named = [ChannelDisplayNameTests.xAir("Kick_04", shown: "Kick"), ChannelDisplayNameTests.xAir("Vox Lead_12", shown: "Vox Lead")]

    @Test("A Take that starts with Mixer names: the Stem files and their descriptions use the display name; Take.json keeps the raw name")
    func stemsAtStart() async throws {
        try await record(startSources: Self.named)
        #expect(try ParsedStem(contentsOf: take.appending(path: "01 Kick.wav")).description == "Kick")
        #expect(try ParsedStem(contentsOf: take.appending(path: "02 Vox Lead.wav")).description == "Vox Lead")
        #expect(try TakeMetadata.read(fromTakeFolder: take).usbChannels.map(\.name) == ["Kick_04", "Vox Lead_12"])
    }

    @Test("Names that arrive during a Take: the Stems are renamed to the display name; Take.json keeps the raw name")
    func stemsAtEnd() async throws {
        try await record { $0.offerSources(Self.named) }
        #expect(try ParsedStem(contentsOf: take.appending(path: "01 Kick.wav")).description == "Kick")
        #expect(try ParsedStem(contentsOf: take.appending(path: "02 Vox Lead.wav")).description == "Vox Lead")
        let channels = try TakeMetadata.read(fromTakeFolder: take).usbChannels
        #expect(channels.map(\.name) == ["Kick_04", "Vox Lead_12"])
        #expect(channels.map(\.nameArrivedLate) == [true, true])
    }

    @Test("A name typed with an icon-like ending names the Stem exactly as typed")
    func typedNameAsTyped() async throws {
        try await record(startSources: Self.named, typed: [1: "Mic_2"])
        #expect(FileManager.default.fileExists(atPath: take.appending(path: "01 Mic_2.wav").path))
        #expect(try TakeMetadata.read(fromTakeFolder: take).usbChannels.map(\.name) == ["Mic_2", "Vox Lead_12"])
    }

    @Test("The re-patch warning names the Stem as its file is named")
    func routingNotice() async throws {
        let device = FakeAudioDevice(inputChannelCount: 2)
        let recorder = Recorder(deviceFolder: root, now: { RecordingTakeTests.showDay })
        try recorder.getReady(device)
        let start = [ChannelDisplayNameTests.xAir("Kick_04", shown: "Kick", routedFrom: "ch:1")]
        try recorder.startTake(sources: start)
        device.deliver(Array(repeating: [0], count: 2))
        recorder.offerSources([ChannelDisplayNameTests.xAir("Snare_03", shown: "Snare", routedFrom: "ch:3")])
        #expect(recorder.routingNotice == "USB 01 now carries Snare (was Kick). Its Stem keeps the name Kick; a Marker marks the change.")
        try await recorder.stopTake()
        await recorder.waitForRepair()
        let logged = try TakeMetadata.read(fromTakeFolder: take).routingChanges
        #expect(logged?.map(\.from) == ["Kick_04"] && logged?.map(\.to) == ["Snare_03"], "Take.json keeps the Mixer's raw names")
    }

    func startWithKick() throws -> (Recorder, FakeAudioDevice) {
        let device = FakeAudioDevice(inputChannelCount: 2)
        let recorder = Recorder(deviceFolder: root, now: { RecordingTakeTests.showDay })
        try recorder.getReady(device)
        try recorder.startTake(sources: [ChannelDisplayNameTests.xAir("Kick_04", shown: "Kick", routedFrom: "ch:1")])
        device.deliver(Array(repeating: [0], count: 2))
        return (recorder, device)
    }

    @Test("The re-patch Marker is named with the shown names; Take.json's routing change keeps the raw ones")
    func repatchMarker() async throws {
        let (recorder, _) = try startWithKick()
        recorder.offerSources([ChannelDisplayNameTests.xAir("Snare_03", shown: "Snare", routedFrom: "ch:3")])
        try await recorder.stopTake()
        await recorder.waitForRepair()
        let metadata = try TakeMetadata.read(fromTakeFolder: take)
        #expect(metadata.markers.filter { $0.origin == .routing }.map(\.name) == ["USB 01 re-patched: Kick to Snare"])
        #expect(metadata.routingChanges?.map(\.from) == ["Kick_04"] && metadata.routingChanges?.map(\.to) == ["Snare_03"])
    }

    @Test("A second re-patch right after the first still merges into one Marker, named with the shown names")
    func repatchMerges() async throws {
        let (recorder, device) = try startWithKick()
        recorder.offerSources([ChannelDisplayNameTests.xAir("Snare_03", shown: "Snare", routedFrom: "ch:3")])
        device.deliver(Array(repeating: [0], count: 2))
        recorder.offerSources([ChannelDisplayNameTests.xAir("Tom_05", shown: "Tom", routedFrom: "ch:5")])
        try await recorder.stopTake()
        await recorder.waitForRepair()
        let metadata = try TakeMetadata.read(fromTakeFolder: take)
        #expect(metadata.markers.filter { $0.origin == .routing }.map(\.name) == ["USB 01 re-patched: Kick to Tom"])
        #expect(metadata.routingChanges?.map(\.from) == ["Kick_04"] && metadata.routingChanges?.map(\.to) == ["Tom_05"])
    }

    @Test("The gain Marker calls the channel by its shown name")
    func gainMarker() async throws {
        let (recorder, _) = try startWithKick()
        recorder.logGainChange(GainLogTests.change)
        try await recorder.stopTake()
        await recorder.waitForRepair()
        let names = try TakeMetadata.read(fromTakeFolder: take).markers.filter { $0.origin == .gain }.map(\.name)
        #expect(names.count == 1 && names[0].hasPrefix("Kick: gain"), "\(names)")
    }
}
