import MixerLink
import Recording
import SwiftUI

/// Find mixers (#289): asks every address on this device's network for /xinfo and lists the mixers that answer.
/// Tapping one fills in its address and connects; with more than one of the Ready kind, it also picks it as the one
/// plugged in by USB (#1018). Only when the operator taps it; Settings is locked during a Take.
///
/// With `MultiNetworkScanAvailability` on (Debug and TestFlight, ShowKit 0.8.0, #92) it searches every network at once,
/// each row names the network its Mixer answered on, and a network with only a self-assigned address gets ShowKit's note.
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

    var body: some View {
        HStack {
            Button(searching ? "Finding Mixers…" : "Find Mixers") { find() }
                .disabled(searching || disabled)
            if searching {
                Spacer()
                ProgressView()
            }
        }
        ForEach(notes, id: \.self) { note in
            Text(note)
                .font(.footnote).secondaryText()
        }
        if noNetwork {
            // A network with only a self-assigned address already has its note.
            if notes.isEmpty {
                Text("Not on a Wi-Fi or Ethernet network.")
                    .font(.footnote).secondaryText()
            }
        } else if let found, found.isEmpty, !searching {
            // On iOS the first search is also the first local-network send, so it asks for Local Network access and
            // the replies are lost while it asks.
            Text(MixerSearch.emptyStatus)
                .secondaryText()
            Text(MixerSearch.emptyFootnote(deviceWord: ThisHardware.word, platform: .current))
                .font(.footnote).secondaryText()
        } else if let found {
            // Two Mixers of the Ready kind: auto-gain moves preamps only on the one plugged in by USB (#1018).
            if model.mixer.asksForUSBMixer(among: found) {
                Text("More than one Mixer of this kind answered. Tap the one plugged in by USB.")
                    .font(.footnote).secondaryText()
            }
            ForEach(found) { mixer in
                Button {
                    model.chooseMixer(mixer, among: found)
                } label: {
                    LabeledContent(MixerSearch.rowTitle(networkName: mixer.identity.networkName, model: mixer.identity.model),
                                   value: MixerSearch.rowValue(host: mixer.host, network: mixer.interface, everyNetwork: everyNetwork))
                }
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
                found = await MixerScanner.scan(plan)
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
            return
        }
        noNetwork = false
        searching = true
        Task {
            found = await MixerScanner.scan(hosts: range.hosts)
            searching = false
            announceResult()
        }
    }

    /// Tells VoiceOver how the search ended, since the list changes below the button without moving focus.
    private func announceResult() {
        AccessibilityNotification.Announcement(MixerSearch.announcement(foundCount: found?.count ?? 0)).post()
    }
}
