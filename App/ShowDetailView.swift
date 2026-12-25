import Destinations
import Recording
import SwiftUI

/// One Show's Markers by Take, with rename for the operator's Markers (not the ones the recorder placed).
struct ShowDetailView: View {
    let model: RecordScreenModel
    let show: ShowSummary
    @State private var takes: [TakeDetail]?
    @State private var renaming: (take: Int, marker: MarkerDetail)?
    @State private var newName = ""
    @State private var message: String?
    @State private var deletingTake: Int?
    @State private var deletingFile: (take: Int, channel: ChannelDetail)?
    @State private var savingTemplate = false
    @State private var templateName = ""
    @State private var playerInstalled = false
    /// The two availability levels, read once StoreKit has said whether this is TestFlight. Held here so the view
    /// redraws when the answer arrives rather than whenever something else happens to change.
    @State private var linkOpenOn = false
    @State private var linkStoreOn = false
    /// The button's action failed: say so under it until the next tap. ShowRecorder stays in front.
    @State private var linkFailure: String?
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    private let installedCheck = SoundcheckPlayerInstalledCheck.system

    var body: some View {
        Group {
            if let takes {
                ScrollViewReader { proxy in
                List {
                    soundcheckPlayerSection(.top)
                    if takes.isEmpty {
                        Text("No Takes yet").secondaryText()
                    }
                    ForEach(takes) { take in
                        Section {
                            if TakePlaybackAvailability.isAvailableInThisBuild {
                                PlayBar(model: model, take: take.number) { play(take: take.number) }
                            }
                            if take.markers.isEmpty {
                                Text("No Markers").secondaryText()
                            }
                            ForEach(Array(take.markers.enumerated()), id: \.offset) { _, marker in row(marker, take: take.number) }
                            if !take.channels.isEmpty {
                                DisclosureGroup("Stems (\(take.channels.count))") {
                                    ForEach(take.channels, id: \.number) { channel in
                                        HStack {
                                            Text("\(channel.number)").monospacedDigit().secondaryText()
                                            Text(channel.name)
                                            Spacer()
                                            Button("Delete…", role: .destructive) { deletingFile = (take.number, channel) }
                                                .buttonStyle(.borderless)
                                                .font(.caption)
                                        }
                                    }
                                }
                            }
                        } header: {
                            HStack {
                                Text(TakeMetadata.name(take: take.number))
                                Spacer()
                                Button("Delete…", role: .destructive) { deletingTake = take.number }
                                    .buttonStyle(.borderless)
                                    .font(.caption)
                            }
                        }
                    }
                    // "Get SoundcheckPlayer" sits below the Takes: it isn't about this Show's Takes until it is installed.
                    soundcheckPlayerSection(.belowTakes)
                    if let message {
                        Section { Text(message).errorText() }
                    }
                }
                #if os(iOS)
                // Room under the last footer, so a failure note there doesn't sit on the bottom edge of the iPad sheet.
                // The List's last offset includes this margin, so the scroll below still ends with the whole note shown.
                .contentMargins(.bottom, 16, for: .scrollContent)
                #endif
                // A failure note under "Get SoundcheckPlayer" can sit below the screen's edge: bring all of it into view.
                // On iOS the note is the Section's footer, and a List can't scroll to an id on footer content (round 3:
                // nothing moved, the note was cut off on iPhone and fully hidden below the iPad sheet's edge). So scroll
                // to the button's row with the row at the top: at the end of the List that can't happen, so the List
                // stops at its last offset, which shows the whole footer above the home indicator. On the Mac the note
                // is inside the row, so the row's bottom is the note's bottom. Twice: the first may run before the
                // footer's height is laid out.
                .onChange(of: linkFailure) { old, new in
                    guard old == nil, new != nil else { return }
                    Task { @MainActor in
                        await Task.yield()
                        withAnimation { proxy.scrollTo(Self.soundcheckPlayerRowID, anchor: Self.failureScrollAnchor) }
                        try? await Task.sleep(for: .milliseconds(100))
                        guard linkFailure != nil else { return }
                        withAnimation { proxy.scrollTo(Self.soundcheckPlayerRowID, anchor: Self.failureScrollAnchor) }
                    }
                }
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle(show.name)
        .toolbar {
            if model.templateAccess != .proOnly {
                ToolbarItem(placement: .secondaryAction) {
                    Button("Save as Template…") {
                        templateName = model.templateName(forShow: show.folder)
                        savingTemplate = true
                    }
                }
            }
            if let folder = show.shareFolder {
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: folder) { Label("Share", systemImage: "square.and.arrow.up") }
                }
            }
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { await reload() }
        .task {
            // TestFlight is known only after StoreKit answers; a Debug build needs no answer.
            if !SoundcheckPlayerLinkAvailability.isOpenOnInThisBuild { await DemoSignalAvailability.resolveEnvironment() }
            linkOpenOn = SoundcheckPlayerLinkAvailability.isOpenOnInThisBuild
            linkStoreOn = SoundcheckPlayerLinkAvailability.isStoreOnInThisBuild
            playerInstalled = installedCheck.isInstalled()
        }
        // SoundcheckPlayer may have been installed while this app was in the background.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                playerInstalled = installedCheck.isInstalled()
                linkFailure = nil
            }
        }
        // Leaving the Show stops playback, and the recorder gets Ready again.
        .onDisappear {
            model.player.stop(reason: "left the Show")
            linkFailure = nil
        }
        .sheet(item: Binding(get: { deletingFile.map { FileID(take: $0.take, channel: $0.channel) } }, set: { deletingFile = $0.map { ($0.take, $0.channel) } })) { id in
            DeleteShowSheet(model: model, show: show, take: id.take, channel: id.channel.number, fileLabel: id.channel.deleteLabel) { Task { await reload() } }
                .showRecorderAppearance(model.appearance)
        }
        .sheet(item: Binding(get: { deletingTake.map { TakeID(number: $0) } }, set: { deletingTake = $0?.number })) { id in
            DeleteShowSheet(model: model, show: show, take: id.number) { Task { await reload() } }
                .showRecorderAppearance(model.appearance)
        }
        .alert("Save as Template", isPresented: $savingTemplate) {
            TextField("Template name", text: $templateName)
            Button("Cancel", role: .cancel) {}
            Button("Save") { message = model.saveTemplate(fromShow: show.folder, named: templateName) }
        } message: {
            Text("Saves this Show's channel names and venue, with today's Pre-roll and Mixer.")
        }
        .alert("Rename Marker", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Rename") { if let renaming { Task { await rename(renaming.marker, inTake: renaming.take) } } }
        }
    }

