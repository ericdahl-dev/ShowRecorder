import AutoGain
import Foundation
import MixerLink
@testable import Recording
import Telemetry
import Testing

/// mixer_feature_used for auto-gain and its Undo (ShowKit#97): sent only when a run actually left a preamp moved, or an
/// Undo actually put one back. `MixerSession.featureUsed` keeps it to once per feature per app session.
@MainActor
@Suite("Mixer gain: feature telemetry")
struct MixerGainTelemetryTests {
    /// Collects the events a Mixer session is asked to send.
    final class Events {
        var sent: [TelemetryEvent] = []
    }

    /// A Mixer gain on a fake control, with a Mixer session that records every event it is asked to send.
    func make(measure: ((FakeGainControl) -> (Int) async -> Double?)? = nil, source: [Int: Double] = [:], channels: Int = 1)
        -> (MixerGain, FakeGainControl, Events)
    {
        let control = FakeGainControl(
            gainDb: Dictionary(uniqueKeysWithValues: (1...channels).map { ($0, 0.0) }),
            channelOfUSB: Dictionary(uniqueKeysWithValues: (1...channels).map { ($0, $0) }))
        let mixerGain = MixerGain(makeSession: { _ in
            let levels = AutoGainSessionTests.meters(control, source: source)
            let chosen: (Int) async -> Double? = measure?(control) ?? { await levels($0) }
            return AutoGainSession(control: control, measure: chosen)
        })
        let session = MixerSearch.session(
            store: UserDefaults(suiteName: "MixerGainTelemetryTests-\(UUID().uuidString)")!,
            everyNetwork: { false }, checksUSBMixer: { false })
        let events = Events()
        session.sendEvent = { events.sent.append($0) }
        mixerGain.mixer = session
        return (mixerGain, control, events)
    }

    @Test("A run that moved a preamp sends mixer_feature_used auto_gain, with exactly this property")
    func runThatMoved() async {
        let (mixerGain, control, events) = make(source: [1: -40])
        await mixerGain.run([1])
        #expect(control.gainDb[1] == 22)
        #expect(events.sent == [.mixerFeatureUsed(feature: .autoGain)])
        #expect(events.sent.first?.properties == ["feature": .string("auto_gain")])
    }

    @Test("A run that moved nothing (already on target) sends nothing")
    func runThatMovedNothing() async {
        let (mixerGain, control, events) = make(source: [1: -18, 2: -18], channels: 2)
        await mixerGain.run([1, 2])
        #expect(control.gainDb[1] == 0 && control.gainDb[2] == 0)
        #expect(events.sent.isEmpty)
    }

    @Test("A run that stopped and put its gain back sends nothing")
    func runThatPutItBack() async {
        // The level never follows the gain, so the run stops and undoes its own move.
        let (mixerGain, control, events) = make(measure: { _ in { _ in -40 } })
        await mixerGain.run([1])
        #expect(mixerGain.results[1] == .stopped(usbChannel: 1, channel: 1))
        #expect(control.gainDb[1] == 0)
        #expect(events.sent.isEmpty)
    }

    @Test("A run whose audio stopped after a gain step reports no signal but still sends auto_gain: the preamp stayed moved")
    func runWhoseAudioStopped() async {
        var measured = 0
        let (mixerGain, control, events) = make(measure: { control in
            { usb in
                measured += 1
                return measured == 1 ? -40 + (control.gainDb[usb] ?? 0) : nil
            }
        })
        await mixerGain.run([1])
        #expect(mixerGain.results[1] == .skipped(usbChannel: 1, reason: .noSignal))
        #expect(control.gainDb[1] != 0)
        #expect(events.sent == [.mixerFeatureUsed(feature: .autoGain)])
    }

    @Test("A run that did not start (a Take is running) sends nothing")
    func runLockedByTake() async {
        let (mixerGain, _, events) = make(source: [1: -40])
        mixerGain.handle(.takeStarted(take: 1))
        await mixerGain.run([1])
        #expect(events.sent.isEmpty)
    }

    @Test("An Undo that put a preamp back sends mixer_feature_used auto_gain_undo, with exactly this property")
    func undoThatPutBack() async {
        let (mixerGain, control, events) = make(source: [1: -40])
        await mixerGain.run([1])
        await mixerGain.undo(1)
        #expect(control.gainDb[1] == 0)
        #expect(events.sent == [.mixerFeatureUsed(feature: .autoGain), .mixerFeatureUsed(feature: .autoGainUndo)])
        #expect(events.sent.last?.properties == ["feature": .string("auto_gain_undo")])
    }

    @Test("Undo all sends auto_gain_undo")
    func undoAll() async {
        let (mixerGain, control, events) = make(source: [1: -40, 2: -40], channels: 2)
        await mixerGain.run([1, 2])
        await mixerGain.undoAll()
        #expect(control.gainDb[1] == 0 && control.gainDb[2] == 0)
        #expect(events.sent.filter { $0 == .mixerFeatureUsed(feature: .autoGainUndo) }.count == 1)
    }

    @Test("An Undo with nothing to undo sends nothing")
    func undoNothing() async {
        let (mixerGain, _, events) = make(source: [1: -18])
        await mixerGain.run([1])
        await mixerGain.undo(1)
        await mixerGain.undoAll()
        #expect(events.sent.isEmpty)
    }

    @Test("An Undo a Take locked out sends nothing")
    func undoLockedByTake() async {
        let (mixerGain, control, events) = make(source: [1: -40])
        await mixerGain.run([1])
        mixerGain.handle(.takeStarted(take: 1))
        await mixerGain.undo(1)
        #expect(control.gainDb[1] == 22)
        #expect(events.sent == [.mixerFeatureUsed(feature: .autoGain)])
    }
}
