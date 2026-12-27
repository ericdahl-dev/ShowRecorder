import MixerLink
import Recording
import SwiftUI

/// Find mixers (#289): asks every address on this device's network for /xinfo and lists the mixers that answer.
/// Tapping one fills in its address and connects; with more than one of the Ready kind, it also picks it as the one
/// plugged in by USB (#1018). Only when the operator taps it; Settings is locked during a Take.
///
/// With `MultiNetworkScanAvailability` on (Debug and TestFlight, ShowKit 0.8.0, #92) it searches every network at once,
/// each row names the network its Mixer answered on, and a network with only a self-assigned address gets ShowKit's note.
///
/// An empty search retries once by itself when the Local Network prompt was likely just shown (`FindMixersRetry`, #1470).
struct FindMixersRow: View {
    @Bindable var model: RecordScreenModel
    let disabled: Bool
    @State private var searching = false
    /// Nil before the first search.
    @State private var found: [FoundMixer]?
    @State private var noNetwork = false
    /// Notes for networks that weren't searched (only a self-assigned address); every network only.
    @State private var notes: [String] = []
    /// Whether the last search was of every network, so its rows name their network.
    @State private var everyNetwork = false
    /// Whether the app is at the front, for the retry: the Local Network prompt makes the scene inactive.
    @State private var front = FindMixersFront()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack {
            Button(searching ? "Finding Mixers…" : "Find Mixers") { find() }
                .disabled(searching || disabled)
            if searching {
                Spacer()
                ProgressView()
                    #if os(macOS)
                    .controlSize(.small)
                    #endif
            }
        }
        .onAppear { front.update(isFront: scenePhase == .active) }
        // A search waiting for the app to come back to the front ends without its retry, so it never waits forever.
        .onDisappear { front.cancelWaiting() }
        .onChange(of: scenePhase) { _, phase in front.update(isFront: phase == .active) }
        ForEach(notes, id: \.self) { note in
            Text(note)
                .font(.footnote).secondaryText()
        }
        if noNetwork {
            // A network with only a self-assigned address already has its note.
            if notes.isEmpty {
                Text(MixerSearch.noNetworkNote)
                    .font(.footnote).secondaryText()
            }
        } else if let found, found.isEmpty, !searching {
            // On iOS the first search is also the first local-network send, so it asks for Local Network access and
            // the replies are lost while it asks. The search has already retried once then; this is for when that
            // also found nothing. One row: the status with its footnote under it.
            VStack(alignment: .leading, spacing: 4) {
                Text(MixerSearch.emptyStatus)
                    .secondaryText()
                Text(MixerSearch.emptyFootnote(deviceWord: ThisHardware.word, platform: .current))
                    .font(.footnote).secondaryText()
            }
            .accessibilityElement(children: .combine)
        } else if let found {
            // Two Mixers of the Ready kind: auto-gain moves preamps only on the one plugged in by USB (#1018).
            if model.mixer.asksForUSBMixer(among: found) {
                Text(MixerSearch.usbChoiceNote(platform: .current))
                    .font(.footnote).secondaryText()
                    .opacity(searching ? 0.4 : 1)
            }
            ForEach(found) { mixer in
                Button {
                    model.chooseMixer(mixer, among: found)
                } label: {
                    LabeledContent(MixerSearch.rowTitle(networkName: mixer.identity.networkName, model: mixer.identity.model),
                                   value: MixerSearch.rowValue(host: mixer.host, network: mixer.interface, everyNetwork: everyNetwork,
                                                               stacked: dynamicTypeSize.isAccessibilitySize))
                }
                // The last search's results, dimmed while a new one runs.
                .opacity(searching ? 0.4 : 1)
                .accessibilityLabel(MixerSearch.accessibilityLabel(
                    networkName: mixer.identity.networkName, model: mixer.identity.model, host: mixer.host,
                    network: mixer.interface, everyNetwork: everyNetwork))
                .accessibilityHint("Fills in its address and connects.")
                .disabled(disabled)
            }
        }
    }

    private func find() {
        guard MultiNetworkScanAvailability.isAvailableInThisBuild else {
            findOnOneNetwork()
            return
        }
        searching = true
        Task {
            let plan = await ScanPlan.current()
            everyNetwork = true
            notes = MixerSearch.notes(for: plan, everyNetwork: true)
            noNetwork = plan.networks.isEmpty
            if noNetwork {
                found = nil
            } else {
                found = await searchRetryingOnce { await MixerScanner.scan(plan) }
            }
            searching = false
            announceResult()
        }
    }

    /// As before #92: the first network only, unbound. The App Store build.
    private func findOnOneNetwork() {
        everyNetwork = false
        notes = []
        // Deprecated in ShowKit 0.8.0, but ShowKit offers no other one-network call, and this path must stay as it was.
        guard let range = ScanRange.currentNetwork() else {
            noNetwork = true
            found = nil
            announceResult()
            return
        }
        noNetwork = false
        searching = true
        Task {
            found = await searchRetryingOnce { await MixerScanner.scan(hosts: range.hosts) }
            searching = false
            announceResult()
        }
    }

    /// Runs `scan`, and once more when it finds nothing and the Local Network prompt was likely just shown (#1470).
    /// `searching` stays on across both, so the empty note never flashes between them. In a Debug build,
    /// `-findMixersForceEmpty` makes every scan find nothing, for the empty-state screenshot.
    private func searchRetryingOnce(_ scan: @escaping () async -> [FoundMixer]) async -> [FoundMixer] {
        let forceEmpty = launchFlag(FindMixersRetry.forceEmptyFlag)
        let outcome = await FindMixersRetry.search(
            store: .standard, front: front,
            pause: { try? await Task.sleep(for: FindMixersRetry.pause) },
            scan: { (forceEmpty ? [] : await scan(), nil) })
        return outcome.found
    }

    /// Tells VoiceOver how the search ended, since the list changes below the button without moving focus. With no
    /// network it reads the note on screen.
    private func announceResult() {
        AccessibilityNotification.Announcement(
            MixerSearch.announcement(foundCount: found?.count ?? 0, noNetwork: noNetwork, notes: notes)).post()
    }
}