    private var soundcheckPlayerButton: SoundcheckPlayerButton? {
        SoundcheckPlayerButton.make(
            installed: playerInstalled,
            openOn: linkOpenOn,
            storeOn: linkStoreOn,
            platform: .current,
            folderName: show.name,
            takeBusy: model.takeBusy || SoundcheckPlayerButtonOverride.current.takeBusy)
    }

    @ViewBuilder private func soundcheckPlayerSection(_ placement: SoundcheckPlayerButton.Placement) -> some View {
        if let button = soundcheckPlayerButton, button.placement == placement {
            #if os(macOS)
            // The Mac has no section footer under a row that reads as its note: keep the caption and the failure inside the row.
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    soundcheckPlayerControl(button)
                    if let caption = button.caption {
                        Text(caption).font(.caption).foregroundStyle(.secondary)
                    } else if let linkFailure {
                        failureNote(linkFailure)
                    }
                }
                .listRowSeparator(.hidden)
                .id(Self.soundcheckPlayerRowID)
            }
            #else
            Section {
                soundcheckPlayerControl(button)
                    .id(Self.soundcheckPlayerRowID)
            } footer: {
                if let caption = button.caption {
                    Text(caption)
                } else if let linkFailure {
                    failureNote(linkFailure)
                }
            }
            #endif
        }
    }

    private func soundcheckPlayerControl(_ button: SoundcheckPlayerButton) -> some View {
        Button { perform(button) } label: {
            Label(button.title, systemImage: button.systemImage)
                #if os(iOS)
                // In a List a Label's title doesn't take the disabled look by itself (it turned black while the
                // icon stayed blue): color the whole label, gray when disabled like Run Soundcheck.
                .foregroundStyle(button.isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                #endif
        }
        .disabled(!button.isEnabled)
        .accessibilityHint(button.accessibilityHint)
    }

    /// The SoundcheckPlayer button's row, which the List scrolls to when its failure note appears.
    private static let soundcheckPlayerRowID = "soundcheckPlayerRow"

    #if os(macOS)
    private static let failureScrollAnchor = UnitPoint.bottom
    #else
    private static let failureScrollAnchor = UnitPoint.top
    #endif

    /// The icon is orange, the text is the normal label color: orange text on the light background is 2.1:1, under AA.
    /// `Color.primary`, not the hierarchical `.primary`: in an iOS Section footer that resolves to the footer's gray.
    private func failureNote(_ message: String) -> some View {
        Label {
            Text(message).foregroundStyle(Color.primary)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
    }

    private func perform(_ button: SoundcheckPlayerButton) {
        linkFailure = nil
        let failed: @MainActor () -> Void = {
            linkFailure = button.failureMessage
            AccessibilityNotification.Announcement(button.failureMessage).post()
        }
        switch button.action {
        case .open(let url), .openStoreURL(let url):
            #if DEBUG
            if SoundcheckPlayerButtonOverride.current.opensFail { failed(); return }
            #endif
            // Not accepted, e.g. SoundcheckPlayer is installed but doesn't declare its scheme yet: say so, stay here.
            // Only an accepted open stops this Show's playback (SoundcheckPlayer shows the Take list, it never plays);
            // a failed open leaves it alone (`SoundcheckPlayerButton.outcome`). The recorder is never touched here.
            openURL(url) { accepted in
                switch button.outcome(openAccepted: accepted) {
                case .stopPlayback: model.player.stop(reason: "opened SoundcheckPlayer")
                case .showFailure: failed()
                case .nothing: break
                }
            }
        case .showStorePage(let appID, let campaignToken, let providerToken):
            #if DEBUG
            if SoundcheckPlayerButtonOverride.current.opensFail { failed(); return }
            #endif
            #if os(iOS)
            SoundcheckPlayerStorePage.present(
                appID: appID, campaignToken: campaignToken, providerToken: providerToken, failed: failed)
            #else
            // The Mac gets `.openStoreURL`, never this.
            failed()
            #endif
        case .hidden: break
        }
    }

    @ViewBuilder private func row(_ marker: MarkerDetail, take: Int) -> some View {
        let content = HStack {
            Text(marker.name)
            Spacer()
            Text(Self.clock(marker.seconds)).monospacedDigit().secondaryText()
        }
        if marker.operatorIndex != nil {
            Button { newName = marker.name; renaming = (take, marker) } label: { content }
                .buttonStyle(.plain)
                .accessibilityHint("Renames this Marker")
        } else {
            content
                .accessibilityElement(children: .combine)
                .accessibilityHint("Can't be renamed")
        }
    }

    private static func clock(_ seconds: Double) -> String {
        let total = Int(seconds)
        return total >= 3600
            ? String(format: "%d:%02d:%02d", total / 3600, total / 60 % 60, total % 60)
            : String(format: "%d:%02d", total / 60, total % 60)
    }

    private func reload() async {
        let folder = show.folder
        takes = await Task.detached { ShowDetail.read(showFolder: folder) }.value
    }

    private func rename(_ marker: MarkerDetail, inTake take: Int) async {
        guard let index = marker.operatorIndex else { return }
        // Through the Recorder, which waits for any move of Drive only Takes to end first (#630).
        let outcome = await model.recorder.renameMarker(
            at: index, to: newName, inTake: take, ofShow: show.name, allowsProExtras: model.pro.licensing().canUse(.showExtras))
        switch outcome.result {
        case .emptyName: message = "A Marker needs a name."
        case .renamed:
            message = outcome.failed.isEmpty ? nil : "Not renamed in the " + outcome.failed.map { $0.copy == .drive ? "Drive" : "Device" }.joined(separator: " and ") + " Copy: " + outcome.failed.map(\.reason).joined(separator: " ")
        default: message = "That Marker couldn't be renamed."
        }
        await reload()
    }
}

extension ShowDetailView {
    /// Plays Take `number`, or pauses and resumes it when it's the one loaded. The Take is opened from the Copy best to
    /// play (`ShowList.takes`); for the Drive's, the Drive is held for as long as it plays.
    fileprivate func play(take number: Int) {
        if model.player.takeNumber == number {
            model.player.togglePlay()
            return
        }
        let store = model.drive.store, deviceShow = show.folder, name = show.name
        Task {
            let opened: (TakeContents?, DriveAccess?) = await Task.detached {
                let access = store.beginAccess()
                let driveShow = access?.folder.appending(path: name, directoryHint: .isDirectory)
                let take = ShowList.takes(deviceShow: deviceShow, driveShow: driveShow).first { $0.metadata.take == number }
                return (take, access)
            }.value
            guard let contents = opened.0 else {
                opened.1?.end()
                message = "\(TakeMetadata.name(take: number)) couldn't be found on the Device or the Drive."
                return
            }
            let access = contents.copy == .drive ? opened.1 : nil
            if contents.copy != .drive { opened.1?.end() }
            model.startPlayback(contents, take: number, driveAccess: access)
        }
    }
}

/// One Take's play bar (#1257): back, play or pause, forward, the time, and a solo choice once the Take is loaded. Back
/// and forward jump between Markers, or skip 10 s when the Take has none, as in SoundcheckPlayer (ShowKit#30).
private struct PlayBar: View {
    let model: RecordScreenModel
    let take: Int
    let onPlay: () -> Void

    var body: some View {
        let player = model.player
        let current = player.takeNumber == take ? player.transport : nil
        let access = model.playbackAccess
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 20) {
                // Before the Take is loaded its Markers aren't known: the buttons show skips until then.
                let skips = current?.skipsInsteadOfMarkers ?? true
                Button { player.back() } label: { Image(systemName: skips ? "gobackward.10" : "backward.end.fill") }
                    .accessibilityLabel(skips ? "Back 10 seconds" : "Previous Marker").disabled(current == nil)
                Button(action: onPlay) { Image(systemName: current?.isPlaying == true ? "pause.fill" : "play.fill").font(.title2) }
                    .accessibilityLabel(current?.isPlaying == true ? "Pause" : "Play").disabled(access != .usable)
                Button { player.forward() } label: { Image(systemName: skips ? "goforward.10" : "forward.end.fill") }
                    .accessibilityLabel(skips ? "Forward 10 seconds" : "Next Marker").disabled(current == nil)
                Spacer()
                if let current {
                    Text("\(Self.clock(current.seconds)) / \(Self.clock(current.lengthSeconds))").monospacedDigit().secondaryText()
                }
            }
            .buttonStyle(.borderless)
            if let current, current.take.stems.count > 1 {
                Picker("Solo", selection: Binding(get: { current.soloChannel ?? 0 }, set: { player.solo($0 == 0 ? nil : $0) })) {
                    Text("All Stems").tag(0)
                    ForEach(current.take.stems, id: \.file) { stem in
                        Text("\(stem.usbChannels.map(String.init).joined(separator: "-"))  \(stem.name)").tag(stem.usbChannels.first ?? 0)
                    }
                }
            }
            if let note = access.note { Text(note).secondaryText() }
            if player.errorTake == take, let error = player.error { Text(error).errorText() }
            #if DEBUG
            if player.errorTake == take, let lastStop = player.lastStop { Text(lastStop).font(.caption).secondaryText() }
            #endif
        }
    }

    /// "1:05" or "1:02:05".
    static func clock(_ seconds: Double) -> String {
        let total = Int(seconds.rounded(.down))
        let h = total / 3600, m = total / 60 % 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

private struct TakeID: Identifiable { let number: Int; var id: Int { number } }
private struct FileID: Identifiable { let take: Int; let channel: ChannelDetail; var id: Int { take * 1000 + channel.number } }
