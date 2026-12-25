import AudioIO
import Recording
import CoreAudioIO
import Destinations
import MixerLink
import SwiftUI
import TakeActivity
import Telemetry
#if os(iOS)
import AVFAudio
import UIKit
#endif

/// The record screen. While it is showing, the recorder is Ready on the chosen device.
///
/// It shows the Take, not its setup: meters, transport, Markers, one status strip and one alert.
/// Input, Drive and Mixer Link are set in Settings.
struct RecordScreen: View {
    @Bindable var model: RecordScreenModel
    @Environment(\.scenePhase) private var scenePhase
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #endif
    @State private var showingSettings = false
    /// When Stop was pressed, so the timer holds that time while the Take is being saved.
    @State private var finishingSince: Date?
    @State private var showingMarkers = false
    /// How wide the transport is, so the gap between Stop and Marker can shrink on a very narrow screen.
    @State private var transportWidth: CGFloat = 402
    @State private var showingNewShow = false
    /// The landscape column on screen (#1035): the compact one puts the Show name in the header instead.
    @State private var columnLayout: TransportColumnLayout = .full
    /// The links' words grow with the text size; a row may shrink them together to 80%.
    @ScaledMetric(relativeTo: .caption2) private var linkWordSize: CGFloat = 11
    @State private var namingChannel: Int?
    @State private var channelName = ""
    @State private var showingChannelNames = false
    @State private var showingAutoGain = false
    @State private var showingShowList = launchFlag("-showList")
    @State private var settingsSection: SettingsSection?
    @State private var showingTrialOffer = false
    /// The Trial sheet the days chip opens (#743).
    @State private var showingTrialStatus = false
    @AppStorage(License.trialOfferedKey) private var trialOffered = false
    /// The paywall on screen. `model.paywall` is one that came due; it waits here until no other sheet is up (#357).
    @State private var shownPaywall: PaywallRequest?
    #if DEBUG && os(iOS)
    /// The headphone monitor experiment's switches (#233), in a sheet so the meters keep their height.
    @State private var showingMonitor = false
    #endif

    /// Whether a sheet is up, so the record screen doesn't present another over it.
    private var anotherSheetOpen: Bool {
        #if DEBUG && os(iOS)
        if showingMonitor { return true }
        #endif
        return showingSettings || showingMarkers || showingNewShow || showingShowList || showingChannelNames || showingAutoGain
            || showingTrialOffer || showingTrialStatus || model.showingSoundcheck || model.showingMoves || shownPaywall != nil
    }

    /// Shows a paywall that came due, else the first-launch Trial offer, once no other sheet is up.
    private func presentWaitingSheet() {
        guard !anotherSheetOpen else { return }
        if let request = model.paywall {
            model.paywall = nil
            shownPaywall = request
            return
        }
        guard model.trialOfferDue(alreadyOffered: trialOffered, anotherSheetOpen: anotherSheetOpen) else { return }
        trialOffered = true
        showingTrialOffer = true
    }

    /// Landscape iPhone is short, not narrow: a Pro Max in landscape is wide but still short.
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isLandscape: Bool { verticalSizeClass == .compact }

    var body: some View {
        // One root for both layouts. The task, idle timer, sheet and dialog below hang on it, so rotating
        // swaps the arrangement but never goes away (which would stand down the recorder).
        ZStack {
            if isLandscape { landscape } else { portrait }
        }
        // Text grows with Dynamic Type up to a point: past it the meters and the transport would no longer fit (#249).
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        // The loop is the model's, started once; the screen only says when it appears and goes away.
        .task { model.start() }
        .onAppear {
            model.screenAppeared()
            // Screenshot and test flags open these the way a tap would.
            if launchFlag("-showSettings") { showSettings(nil) }
            if launchFlag("-channelNames") { open(.channelNames) }
            if launchFlag("-showMarkers") { open(.markers) }
            if launchFlag("-soundcheck") { model.showingSoundcheck = true }
            if launchFlag("-autoGainDemo") { showingAutoGain = true }
        }
        .onDisappear { model.screenDisappeared() }
        .sheet(isPresented: $showingMarkers) {
            NavigationStack {
                MarkerListView(model: model)
                    .navigationTitle("Markers")
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Done") { showingMarkers = false } }
                    }
            }
            #if os(macOS)
            .frame(minWidth: 440, minHeight: 360)
            #endif
            .showRecorderAppearance(model.appearance)
        }
        // Record to (#805): an alert can't show over a sheet, so it waits for sheets to close; Settings asks itself.
        .modifier(MoveOfferAlert(recorder: model.recorder, waits: anotherSheetOpen))
        .alert(
            "Name channel \(namingChannel ?? 0)",
            isPresented: Binding(get: { namingChannel != nil }, set: { if !$0 { namingChannel = nil } })
        ) {
            TextField("Name", text: $channelName)
            Button("Cancel", role: .cancel) {}
            Button("Save") { if let namingChannel { model.recorder.updateChannelName(channelName, forChannel: namingChannel) } }
        } message: {
            Text("The files take the name when the Take ends. Leave it empty to take the name off.")
        }
        // Each sheet applies the Appearance itself: iOS presents a sheet on its own, and one that only inherits the
        // window's look keeps the old one until it is shown again.
        #if DEBUG && os(iOS)
        .sheet(isPresented: $showingMonitor) { MonitorExperimentSheet().showRecorderAppearance(model.appearance) }
        #endif
        .sheet(isPresented: $showingNewShow) { NewShowSheet(model: model).showRecorderAppearance(model.appearance) }
        .sheet(isPresented: $model.showingSoundcheck) { SoundcheckView(model: model).showRecorderAppearance(model.appearance) }
        .sheet(isPresented: $model.showingMoves) { MoveReportSheet(recorder: model.recorder).showRecorderAppearance(model.appearance) }
        .sheet(isPresented: $showingShowList) { ShowListView(model: model).showRecorderAppearance(model.appearance) }
        .sheet(isPresented: $showingChannelNames) { ChannelNamesView(model: model).showRecorderAppearance(model.appearance) }
        .sheet(isPresented: $showingAutoGain) { AutoGainSheet(model: model).showRecorderAppearance(model.appearance) }
        .sheet(isPresented: $showingTrialOffer) { TrialSheet(store: model.pro).showRecorderAppearance(model.appearance) }
        .sheet(isPresented: $showingTrialStatus) { TrialStatusSheet(store: model.pro).showRecorderAppearance(model.appearance) }
        .sheet(item: $shownPaywall) { request in PaywallSheet(store: model.pro, moment: request.moment, mixerModel: model.mixer.identity?.model).showRecorderAppearance(model.appearance) }
        // The first-launch Trial offer: once, when the Pro price has loaded, never during a Take and never over another
        // sheet. A paywall that came due waits for other sheets too: presenting over Settings closed both (#357).
        .onChange(of: model.pro.proProduct?.displayPrice, initial: true) { _, _ in presentWaitingSheet() }
        .onChange(of: anotherSheetOpen) { _, _ in presentWaitingSheet() }
        .onChange(of: model.paywall) { _, _ in presentWaitingSheet() }
        #if os(macOS)
        .background(WindowCloseGuard(model: model))
        #endif
        // A Mixer Link that comes up during a Take names its Stems when the Take ends.
        .onChange(of: model.linkedSources) { _, sources in model.recorder.offerSources(sources) }
        // Drive only Takes left on the Device move when the Drive connects (#630); never during a Take.
        .onChange(of: model.drive.status) { old, status in
            if case .available(let drive) = status {
                // Another Drive folder is a new connection, so Record to (#805) asks again.
                if case .available(let before) = old, before.folder != drive.folder { model.recorder.driveWentAway() }
                model.recorder.driveMayHaveConnected()
            } else { model.recorder.driveWentAway() }
        }
        // Locking the screen or leaving the app never ends a Take; becoming active retries input
        // that an interruption left stopped.
        .onChange(of: scenePhase) { _, phase in
            // A green banner's 10 s count only while the app is in front, not under Control Center or behind other windows (#758).
            model.setOnScreen(phase == .active)
            switch phase {
            case .active:
                model.screenBecameActive()
                Task {
                    await model.handle(.becameActive)
                    await model.refreshDriveOnBecomingActive()
                    // A Drive that was abandoned at Stop may be back (#817).
                    await model.recorder.recoverAbandonedCopies()
                }
            case .background:
                // iOS suspends the app: a paused test would read as a stall.
                model.speedTest.cancel()
                model.screenBecameIdle()
                Task { await model.handle(.movedToBackground) }
            default: break
            }
        }
        #if os(iOS)
        // Keep the screen awake while the record screen is showing.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        // A sheet, so opening Settings never takes the record screen (and the Ready recorder) away.
        .sheet(isPresented: $showingSettings) {
            NavigationStack {
                SettingsView(model: model, scrollTo: settingsSection)
                    .modifier(MoveOfferAlert(recorder: model.recorder, waits: false))
                    .navigationTitle("Settings")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Done") { showingSettings = false } }
                    }
            }
            .presentationDetents([.large])
            .showRecorderAppearance(model.appearance)
        }
        #endif
        .confirmationDialog("Stop \(model.takeTitle)?", isPresented: $model.confirmingStop, titleVisibility: .visible) {
            Button("Stop Take", role: .destructive) { Task { await model.stop() } }
            Button("Keep Going", role: .cancel) {}
        }
        // A Take the recorder ended by itself (out of space, no Destination) takes the question with it, so it
        // never offers "Keep Going" with nothing recording (#322).
        .onChange(of: model.recorder.isRecording) { _, recording in
            if !recording { model.confirmingStop = false; model.clearStopHint() }
        }
        .onChange(of: model.recorder.isFinishing) { _, finishing in
            finishingSince = finishing ? .now : nil
        }
    }

    /// Outside a Take a chip opens its part of Settings; during one it only retries (Drive, Mixer).
    private func chipTapped(_ kind: StatusChip.Kind) {
        if model.recorder.isRecording {
            model.retryDuringTake(kind)
        } else {
            showSettings(kind.settingsSection)
        }
    }

    /// Like the paywall, the Trial sheet never opens during a Take.
    private func trialChipTapped() {
        if !model.recorder.isRecording { showingTrialStatus = true }
    }

    private func showSettings(_ section: SettingsSection?) {
        #if os(macOS)
        openSettings()
        #else
        // Always a full sheet: squeezed into the meters' place it showed only a few rows (Eric, v0.1.20).
        // It is locked during a Take anyway, so it doesn't need Stop and Marker beside it.
        settingsSection = section
        showingSettings = true
        #endif
    }

    /// Opens the Marker list or Channel names as a full sheet. Never in the meters' place: Eric didn't want
    /// anything over the meters (TestFlight feedback on v0.1.20).
    private func open(_ kind: LivePanel) {
        switch kind {
        case .markers: showingMarkers = true
        case .channelNames: showingChannelNames = true
        }
    }

    private var portrait: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            StatusStrip(chips: model.chips, extras: model.extraChips, tap: chipTapped, tapTrial: trialChipTapped)
            // `-screenshotWindow` (Debug only): no empty alert band above the meters in a screenshot; the meters take it.
            if !(launchFlag("-screenshotWindow") && model.alerts.top == nil) {
                AlertSlot(queue: model.alerts, perform: model.perform, swipe: model.swipe)
            }
            MeterGrid(model: model.meterModel, clipped: model.recorder.clippedChannels, clearClip: { model.recorder.clearClip(channel: $0) }, notArmed: model.notArmedLanes, armChannel: model.offersChannelArming ? { model.setChannelArmed($0, $1) } : nil, sources: model.linkedSources, typedNames: model.recorder.channelNames, nameChannel: nameChannel)
                .overlay { if let block = model.recordBlock { StoodDownNotice(block: block, perform: model.perform) } }
            transport
        }
        .padding()
    }

    /// Header and status strip share one 44 pt row, the meters take the full height below it, and the
    /// transport is a column at the trailing edge (or the leading edge, for left-handed use). An urgent alert takes
    /// the status strip's place in the top row, never the meters' (#644).
    ///
    /// The top row is pinned (#1035): it takes its height first and the meters and column get what is left, so large
    /// text or Display Zoom can never push it, and the gear with it, off the screen.
    private var landscape: some View {
        VStack(spacing: Column.rowSpacing) {
            HStack(spacing: 10) {
                landscapeHeader
                    .frame(maxWidth: 190, alignment: .leading)
                LandscapeAlertRow(alerts: model.alerts, chips: model.chips, extras: model.extraChips, perform: model.perform, swipe: model.swipe, tap: chipTapped, tapTrial: trialChipTapped)
                markersButton
                gearButton
            }
            .frame(minHeight: Column.topRowHeight)
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(1)
            HStack(alignment: .top, spacing: 12) {
                if model.transportLeading { transportColumn }
                MeterGrid(model: model.meterModel, clipped: model.recorder.clippedChannels, clearClip: { model.recorder.clearClip(channel: $0) }, notArmed: model.notArmedLanes, armChannel: model.offersChannelArming ? { model.setChannelArmed($0, $1) } : nil, sources: model.linkedSources, typedNames: model.recorder.channelNames, nameChannel: nameChannel, compact: true)
                    .overlay { if let block = model.recordBlock { StoodDownNotice(block: block, perform: model.perform) } }
                if !model.transportLeading { transportColumn }
            }
            // Bounded: it takes the height left and never more, so nothing centers a stack taller than the screen.
            .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal)
        .padding(.vertical, Column.screenPadding)
    }

    private typealias Column = TransportColumnLayout

    /// The landscape header: the compact column's Show name moves here, and a tap on it opens the Show sheet.
    @ViewBuilder private var landscapeHeader: some View {
        if columnLayout.showNameInHeader, !model.takeBusy {
            Button { showingNewShow = true } label: { headerSummary(compact: true, showNameInHeader: true) }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the Show sheet")
        } else {
            headerSummary(compact: true, showNameInHeader: columnLayout.showNameInHeader)
        }
    }

    /// Hold to stop has a rule for the iPhone and one for the iPad (#753); the Mac keeps click and confirm.
    private var stopDevice: TakeStopStyle.Device {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad ? .iPad : .iPhone
        #else
        .mac
        #endif
    }

    @ViewBuilder private func recordButton(size: CGFloat) -> some View {
        if model.recorder.isStarting {
            // Record was pressed; the Drive's files are being made off the main thread (#914). Not tappable: a second press
            // does nothing, and a Stop from the watch cancels the start.
            Button {} label: { FinishingButtonLabel(size: size, title: "Starting…") }
                .buttonStyle(.plain)
                .disabled(true)
                .accessibilityLabel("Starting the Take")
        } else if model.recorder.isFinishing {
            // Stop was accepted; the Stems are still being written. Not tappable, so nothing starts or stops meanwhile.
            Button {} label: { FinishingButtonLabel(size: size) }
                .buttonStyle(.plain)
                .disabled(true)
                .accessibilityLabel("Finishing \(model.takeTitle)")
        } else if model.recorder.isRecording, TakeStopStyle.current(device: stopDevice) == .hold {
            // Hold to stop (#753): no dialog. A tap only shows the hint. VoiceOver's double tap asks the question (#1019).
            HoldToStopRecordButton(size: size, label: "Stop \(model.takeTitle)", stop: { Task { await model.stop() } }, askFirst: { model.confirmingStop = true }, hint: { model.showStopHint() })
        } else {
            Button {
                if model.recorder.isRecording {
                    model.confirmingStop = true
                } else {
                    model.record()
                }
            } label: {
                RecordButtonLabel(isRecording: model.recorder.isRecording, size: size)
            }
            .buttonStyle(.plain)
            .disabled(!model.recorder.isReady || model.speedTest.isRunning || model.routingFix.isWriting || model.noChannelArmed)
            .accessibilityLabel(model.recorder.isRecording ? "Stop \(model.takeTitle)" : "Record")
        }
    }

    /// Always in place, dimmed when no Take is running, so Record never shifts under the thumb.
    private func markerButton(size: CGFloat, badge: Bool = false) -> some View {
        Button {
            model.sequencer.addMarker()
        } label: {
            MarkerButtonLabel(count: model.recorder.takeMarkers.count, size: size, badge: badge)
        }
        .buttonStyle(.plain)
        .disabled(!model.recorder.isRecording)
        // Dimmed but readable while Ready: it is there, just not usable until a Take runs.
        .opacity(model.recorder.isRecording ? 1 : 0.55)
        .accessibilityLabel("Add Marker")
        .accessibilityValue(model.recorder.takeMarkers.count == 1 ? "1 Marker" : "\(model.recorder.takeMarkers.count) Markers")
        .accessibilityHint(model.recorder.isRecording ? "" : model.recorder.isFinishing ? "Not while the Take is being saved" : model.recorder.isStarting ? "Not while the Take is starting" : "Available during a Take")
        .sensoryFeedback(.success, trigger: model.recorder.takeMarkers.count) { old, new in new > old }
    }

    private func nameChannel(_ number: Int) {
        channelName = model.recorder.naming.editText(number, sources: model.linkedSources)
        namingChannel = number
    }

    private var transport: some View {
        VStack(spacing: 12) {
            // The Show's total beside the Take's time, on the same row: no height taken from the meters (#328).
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                elapsed(font: .system(size: 44, weight: .semibold))
                showTotal(font: .subheadline)
            }
            // One 44 pt row for the Show and its two lists (#240): big enough to hit, and no taller than the
            // two short lines it replaced, so the meters don't lose height.
            HStack(spacing: 4) {
                Button { showingNewShow = true } label: {
                    HStack(spacing: 4) {
                        Text(model.showSummary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Image(systemName: "chevron.down").imageScale(.small)
                    }
                    .secondaryText()
                    .tapTarget()
                }
                .buttonStyle(.plain)
                .disabled(model.takeBusy)
                .accessibilityHint("Opens the Show sheet")
                Spacer(minLength: 4)
                // Symbol over word, each its own tinted button, so "Shows" and "Names" read as two (#1035).
                linkRow(fillsWidth: false)
                    .fixedSize()
                #if DEBUG && os(iOS)
                monitorButton.padding(.leading, 12)
                #endif
            }
            .font(.subheadline)
            // Top-aligned: Marker is taller (its count sits below), so centring would drop Record.
            HStack(alignment: .top, spacing: CGFloat(TransportLayout.gap(availableWidth: Double(transportWidth), buttonSize: 88))) {
                recordButton(size: 88)
                markerButton(size: 88)
            }
            // The line is always there, so a placed Marker doesn't push anything.
            SavingToDriveLine(progress: model.recorder.finishProgress, fallback: markerPlacedText, compact: false)
                .font(.caption)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .truncationMode(.middle)
                .secondaryText()
                .id(model.recorder.takeMarkers.count)
        }
        .frame(maxWidth: .infinity)
        .background { GeometryReader { geometry in Color.clear.preference(key: TransportWidthKey.self, value: geometry.size.width) } }
        .onPreferenceChange(TransportWidthKey.self) { transportWidth = $0 }
        .animation(.easeInOut(duration: 0.15), value: model.recorder.takeMarkers.count)
    }

    #if DEBUG && os(iOS)
    /// Opens the headphone monitor experiment's sheet (#233), only while the experiment is Ready. In the Show row,
    /// so it takes no height from the meters. Debug builds only, never TestFlight (Eric, 2026-10-14): the `#if DEBUG`
    /// keeps it out of every Release build, unlike auto-gain's availability rule.
    @ViewBuilder private var monitorButton: some View {
        if MonitorExperiment.shared.isReady {
            Button { showingMonitor = true } label: { Text("Mon").tapTarget() }
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
                .accessibilityLabel("Monitor experiment")
        }
    }
    #endif

    private var markerPlacedText: String {
        // On Free a Take keeps 3 Markers (#705); a press past them places nothing, and this line says why.
        guard model.recorder.isRecording else { return " " }
        if model.stopHint.isShown { return "Hold to stop" }
        guard let last = model.recorder.takeMarkers.last else { return " " }
        if model.recorder.markerLimitReached { return "\(last.name) placed · \(Entitlement.freeMarkerLimit) per Take on Free" }
        return "\(last.name) placed"
    }

    /// Landscape transport: the Show and Take (with how long the Take has run) over Marker, then Record.
    /// Marker and Stop are kept well apart, since Marker is pressed often and Stop ends the Take.
    ///
    /// Two layouts (#1035): the full one when it fits the height under the top row, else the compact one, which gives
    /// the Show name to the header and shows the Marker count as a badge. Record is 64 pt at the bottom in both.
    private var transportColumn: some View {
        ViewThatFits(in: .vertical) {
            // Written out, in `TransportColumnLayout.allCases` order: ViewThatFits takes the first that fits.
            columnStack(.full)
            columnStack(.compact)
        }
        .frame(width: Column.width(offersGain: model.mixerGain.offersAutoGain))
    }

    private func columnStack(_ layout: TransportColumnLayout) -> some View {
        VStack(spacing: Column.spacing) {
            VStack(spacing: 0) {
                if layout.parts.contains(.showName) {
                    Button { showingNewShow = true } label: {
                        HStack(spacing: 3) {
                            Text(model.recorder.currentShow?.name ?? "No Show yet")
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Image(systemName: "chevron.down").imageScale(.small)
                        }
                        .font(.caption)
                        .secondaryText()
                        .frame(maxWidth: .infinity, minHeight: Column.rowHeight)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(model.takeBusy)
                    .accessibilityHint("Opens the Show sheet")
                }
                linkRow(fillsWidth: true)
                    .padding(.bottom, Column.linksGap)
                // One line for the Take and how long it has run.
                HStack(spacing: 6) {
                    Text(model.takeTitle)
                        .font(.title3.weight(.bold))
                        .monospacedDigit()
                    elapsed(font: .title3)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            // The spacer takes the slack, and the note only what the spacer has: it is not measured when ViewThatFits
            // picks the layout, so a note coming or going never switches the column during a Take.
            Spacer(minLength: Column.spacerMinimum)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .top) { columnNote(lines: layout == .full ? 3 : 1) }
            markerButton(size: layout.markerSize, badge: layout == .compact)
            // The hint takes the gap between Marker and Record, so nothing moves and the meters keep their height.
            SavingToDriveLine(progress: model.recorder.finishProgress, fallback: model.stopHint.isShown ? "Hold to stop" : " ", compact: true)
                .font(.caption).lineLimit(1).minimumScaleFactor(0.5).secondaryText().frame(height: Column.hintHeight)
                .accessibilityHidden(!model.stopHint.isShown && model.recorder.finishProgress?.isSavingToDrive != true)
            recordButton(size: Column.recordSize)
        }
        // Only the layout on screen appears, so the header knows whether it carries the Show name.
        .onAppear { columnLayout = layout }
    }

    /// The column's note (a Copy result, the first-run hint): up to `lines` lines if the spacer has room, then one,
    /// then nothing. It truncates before anything else in the column gives way (#645).
    @ViewBuilder private func columnNote(lines: Int) -> some View {
        if let note = nonUrgentAlert {
            ViewThatFits(in: .vertical) {
                if lines > 1 { noteButton(note, lines: lines) }
                noteButton(note, lines: 1)
                Color.clear.frame(height: 0)
            }
        }
    }

    private func noteButton(_ note: ScreenAlert, lines: Int) -> some View {
        Button {
            if let action = note.action { model.perform(action) }
        } label: {
            Text(note.action == .dismissHint ? note.text + " Tap to dismiss." : note.text)
                .font(.caption2)
                .secondaryText()
                .multilineTextAlignment(.center)
                .lineLimit(lines)
                .fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(.plain)
        // The green Copy summary swipes away here too (#698), and fades after 10 s (#758); it comes back when its text changes.
        // High priority, so a sideways drag wins over the Button's tap.
        .highPriorityGesture(DragGesture(minimumDistance: 20).onEnded { drag in
            if abs(drag.translation.width) > 60, SwipedAlerts.isSwipeable(note) { model.swipe(note) }
        })
        .accessibilityActions { if SwipedAlerts.isSwipeable(note) { Button("Dismiss") { model.swipe(note) } } }
    }

    /// Shows, Names and (when offered) Gain (#1035): each a symbol over its word in a tinted rounded button, at least
    /// 44 pt square, 8 pt apart. In the landscape column they share its width. When the words don't fit they shrink
    /// together, to 80% at most, so the row's words stay one size.
    private func linkRow(fillsWidth: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            linkRow(fillsWidth: fillsWidth, wordScale: 1)
            linkRow(fillsWidth: fillsWidth, wordScale: 0.9)
            linkRow(fillsWidth: fillsWidth, wordScale: 0.8)
        }
    }

    private func linkRow(fillsWidth: Bool, wordScale: CGFloat) -> some View {
        HStack(spacing: TransportLink.spacing) {
            ForEach(TransportLink.row(offersGain: model.mixerGain.offersAutoGain), id: \.self) { link in
                Button { linkTapped(link) } label: {
                    VStack(spacing: 2) {
                        Image(systemName: link.symbol)
                            .font(.callout)
                        Text(link.word)
                            .font(.system(size: linkWordSize * wordScale, weight: .medium))
                            .lineLimit(1)
                            .fixedSize(horizontal: !fillsWidth || wordScale > 0.8, vertical: false)
                    }
                    .padding(.horizontal, 4)
                    .frame(minWidth: TransportLink.minimumSize, maxWidth: fillsWidth ? .infinity : nil, minHeight: TransportLink.minimumSize)
                    .foregroundStyle(.tint)
                    .background(Color.accentColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
                    .contentShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .disabled(link == .shows && model.takeBusy)
                .accessibilityLabel(link.word)
                .accessibilityShowsLargeContentViewer()
            }
        }
    }

    private func linkTapped(_ link: TransportLink) {
        switch link {
        case .shows: showingShowList = true
        case .names: open(.channelNames)
        case .gain: showingAutoGain = true
        }
    }

    /// How long the running Take has gone, counting up each second. Blank (but the same height) when no
    /// Take is running, so nothing moves when it appears.
    /// "Show 1:02:33": everything recorded in the open Show, counting the running Take each second. Nothing before
    /// the Show has any audio.
    @ViewBuilder private func showTotal(font: Font, prefixed: Bool = true) -> some View {
        if let recorded = model.showRecordedSeconds {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let running = model.recorder.isRecording ? model.takeStartedAt.map { context.date.timeIntervalSince($0) } : nil
                let text = ElapsedTime.format(seconds: Int(recorded + (running ?? 0)))
                Text(prefixed ? "Show \(text)" : text)
                    .font(font.monospacedDigit())
                    .secondaryText()
                    .accessibilityLabel("Show total")
                    .accessibilityValue(text)
            }
        }
    }

    @ViewBuilder private func elapsed(font: Font) -> some View {
        if let started = model.takeStartedAt, model.recorder.isRecording {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let text = ElapsedTime.format(seconds: Int(context.date.timeIntervalSince(started)))
                Text(text)
                    .font(font.monospacedDigit())
                    .accessibilityLabel("Elapsed time")
                    .accessibilityValue(text)
                    // VoiceOver reads it when asked; it doesn't announce every second.
                    .accessibilityAddTraits(.updatesFrequently)
            }
        } else if let started = model.takeStartedAt, model.recorder.isFinishing {
            // Frozen at the time of Stop while the Take is saved.
            let text = ElapsedTime.format(seconds: Int((finishingSince ?? .now).timeIntervalSince(started)))
            Text(text)
                .font(font.monospacedDigit())
                .accessibilityLabel("Elapsed time")
                .accessibilityValue(text)
        } else {
            Text(" ").font(font)
        }
    }

    /// The most urgent alert that isn't a warning or failure (a Copy result, the first-run hint), for the column.
    private var nonUrgentAlert: ScreenAlert? {
        model.alerts.ordered.first { $0.tone == .ok || $0.tone == .info }
    }

    /// Opens the Marker list as a sheet, which never takes the record screen (and a running Take) away.
    private var markersButton: some View {
        Button { open(.markers) } label: {
            Image(systemName: "list.bullet")
                .font(.title3)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Markers")
        #if os(macOS)
        .help("Markers")
        #endif
    }

    private var gearButton: some View {
        Button { showSettings(nil) } label: {
            Image(systemName: "gearshape")
                .font(.title3)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Settings")
        #if os(macOS)
        .help("Settings (⌘,)")
        #endif
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            headerSummary(compact: false)
            Spacer(minLength: 8)
            markersButton
            gearButton
        }
    }

    /// `showNameInHeader`: the compact landscape column's Show name, "<Show> ▾ · <Show total>", in place of the
    /// audio interface line (#1035).
    private func headerSummary(compact: Bool, showNameInHeader: Bool = false) -> some View {
        HStack(alignment: .center, spacing: compact ? 8 : 12) {
            Circle()
                .fill(model.recorder.isRecording ? Color.red : model.recorder.isReady ? Color.green : Color.secondary)
                .frame(width: 12, height: 12)
            VStack(alignment: .leading, spacing: 2) {
                // The word carries the state; the dot's color is only a second cue.
                Text(model.recorder.isRecording ? "Recording" : model.recorder.isReady ? "Ready" : "Not ready")
                    .font(compact ? .subheadline.weight(.semibold) : .headline)
                if compact, showNameInHeader {
                    HStack(spacing: 4) {
                        HStack(spacing: 3) {
                            Text(model.recorder.currentShow?.name ?? "No Show yet")
                                .truncationMode(.middle)
                            Image(systemName: "chevron.down").imageScale(.small)
                        }
                        if model.showRecordedSeconds != nil { Text("·"); showTotal(font: .caption, prefixed: false) }
                    }
                    .font(.caption)
                    .secondaryText()
                    .monospacedDigit()
                    .lineLimit(1)
                } else if compact {
                    // Landscape has no room beside the Take's time, so the Show's total joins the input line (#328).
                    HStack(spacing: 4) {
                        Text(model.compactInputSummary)
                        if model.showRecordedSeconds != nil { Text("·"); showTotal(font: .caption) }
                    }
                    .font(.caption)
                    .secondaryText()
                    .monospacedDigit()
                    .lineLimit(1)
                } else {
                    Text(model.inputSummary)
                        .font(.subheadline)
                        .secondaryText()
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
        }
    }
}

extension StatusChip.Kind {
    var settingsSection: SettingsSection {
        switch self {
        case .device: .recording
        case .drive: .storage
        case .mixer: .mixer
        }
    }
}

/// The Audio interfaces this device offers: Core Audio on the Mac, the audio session on iOS, and the Demo signal.
struct AppInputDevices: InputDeviceSource {
    func devices() -> [DeviceChoice] { RecordScreenModel.availableDevices() }

    #if os(iOS)
    func currentRouteDevice(sampleRate: Int?) throws -> any AudioIODevice {
        #if DEBUG
        // The monitor experiment (#233) opens it with the plan chosen at get-ready, so no category change mid-Take.
        try MonitorExperiment.shared.openForRouteMove(sampleRate: sampleRate)
        #else
        // The plan chosen at get-ready (#1486), so no category change mid-Take.
        try SessionAudioDevice.current(sampleRate: sampleRate, plan: RecordingSessionChoice.shared.readyPlan)
        #endif
    }
    #endif
}

#if os(iOS)
/// "Let other apps play while recording" (#1486): which audio session a get-ready opens. Off, not Pro, or not offered in
/// this build, it is the record-only session of before #1486; with the Debug monitor experiment (#233) on, that wins.
@MainActor
@Observable
final class RecordingSessionChoice {
    static let shared = RecordingSessionChoice()
    private static let settingKey = "letOtherAppsPlay1486"

    /// The setting, off by default. Changed only between Takes (Settings locks it during one); the next get-ready uses it.
    var letOthersPlay: Bool = UserDefaults.standard.bool(forKey: RecordingSessionChoice.settingKey) {
        didSet { UserDefaults.standard.set(letOthersPlay, forKey: Self.settingKey) }
    }

    /// Whether the plan allows it now (`Licensing.Feature.otherAppsPlay`); set by `RecordScreenModel`.
    @ObservationIgnored var isPro: () -> Bool = { false }
    /// Whether a Take is recording; set by `RecordScreenModel`.
    @ObservationIgnored var isRecording: () -> Bool = { false }

    /// The session the last get-ready between Takes chose. A mid-Take route move or media-services reset opens its input
    /// with the same one, so the session's category never changes during a Take, even if the plan changes (a Trial ending).
    @ObservationIgnored private var readyKind: RecordingSessionKind = .standard
    var readyPlan: AudioSessionPlan { Self.plan(readyKind) }

    private init() {}

    /// The Debug headphone monitor experiment (#233); never on in Release.
    private var monitorExperiment: Bool {
        #if DEBUG
        MonitorExperiment.shared.isEnabled
        #else
        false
        #endif
    }

    /// The session the next get-ready between Takes opens.
    var kind: RecordingSessionKind {
        RecordingSessionKind.choose(
            isPro: isPro(), isAvailable: SharedRecordingAvailability.isAvailableInThisBuild,
            letOthersPlay: letOthersPlay, monitorExperiment: monitorExperiment)
    }

    /// The plan for a get-ready, kept for the Take that follows; during a Take, the Take's own.
    func planForGetReady() -> AudioSessionPlan {
        readyKind = RecordingSessionKind.forGetReady(
            isRecording: isRecording(), kept: readyKind, isPro: isPro(),
            isAvailable: SharedRecordingAvailability.isAvailableInThisBuild, letOthersPlay: letOthersPlay,
            monitorExperiment: monitorExperiment)
        return readyPlan
    }

    static func plan(_ kind: RecordingSessionKind) -> AudioSessionPlan {
        switch kind {
        case .standard: .recording
        // Play and record with mixWithOthers, no output of our own, no Bluetooth input, the chosen input asked for (ShowKit 0.9.6).
        case .shared: .sharedRecording
        case .monitor: .monitorExperiment
        }
    }
}
#endif

@MainActor
@Observable
final class RecordScreenModel {
    /// Each Take goes to the Device and, when the Drive folder is connected at record time, the Drive.
    let recorder: Recorder
    /// Gets the chosen Audio interface ready and starts and stops Takes on the recorder.
    let sequencer: TakeSequencer
    /// The Drive folder and Device free space, kept current here so the status strip, Settings and the
    /// recorder share one state whether or not Settings is open.
    let drive: DriveFolderModel
    /// The Drive speed test (#807, Debug only); while it runs Record is locked.
    let speedTest = DriveSpeedTestModel()
    /// Plays a finished Take from the Show detail (#1257), only while the recorder is stood down.
    let player = TakePlayer()
    @ObservationIgnored private let saveTask = SaveBackgroundTask()
    /// The Mixer Link as the app uses it (#556).
    let mixer: MixerSession
    /// Usage events from Takes (ADR 0007, #1026), sent through `AppTelemetry`.
    @ObservationIgnored private let takeTelemetry = TakeTelemetry(send: { AppTelemetry.shared.send($0) })
    /// The Mixer's address, remembered between launches by the Mixer session (#556).
    var mixerAddress: String {
        get { mixer.address }
        set { mixer.address = newValue }
    }
    /// Whether the system denied microphone access (shows a button that opens the system settings).
    private(set) var micDenied = false
    /// When the running Take started, for the elapsed time.
    var takeStartedAt: Date? { sequencer.takeStartedAt }
    /// A Take is running, or its Stems are still being written (#652): the Show can't change and no Take can start. So
    /// too while the Mixer's USB routing is being set up (#1400).
    var takeBusy: Bool {
        recorder.isRecording || recorder.isStarting || startRequested || recorder.isFinishing || speedTest.isRunning || routingFix.isWriting
    }
    /// The speed test starts only when nothing else is using the Drive: no Take, no Repair.
    var speedTestMayStart: Bool { !takeBusy && !recorder.isRepairing }
    #if os(iOS)
    /// The running Take in the Dynamic Island and on the Lock Screen.
    @ObservationIgnored private let liveActivity = TakeLiveActivity()
    /// The Apple Watch remote (#100).
    @ObservationIgnored private var watchLink: WatchLink?
    #endif
    /// Landscape: the transport column on the leading edge instead of the trailing one (left-handed).
    var transportLeading: Bool = UserDefaults.standard.bool(forKey: RecordScreenModel.transportLeadingKey)
    private static let transportLeadingKey = "transportLeading"
    /// The Pre-roll length in seconds (0 is Off), read when record is pressed. See `PreRollSetting`.
    var preRollSeconds: Double = PreRollSetting.load()
    /// The Record to choice (#805) as stored, for the picker. The recorder's `recordTo`, read at the record press, is set from it.
    var recordTo: RecordTo = RecordToSetting.load()
    /// Dark, Sunlight or System (the device's).
    var appearance: AppearanceMode = AppearanceMode.load()
    /// Battery and heat, shown as chips on the status strip.
    let power = PowerMonitor()
    /// Pro, the Trial and the Free channel choice (ADR 0004).
    let pro: ProStore
    /// When the app offers Pro (#62); what was offered is kept on the device.
    @ObservationIgnored private var proOffers = ProOffers()
    /// The plan on usage events and crash tags (ADR 0007), sent again when the Trial's end passes on the clock (#1413).
    @ObservationIgnored private let tierTelemetry: TierTelemetry
    /// When to ask for an App Store rating (after clean Takes, never during one), kept on the device.
    @ObservationIgnored private var ratingPrompt = RatingPromptPolicy.load()
    /// The paywall to show, when one is due. Never during a Take.
    var paywall: PaywallRequest?
    /// The Templates on this device (#33).
    var templates = TemplateStore()
    private(set) var setupHintDismissed = UserDefaults.standard.bool(forKey: RecordScreenModel.hintKey)
    private static let hintKey = "setupHintDismissed"
    var devices: [DeviceChoice] {
        get { sequencer.devices }
        set { sequencer.devices = newValue }
    }
    var selectedDeviceID: String? {
        get { sequencer.selectedDeviceID }
        set { sequencer.selectedDeviceID = newValue }
    }
    /// Whether the "Stop Take N?" question is showing. In the model so the Take menu can ask it too.
    var confirmingStop = false
    /// The "Hold to stop" hint after a tap on the hold button (#753).
    private(set) var stopHint = StopHint()
    private var stopHintTask: Task<Void, Never>?
    /// The level meters, in their own model: they change 30 times a second, and only the meter grid reads them.
    let meterModel = MeterModel()
    private(set) var getReadyError: String? {
        get { sequencer.getReadyError }
        set { sequencer.getReadyError = newValue }
    }
    var recordError: String? { sequencer.recordError }
    /// The device as it was when last Ready, to tell a format change from a new device.
    private var readyDevice: InputDeviceInfo? {
        get { sequencer.readyDevice }
        set { sequencer.readyDevice = newValue }
    }
    /// The Ready USB audio device as the fixed token take_started sends (ShowKit#97), nil when nothing is Ready. The name
    /// goes through ShowKit's allowlist here and is never kept or sent: a renamed device is `.other`.
    var readyAudioDevice: TelemetryAudioDevice? {
        guard recorder.isReady else { return nil }
        return readyDevice.map { TelemetryAudioDevice(audioInterfaceName: $0.name) }
    }
    /// The Ready interface's mixer family: X Air or X32, or nil for anything else (#365).
    var readyFamily: MixerFamily? { readyDevice.flatMap { MixerFamily(audioInterfaceName: $0.name) } }
    /// The Ready family for packs and the license only (#705): `readyFamily`, except that in review and TestFlight builds
    /// (`DemoMixerFamilyAvailability`) the 18-channel Demo signal counts as an X Air and the 32-channel one as an X32, so
    /// App Review can reach those packs.
    var licenseFamily: MixerFamily? {
        readyDevice.flatMap {
            MixerFamily.ready(interfaceName: $0.name, demoChannelCount: DemoAudioDevice.channelCount(forID: $0.id), demoCounts: DemoMixerFamilyAvailability.isAvailableInThisBuild)
        }
    }
    /// The Ready family for Mixer Link: `readyFamily`, except that in Debug builds (`DemoMixerLinkAvailability`, #417)
    /// the 18-channel Demo signal links as an X Air and the 32-channel one as an X32, so the Mixer Link test bench
    /// (tools/mixer-sim) can be tried with no mixer plugged in.
    var mixerLinkFamily: MixerFamily? {
        readyDevice.flatMap {
            MixerFamily.ready(interfaceName: $0.name, demoChannelCount: DemoAudioDevice.channelCount(forID: $0.id), demoCounts: DemoMixerLinkAvailability.isAvailableInThisBuild)
        }
    }

    /// Mixer Link is offered only while an X Air or X32 is the Ready input (#365). Any other input (a built-in mic,
    /// the Demo signal, an EVO 4, a DJM) has no Mixer Link: Settings hides it, the strip has no Mixer chip and the
    /// Soundcheck skips it. A remembered Mixer stays saved and links again when an X Air or X32 is Ready. Debug builds
    /// are the exception: there the Demo signal links as an X Air or X32 (`mixerLinkFamily`, #417).
    var offersMixerLink: Bool { mixer.isOffered }

    /// The Mixer's Sources while Mixer Link is offered; none otherwise, so another input's Stems never get the
    /// Mixer's names.
    var linkedSources: [Source] { mixer.sources }

    /// Gain on the Mixer (#554): auto-gain's state (#155), kept here, not in the sheet, so Undo survives closing it,
    /// locked during a Take; and clip protection (#448), only during a Take, only when switched on.
    let mixerGain = MixerGain()
    /// What auto-gain measures from (#554): every meter tick's windows, so it measures in audio time.
    let levelFeed = LevelFeed()
    /// Clip protection's switch in Settings (Debug and TestFlight builds), read when each Take starts. Off by default.
    var clipProtectionOn: Bool = ClipProtectionSetting.isOn() {
        didSet {
            ClipProtectionSetting.save(clipProtectionOn)
            if !clipProtectionOn { mixerGain.switchedOff() }
        }
    }

    /// Clip protection on the linked Mixer, at the rate the input runs at, logging each move in the Take with a
    /// Marker (#450), through `queue`, the one Mixer gain gives auto-gain too. Nil when the Mixer can't set gain.
    private func makeClipProtection(queue: MixerQueue) -> ClipProtection? {
        guard mixer.gainControl != nil, let rate = recorder.sampleRate else { return nil }
        // The gain control at each move, only while Mixer Link is offered and on the Mixer the Take started on
        // (#554, as #508): a new input mid-Take means nothing is written to the old Mixer (#589).
        return ClipProtection(currentControl: { [weak self] in self?.mixer.gainControl }, mixer: { [weak self] in self?.linkedMixer },
                              sampleRate: Double(rate), queue: queue, log: { [weak self] change in self?.recorder.logGainChange(change) })
    }

    /// The one listener to the sequencer's events (an AsyncStream takes one, and ending it ends the stream), for the
    /// model's whole life. Whatever follows Takes is told from here.
    private func followTakes() {
        let events = sequencer.events
        Task { [weak self] in
            for await event in events {
                self?.mixerGain.handle(event)
                #if DEBUG && os(iOS)
                if case .stoodDown = event { MonitorExperiment.shared.stoodDown() }
                // An interruption's restart reuses the input without `didGetReady`; the output unit iOS stopped needs a restart.
                if case .inputRestarted = event { MonitorExperiment.shared.inputRestarted() }
                #endif
                // Standing down hides the Mixer Link at once, whatever the screen does (#556); a second get-ready that got there first wins.
                if case .stoodDown = event {
                    Task { guard let self, !self.recorder.isReady else { return }; await self.mixer.ready(interfaceName: nil, usbChannelCount: 0) }
                }
                // Whoever started or ended the Take: Stop, the watch, or the recorder itself (#551).
                guard let self else { return }
                // Record always wins (#1257): the recorder getting Ready or a Take starting, from anywhere (the record
                // button, the watch, the Live Activity, a Mixer trigger), stops playback.
                switch event {
                case .ready: self.player.stop(reason: "the recorder got Ready")
                case .takeStarted: self.player.stop(reason: "a Take started")
                default: break
                }
                // Crash reports and usage (ADR 0007): take_started and take_stopped, off the audio path.
                self.takeTelemetry.handle(event, context: TakeContext(
                    recorder: self.recorder, mixerFamily: self.mixer.family.map { String(describing: $0) },
                    audioDevice: self.readyAudioDevice))
                // The App Store rating prompt counts clean Takes here; it asks later, when the screen is idle.
                if case .takeEnded(let end) = event { self.countForRating(end) }
                let followUp = TakeFollowUp(event)
                if followUp.contains(.liveActivity) { followLiveActivity() }
                if followUp.contains(.proOffer) { offerProAfterTake() }
            }
        }
    }

    /// A new auto-gain session on the linked Mixer, measuring with the record screen's own meters. Every gain change it
    /// makes or undoes is logged in the Show (#450).
    /// The linked Mixer as auto-gain tells Mixers apart, "FOH · XR18": its network name and model, so two desks both
    /// named FOH aren't one. Nil while the Mixer Link is down or isn't offered.
    var linkedMixer: String? {
        mixer.identity.map { "\($0.networkName) · \($0.model)" }
    }

    func makeAutoGainSession(queue: MixerQueue) -> AutoGainSession? {
        guard mixer.gainControl != nil else { return nil }
        // The Mixer Link's gain control at each step, so a reconnect's new driver is used, Undo included (#508).
        return AutoGainSession(currentControl: { [weak self] in self?.mixer.gainControl },
                               mixer: { [weak self] in self?.linkedMixer }, measure: { [weak self] usb in await self?.levelFeed.measure(usbChannel: usb) },
                               queue: queue, log: { [weak self] change in self?.recorder.logGainChange(change) })
    }

    /// "Kick", or "USB 03" when the channel has no name.
    func channelLabel(_ usbChannel: Int) -> String {
        recorder.naming.displayName(usbChannel, sources: linkedSources)
    }
    /// The Take's Copies (#550), refreshed about once a second.
    private var takeCopies = TakeCopies.none
    /// The Copies as last refreshed; when a Take has started or stopped since, the Recorder's own straight away.
    var copies: TakeCopies { takeCopies.current(isRecording: recorder.isRecording, recorder.copies) }

    /// How each Copy of the last Take stands, shown once recording has stopped.
    var copySummary: (text: String, isProblem: Bool)? { screen.copySummary(snapshot) }

    /// Tells VoiceOver about a new alert, clip or Dropout, once, when it happens (#249). Checked about once a second.
    private func announceChanges() {
        for text in screen.announcements(snapshot) {
            AccessibilityNotification.Announcement(text).post()
        }
    }

    /// Refreshes the Copy statuses, and says why a Take the recorder ended on its own stopped.
    /// The Recorder checks its Destinations itself while recording.
    /// Everything recorded in the open Show before the running Take, from its files; nil when there is no Show or it
    /// has no audio yet. Read only when the Show or its Take count changes, not every second (#328).
    private(set) var showRecordedSeconds: Double?
    @ObservationIgnored private var showRecordedKey: String?
    /// Counts the looks started, so only the newest one's result is shown.
    @ObservationIgnored private var showRecordedLook = 0

    private func refreshShowTotal() {
        let show = recorder.currentShow
        // The Drive's coming and going is in the key: a relaunch before the SSD mounts re-reads the total once it does (#625).
        let driveAvailable = if case .available = drive.status { true } else { false }
        // Not while the Take is being saved: its Stems aren't final, and the key would be stale at the publish.
        guard !recorder.isFinishing else { return }
        let key = show.map { "\($0.folder.path)|\($0.takeCount)|\(recorder.isRecording)|\(driveAvailable)" }
        guard key != showRecordedKey else { return }
        showRecordedKey = key
        guard let show else {
            showRecordedLook += 1
            showRecordedSeconds = nil
            return
        }
        // A running Take's own files are already on disk; leave it out, the screen adds its live time. Read off the main
        // thread (#673): a Drive that hung after Stop can't block the screen. The total shows when it arrives, unless a newer
        // look replaced this one meanwhile.
        let recording = recorder.isRecording
        showRecordedLook += 1
        let look = showRecordedLook
        Task { [weak self] in
            guard let self else { return }
            let seconds = await recorder.showRecordedSecondsOffMain(leavingOut: recording ? show.takeCount : nil)
            guard showRecordedLook == look else { return }
            showRecordedSeconds = seconds.flatMap { $0 > 0 || recording ? $0 : nil }
        }
    }

    private func refreshDestinations() {
        refreshShowTotal()
        takeCopies = recorder.copies
        screen.update(snapshot, at: Date())
        followLiveActivity()
        // A save the recorder began itself (out of space, no Destination) gets the same time (#818).
        saveTask.follow(isFinishing: recorder.isFinishing)
    }

    /// Starts, updates or ends the Live Activity to match the running Take. The sequencer's events call it at each start,
    /// Marker and end (#551); the per-second refresh keeps its problems current.
    func followLiveActivity() {
        #if os(iOS)
        // Through the save too (#652): the sequencer clears the start time when the Take is published, which ends it.
        let take = recorder.isRecording || recorder.isFinishing ? takeStartedAt.flatMap { started in
            recorder.currentShow.map {
                TakeActivityContent(showName: $0.name, takeTitle: takeTitle, startedAt: started,
                                    markerCount: recorder.takeMarkers.count, problems: liveActivityProblems,
                                    showsMarkerButton: MarkerButtonAvailability.isAvailableInThisBuild && !recorder.isFinishing,
                                    markerLimitReached: recorder.markerLimitReached,
                                    markerLimit: Entitlement.freeMarkerLimit)
            }
        } : nil
        liveActivity.follow(take)
        #endif
    }

    /// Just the Ready device's name, for the one-line landscape header.
    var compactInputSummary: String { screen.compactInputSummary(snapshot) }

    /// The Ready device's name and channel count, for the header.
    var inputSummary: String { screen.inputSummary(snapshot) }

    /// Why Record is dimmed, when it is, and what to offer.
    var recordBlock: RecordAvailability.Block? { screen.recordBlock(snapshot) }

    /// The status strip: Device and Drive time left, and the Mixer Link.
    var chips: [StatusChip] { screen.chips(snapshot) }

    /// What the record screen remembers between seconds, and the alerts it works out from `snapshot` (#552).
    private(set) var screen = RecordScreenState()

    /// Everything the record screen has to say, most urgent first, but the warnings and green summaries swiped away (#644, #698); it shows one
    /// and counts the rest.
    var alerts: AlertQueue { screen.alerts(snapshot) }

    func swipe(_ alert: ScreenAlert) { screen.swipe(alert) }

    /// Watches the meter windows for a Take that records nothing but silence (#778).
    @ObservationIgnored private var noSignalDetector = NoSignalDetector()
    private(set) var noSignalSilent = false

    /// The facts the alerts are worked out from, read off the Recorder, the sequencer, the Drive, the Mixer Link and power.
    var snapshot: RecordScreenSnapshot {
        var s = RecordScreenSnapshot()
        s.isReady = recorder.isReady
        s.isRecording = recorder.isRecording
        s.takeBusy = takeBusy
        s.isRepairing = recorder.isRepairing
        s.micDenied = micDenied
        s.getReadyError = getReadyError
        s.stoodDownForIdle = stoodDownForIdle
        s.hasInputs = !devices.isEmpty
        s.recordError = recordError
        s.usbChannelShortfall = usbChannelShortfall?.message
        s.interruptionNotice = interruptions.notice
        s.isInputStopped = interruptions.isInputStopped
        s.noSignalSilent = noSignalSilent
        s.copies = copies
        s.recorderCopies = recorder.copies
        s.dropoutCount = recorder.dropoutCount
        s.driveNotice = recorder.driveNotice
        s.driveCopyAllowed = recorder.driveCopyAllowed
        s.deviceWord = ThisHardware.word
        s.takeNumber = takeNumber
        s.routingChanges = recorder.routingChanges
        s.routingNotice = recorder.routingNotice
        s.movesDriveOnlyTakes = recorder.movesDriveOnlyTakes
        s.moveReport = recorder.moveReport
        s.power = power.status
        s.setupHintDismissed = setupHintDismissed
        s.driveChosen = drive.status != .notChosen
        s.hasMixerAddress = !mixerAddress.isEmpty
        s.offersMixerLink = offersMixerLink
        s.soundcheckOffered = soundcheckOffered
        s.usbChannelCount = recorder.usbChannelCount
        s.recordedChannelCount = recordedChannelCount
        s.deviceAvailableBytes = drive.deviceAvailableBytes
        s.driveSharesDeviceVolume = drive.sharesDeviceVolume
        s.driveStatus = drive.status
        s.mixerState = mixer.state
        s.mixerDown = if case .down = mixer.status { true } else { false }
        s.sampleRate = recorder.sampleRate ?? 48_000
        s.recordTo = recorder.recordTo
        s.driveAllowed = pro.licensing().canUse(.drive)
        s.readyDeviceName = readyDevice?.name
        s.showName = recorder.currentShow?.name
        s.takeStartedAt = takeStartedAt
        s.markerCount = recorder.takeMarkers.count
        s.clippedChannels = recorder.clippedChannels
        return s
    }

    /// Whether the Soundcheck has been offered (opened once from the banner or Settings).
    var soundcheckOffered = UserDefaults.standard.bool(forKey: RecordScreenModel.soundcheckOfferedKey) {
        didSet { UserDefaults.standard.set(soundcheckOffered, forKey: Self.soundcheckOfferedKey) }
    }
    private static let soundcheckOfferedKey = "soundcheckOffered"
    /// The Soundcheck sheet over the record screen.
    var showingSoundcheck = false
    /// What the latest move to the Drive did, Take by Take (#630).
    var showingMoves = false

    /// Runs the Soundcheck with what the Mixer Link and the Drive know right now. Where the routing check is on (#1400),
    /// it reads the Mixer's USB routing after the test Take and hands the check to `routing`.
    func runSoundcheck(progress: (Soundcheck.Step.Kind) -> Void, result: (Soundcheck.Step) -> Void,
                       routing: (RoutingCheck.Outcome) -> Void = { _ in }) async -> [Soundcheck.Step] {
        await Soundcheck.run(
            sequencer: sequencer, mixer: mixer.state, sources: linkedSources,
            expectedUSBChannels: mixer.capabilities?.usbChannelCount, driveChosen: drive.status != .notChosen,
            allowance: currentAllowance(), lastTwo: routingLastTwo, progress: progress, result: result,
            mixerName: { [weak self] in self?.linkedMixer },
            readRouting: offersRoutingCheck ? { [weak self] in await self?.readUSBRouting() ?? (.notOffered, nil) } : nil, routing: routing)
    }

    // MARK: Routing check (#1400)

    /// The routing check replaces the Soundcheck's USB Channels step, only where `RoutingCheckAvailability` is on.
    var offersRoutingCheck: Bool { RoutingCheckAvailability.isAvailableInThisBuild }

    /// What reads and writes the linked Mixer's USB routing: the Mixer Link's gain control, which for an X Air or X32 is
    /// the connected driver itself (ShowKit's `MixerDriver where Self: GainControl` returns `self`, and
    /// `DetectingMixerDriver` hands over the driver it chose). So it is offered exactly when gain is: the linked Mixer
    /// is the Ready family and taken as the one plugged in by USB (#1018), never a stale Link's or another desk's. Nil
    /// for the WING and every other Mixer. A named ShowKit accessor would say this outright (a follow-up).
    var usbRoutingControl: (any USBRoutingControl)? { mixer.gainControl as? any USBRoutingControl }

    /// The linked Mixer's USB routing as the routing check reads it, with the connection it was read on. Never during a Take.
    func readUSBRouting() async -> (reading: RoutingCheck.Reading, connection: MixerConnection?) {
        guard !recorder.isRecording else { return (.unreadable("A Take is running. Stop it first."), nil) }
        // No control: still deciding, or several Mixers of this kind and none picked as the USB one (#1018), is its own
        // reading, never "can't read this Mixer".
        guard let control = usbRoutingControl else { return (RoutingCheck.readingWithoutControl(usbMixerUnsure: mixer.usbMixerUnsure, state: mixer.state), nil) }
        do throws(MixerLinkProblem) {
            let (routing, connection) = try await control.readUSBRouting()
            return (.routing(routing), connection)
        } catch {
            return (.unreadable(MixerLinkWording.text(for: error)), nil)
        }
    }

    /// The routing check read again: opened on its own (from auto-gain's "Check the Mixer's USB routing"), with no test
    /// Take and so no signal; or after "Set it up for recording" or Undo, keeping the signal the Soundcheck's Take had.
    func routingCheckNow(keepingSignalOf earlier: RoutingCheck.Outcome? = nil) async -> RoutingCheck.Outcome {
        let (reading, connection) = await RoutingCheck.read({ await readUSBRouting() }, mixerName: { linkedMixer })
        let names = RoutingCheck.names(from: linkedSources)
        let rows = earlier?.signalRows ?? []
        let withSignal = rows.contains { $0.hadSignal != nil } ? Set(rows.filter { $0.hadSignal == true }.map(\.usbChannel)) : nil
        return RoutingCheck.Outcome(
            reading: reading,
            report: RoutingCheck.check(reading, lastTwo: routingLastTwo, names: names, localInputs: RoutingCheck.localInputs(of: mixer.state),
                                       withSignal: withSignal),
            signalRows: RoutingCheck.signalRows(usbChannelCount: recorder.usbChannelCount, names: names, withSignal: withSignal),
            connection: connection)
    }

    /// "Set it up for recording" and its Undo (#1400), kept here so closing the routing check loses nothing.
    let routingFix = RoutingFix()

    /// What the standard routing puts on the X Air's USB 17-18 (#1400): the inputs (aux in L/R, the default) or the main
    /// mix, kept between launches. The X32 offers only the inputs on 31-32 for now (#1406).
    var routingLastTwo: LastTwoUSBChannels = LastTwoUSBChannelsSetting.load() {
        didSet { LastTwoUSBChannelsSetting.save(routingLastTwo) }
    }

    /// The Ready Mixer's recording guide on showrecorder.app, or the guides page.
    var routingGuideURL: URL { RoutingCheck.guideURL(slug: RoutingCheck.guideSlug(for: mixerLinkFamily, model: RoutingCheck.model(of: mixer.state))) }

    func perform(_ action: ScreenAlert.Action) {
        switch action {
        case .openSystemSettings: openSystemSettings()
        case .dismissHint:
            setupHintDismissed = true
            UserDefaults.standard.set(true, forKey: Self.hintKey)
        case .getReady:
            // Get ready only: never starts a Take.
            sequencer.getReadyAgain()
        case .soundcheck:
            showingSoundcheck = true
        case .dismissRoutingChange:
            screen.dismissRoutingChange(snapshot)
        case .showMoves:
            showingMoves = true
        case .checkDrive:
            // Look again now, and say so if it's still not there. Off the main actor: this can come mid-Take (#814).
            Task { [self] in
                await drive.refreshInBackground(whileBusy: false)
                await recorder.checkDestinations()
                refreshDestinations()
                screen.checkedDrive(copies: takeCopies)
            }
        }
    }

    private func openSystemSettings() {
        #if os(iOS)
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        #else
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") { NSWorkspace.shared.open(url) }
        #endif
    }

    /// During a Take the status strip can only retry: look for the Drive again, or reconnect the Mixer.
    func retryDuringTake(_ kind: StatusChip.Kind) {
        switch kind {
        case .device: break
        case .drive:
            Task { [self] in
                await drive.refreshInBackground(whileBusy: false)
                await recorder.checkDestinations()
            }
        case .mixer:
            Task { await mixer.retry() }
        }
    }

    func connectMixer() {
        Task { await mixer.connect() }
    }

    /// A Mixer tapped in Find Mixers, which listed `found`: picked as the one plugged in by USB when Find Mixers asked
    /// for it (#1018).
    func chooseMixer(_ choice: FoundMixer, among found: [FoundMixer]) {
        Task { await mixer.choose(choice, among: found) }
    }

    /// What to do about audio interruptions, and the banner they leave. The `TakeSequencer` keeps it.
    var interruptions: InterruptionPolicy { sequencer.interruptions }

    /// - Parameters:
    ///   - pro: what is owned; a test passes a store that knows its purchases and never asks the App Store.
    ///   - drive: the Drive folder; a test passes one whose reads it can count.
    init(pro: ProStore = ProStore(), drive: DriveFolderModel = DriveFolderModel()) {
        let store = drive.store
        self.drive = drive
        let recorder = Recorder(driveFolder: {
            store.beginAccess()
        }, driveProblem: {
            store.problemDescription()
        }, preRollSeconds: PreRollSetting.load(), stereoPairAvailable: { StereoPairAvailability.isAvailableInThisBuild },
        // A Drive folder on the Device's own volume counts both Copies against its free space (#992), where the rule offers it.
        // Only local-only storage ("On My iPad"): an iCloud Drive or File Provider folder counts alone, as before.
        volume: { SharedVolumeAvailability.isAvailableInThisBuild ? VolumeID.ofLocalOnly($0) : nil },
        // Before the first Take of a launch (the cut-off Take's recovery runs inside init), a Free Show gets no extras it
        // didn't have (#1414): the same question Delete asks. Pro not offered, or not known yet, allows them.
        extrasAllowed: { pro.licensing().canUse(.showExtras) })
        self.recorder = recorder
        self.pro = pro
        // The screenshot build Gets ready only demo inputs, never a microphone or USB interface (#374).
        let inputs: any InputDeviceSource = DemoOnlyInputSource.isScreenshotBuild() ? DemoOnlyInputSource(AppInputDevices()) : AppInputDevices()
        sequencer = TakeSequencer(recorder: recorder, devices: inputs, capsAt48k: { !pro.licensing().canUse(.rateAbove48k) })
        tierTelemetry = TierTelemetry(licensing: { pro.licensing(now: $0) }, send: { AppTelemetry.setTier($0) })
        // Checking the linked Mixer is the USB one (#1018): Debug and TestFlight only.
        // Every network (ShowKit 0.8.0, #92): Debug and TestFlight only, read on each search since StoreKit answers after
        // launch. With the rule off, `MixerSearch` searches the one network, unbound, as the one-network init did.
        // The one network comes from `ScanRange.currentNetwork()`, deprecated in ShowKit 0.8.0 with no other one-network call.
        mixer = MixerSearch.session(everyNetwork: { MultiNetworkScanAvailability.isAvailableInThisBuild },
                                    checksUSBMixer: { USBMixerCheckAvailability.isAvailableInThisBuild })
        // Failures the recorder catches on purpose (a Drive write, Repair) go to crash reports (ADR 0007, #1026).
        recorder.reportFailure = { AppTelemetry.report($0, outOfSpace: $1) }
        // Show created and deleted (ADR 0007, #1026): the recorder decides when, the app only sends.
        recorder.sendEvent = { AppTelemetry.shared.send($0) }
        // Mixer Link connected (ADR 0007, #1026): the session decides when, once per connection.
        mixer.sendEvent = { AppTelemetry.shared.send($0) }
        sequencer.sampleRateChoice = {
            #if os(macOS)
            SampleRateSetting.load(platformDefault: nil)
            #else
            SampleRateSetting.load(platformDefault: 48_000)
            #endif
        }()
        sequencer.log = { line in Self.sessionLog.notice("\(line, privacy: .public)") }
        mixerGain.makeSession = { [weak self] queue in self?.makeAutoGainSession(queue: queue) }
        mixerGain.isRecording = { [weak self] in self?.recorder.isRecording ?? false }
        mixerGain.mixer = mixer
        mixerGain.mixerName = { [weak self] in self?.linkedMixer }
        mixerGain.makeProtection = { [weak self] queue in self?.makeClipProtection(queue: queue) }
        mixerGain.takeAllowance = { [weak self] in self?.recorder.takeAllowance }
        mixerGain.allowsAutoGain = { [weak self] in self?.pro.licensing().canUse(.autoGain) ?? true }
        #if os(iOS)
        RecordingSessionChoice.shared.isPro = { pro.licensing().canUse(.otherAppsPlay) }
        RecordingSessionChoice.shared.isRecording = { recorder.isRecording }
        #endif
        // "Set it up for recording" (#1400): through the same control the routing check reads with, never during a Take.
        routingFix.isRecording = { [weak self] in
            guard let self else { return false }
            return RoutingFix.takeUnderWay(isRecording: recorder.isRecording, isStarting: recorder.isStarting, startRequested: startRequested)
        }
        routingFix.read = { [weak self] in
            guard let control = self?.usbRoutingControl else { throw MixerLinkProblem.other("The Mixer can't be reached right now.") }
            return try await control.readUSBRouting()
        }
        routingFix.write = { [weak self] routing, connection in
            guard let self, let control = usbRoutingControl else {
                throw RoutingFix.NotWritten(reason: MixerLinkProblem.other("The Mixer can't be reached right now."))
            }
            // ShowKit refuses another family's routing too, but its error doesn't say that nothing was written.
            switch (routing, mixer.family) {
            case (.xAir, .xAir), (.x32, .x32): break
            case (.xAir, _): throw RoutingFix.NotWritten(reason: MixerLinkProblem.other("An X Air routing can't be written to an X32."))
            case (.x32, _): throw RoutingFix.NotWritten(reason: MixerLinkProblem.other("An X32 routing can't be written to an X Air."))
            }
            return try await control.setUSBRouting(routing, on: connection)
        }
        routingFix.describe = { error in
            if case .other(let text)? = error as? MixerLinkProblem { return text }
            return (error as? MixerLinkProblem).map { MixerLinkWording.text(for: $0) } ?? error.localizedDescription
        }
        pro.readyFamily = { [weak self] in self?.licenseFamily }
        followTakes()
        sequencer.didGetReady = { [unowned self] device in
            #if DEBUG && os(iOS)
            MonitorExperiment.shared.ready(device)
            #endif
            if let device {
                noteOfferedChannels(of: device)
                #if os(iOS)
                // The route's name and channels are only known once the session is active.
                devices = Self.availableDevices()
                if !devices.contains(where: { $0.id == selectedDeviceID }) { selectCurrentRouteInput() }
                #endif
            }
            meterModel.reset(channelCount: recorder.usbChannelCount)
            // The Mixer session hears of each Ready input from the model, at launch and after, even with the screen
            // locked (#556): it re-reads the Sources for a new USB Channel count and links a remembered Mixer when an
            // X Air or X32 is Ready (#365).
            let family = device == nil ? nil : mixerLinkFamily, count = device == nil ? 0 : recorder.usbChannelCount
            Task { await mixer.ready(family: family, usbChannelCount: count) }
        }
        #if os(iOS)
        watchLink = WatchLink(status: { [unowned self] in watchStatus }, actions: watchActions)
        watchLink?.start()
        // The Live Activity's Marker button (#684): the same path as the watch's Marker. Past the Free limit it places
        // nothing, and the button says why.
        MarkerDesk.shared.place = { [weak self] in
            guard let self, recorder.isRecording, !recorder.markerLimitReached else { return false }
            let before = recorder.takeMarkers.count
            sequencer.addMarker()
            return recorder.takeMarkers.count > before
        }
        #endif
        // `-demoSignal` starts on the 18-channel demo signal, for screenshots and layout checks.
        if launchFlag("-demoSignal"), devices.contains(where: { $0.id == "demo" }) { selectedDeviceID = "demo" }
        if launchFlag("-demoStems"), devices.contains(where: { $0.id == "demo-stems" }) { selectedDeviceID = "demo-stems" }
    }

    /// "2026-10-06 Show · Take 02", or a hint before the first Take.
    var showSummary: String { screen.showSummary(snapshot) }

    /// The running (or last) Take's number in the Show.
    private var takeNumber: Int { recorder.currentShow?.takeCount ?? 0 }

    var takeTitle: String { screen.takeTitle(snapshot) }

    func record() {
        guard !speedTest.isRunning, !recorder.isStarting, !recorder.isRecording, !startRequested, !noChannelArmed else { return }
        // The Mixer's USB routing is being written (#1400): a Take now would record it changing partway.
        guard routingFix.refusesTakeStart == nil else { return }
        // Freeze whatever the Mixer Link knows right now, and what the tier allows, into the Take (Show-Safe
        // Promise: judged only here, never during the Take).
        let sources = linkedSources, allowance = currentAllowance()
        // The Drive's folders and Stems are made off the main thread (#914): the screen shows "Starting…" until the Take runs.
        startRequested = true
        Task { [self] in
            defer { startRequested = false }
            guard await sequencer.recordOffMain(sources: sources, allowance: allowance) else { return }
            followLiveActivity()
        }
    }

    /// Record was pressed and its start has not finished: true from the press (`Recorder.isStarting` follows a moment later).
    private(set) var startRequested = false

    func appearanceChanged() { appearance.save() }

    func saveTransportSide() {
        UserDefaults.standard.set(transportLeading, forKey: Self.transportLeadingKey)
    }

    func stop() async {
        clearStopHint()
        // iOS gives the save a little time if the app goes to the background meanwhile (#818).
        saveTask.hold()
        defer { saveTask.release() }
        await sequencer.stop()
    }

    func clearStopHint() {
        stopHintTask?.cancel()
        stopHint.clear()
    }

    /// "Hold to stop" for two seconds after a tap on the hold button (#753).
    func showStopHint() {
        let token = stopHint.show()
        stopHintTask?.cancel()
        stopHintTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(StopHint.seconds))
            if !Task.isCancelled { self?.stopHint.expire(token) }
        }
    }

    /// Tells the rating prompt how the Take that just ended went: its Dropouts and Copies, as the recorder has them now.
    private func countForRating(_ end: TakeEnd) {
        ratingPrompt.takeEnded(end, dropouts: recorder.dropoutCount, copies: recorder.copies)
        ratingPrompt.save()
    }

    /// Asks for an App Store rating through `requestReview` when one is due (`RatingPromptPolicy`), in Debug and TestFlight
    /// builds (`RatingPromptAvailability`). Called when the Show list appears, never during a Take.
    func askForRatingIfDue(_ requestReview: () -> Void) {
        guard RatingPromptAvailability.isAvailableInThisBuild else { return }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        guard ratingPrompt.shouldAsk(appVersion: version, isRecording: takeBusy) else { return }
        ratingPrompt.asked(appVersion: version)
        ratingPrompt.save()
        requestReview()
    }

    /// After a Take: a Free Take that went to the Device only with a Drive connected, a Free Take whose Stems got
    /// generic names while the Mixer had names (#705), or the Trial's last days (#62).
    private func offerProAfterTake() {
        // The Drive's status is read fresh: it wasn't asked during the Take (#814).
        Task { [self] in
            await drive.refreshInBackground(whileBusy: false)
            offerProAfterTakeNow()
        }
    }

    private func offerProAfterTakeNow() {
        let driveConnected = if case .available = drive.status { true } else { false }
        let stopped = Licensing.Occasion.takeStopped(
            show: recorder.currentShow?.name, isRecording: recorder.isRecording, driveConnected: driveConnected,
            mixerNamed: linkedSources.contains { $0.hasMixerName })
        if case .pro(let moment) = pro.licensing().offerDue(stopped, offers: &proOffers) { offerPro(moment) }
    }

    /// Whether the 14-day Trial is offered on its own now (`Licensing.Occasion.launch`): once, at launch, with no other
    /// sheet up.
    func trialOfferDue(alreadyOffered: Bool, anotherSheetOpen: Bool) -> Bool {
        let launch = Licensing.Occasion.launch(
            alreadyOffered: alreadyOffered, recording: recorder.isRecording, proPrice: pro.proProduct?.displayPrice,
            anotherSheetOpen: anotherSheetOpen)
        return pro.licensing().offerDue(launch, offers: &proOffers) == .trial
    }

    /// Opens the paywall for `moment` (nil: from Settings), once whatever sheet is closing has gone.
    func offerPro(_ moment: ProOfferMoment?) {
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !recorder.isRecording else { return }
            paywall = PaywallRequest(moment: moment)
        }
    }

    // MARK: - Auto stand-down

    /// Whether the recorder was stood down for sitting idle, so coming back should get it ready again.
    var stoodDownForIdle: Bool { sequencer.stoodDownForIdle }

    /// The screen locked or the app left the front: start counting idle time.
    func screenBecameIdle() {
        sequencer.appMovedToBackground()
    }

    /// The app is in front again: stop counting, and get ready again if it was stood down for being idle.
    func screenBecameActive() {
        sequencer.appBecameActive()
    }

    /// The app is in front again (unlock, Control Center, a Mac window's focus): the Drive may have come or gone meanwhile.
    /// Read like the periodic refresh (#814): off the main actor, and during a Take only the Device's free space, since a
    /// slow USB stick that is being written answers in hundreds of ms.
    func refreshDriveOnBecomingActive() async {
        await drive.refreshInBackground(whileBusy: takeBusy, stillIdle: { !takeBusy })
    }

    /// Whether the app is in front (#758): leaving it pauses a green banner's fade, so it gets its 10 s once back.
    func setOnScreen(_ onScreen: Bool) {
        screen.setOnScreen(onScreen)
    }

    /// Chips after the Destination and Mixer ones: a Dropout count when the Take has lost audio, then battery and heat.
    var extraChips: [PowerStatus.Chip] {
        let dropouts = recorder.dropoutCount
        let chip = dropouts > 0
            ? [PowerStatus.Chip(text: dropouts == 1 ? "1 Dropout" : "\(dropouts) Dropouts", shortText: "\(dropouts)", symbol: "waveform.badge.exclamationmark", state: .attention)]
            : []
        // The plan as owned, so a pack on the Ready family doesn't hide the Trial's chip (#889).
        let trial = pro.licensing().ownedPlan.chip.map { [$0] } ?? []
        return chip + power.status.chips + trial
    }

    /// Ends the open Show. Returns what to tell the operator, or nil when it ended. `offeringPro` is false when the
    /// Show is ended only to be deleted (#1216): no paywall after a delete.
    func endShow(offeringPro: Bool = true) -> String? {
        let ending = recorder.currentShow
        do {
            try sequencer.endShow()
            // The first Show's end (#62), from the plan as owned, so a pack owner whose pack's mixer was Ready still gets it,
            // with the upgrade (Eric, #969).
            if offeringPro, let ending,
                case .pro(let moment) = pro.licensing().offerDue(.showEnded(show: ending.name, takeCount: ending.takeCount), offers: &proOffers)
            {
                offerPro(moment)
            }
            return nil
        } catch RecorderError.takeRunning {
            return "A Show can't be ended during a Take."
        } catch RecorderError.finishing {
            return RecorderError.finishing.errorDescription
        } catch {
            return "The Show couldn't be ended: \(error.localizedDescription)"
        }
    }

    /// Starts a new Show. Returns what to tell the operator, or nil when it started.
    func startNewShow(name: String, venue: String) -> String? {
        do {
            try sequencer.startNewShow(name: name, venue: venue)
            return nil
        } catch RecorderError.takeRunning {
            return "A Show can't be started during a Take."
        } catch RecorderError.finishing {
            return RecorderError.finishing.errorDescription
        } catch {
            return "The Show couldn't be created: \(error.localizedDescription)"
        }
    }

    /// Whether Templates can be used now: between Takes, and on Pro or the Trial once Pro is offered.
    var templateAccess: TemplateAccess {
        pro.licensing().templateAccess(isRecording: recorder.isRecording)
    }

    /// Whether a Take can be played back now (#1257): Pro, and never while a Take is running, starting or finishing, or
    /// Takes are moving.
    var playbackAccess: PlaybackAccess {
        pro.licensing().playbackAccess(takeBusy: recorder.isRecording || recorder.isStarting || recorder.isFinishing || recorder.isMoving)
    }

    /// Plays Take `number` from `contents`: stands the recorder down first (never during a Take), so playback has the
    /// audio session to itself; once playback stops the recorder gets Ready again. Holds `driveAccess` while it plays.
    func startPlayback(_ contents: TakeContents, take number: Int, driveAccess: DriveAccess?) {
        guard TakePlaybackAvailability.isAvailableInThisBuild, playbackAccess == .usable else {
            driveAccess?.end()
            return
        }
        player.onStop = { [weak self] in self?.sequencer.screenAppeared() }
        sequencer.screenDisappeared()
        player.load(contents, take: number, driveAccess: driveAccess)
        player.togglePlay()
    }

    /// Saves this setup as a Template named `name`: the typed channel names, the open Show's venue, the Pre-roll, Record
    /// to where it's offered (#840), and the Mixer (its network name, when linked, and its address).
    /// The Record to choice a Template saves: none where Record to isn't offered, so applying the Template later leaves
    /// the operator's choice alone, as a Template from before Record to does (#840).
    private var templateRecordTo: RecordTo? { RecordToAvailability.isAvailableInThisBuild ? recordTo : nil }

    func saveTemplate(named name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        templates.save(Template(
            name: name, venue: recorder.currentShow?.venue, channelNames: recorder.channelNames,
            mixerNetworkName: mixer.networkNameForTemplates, mixerAddress: mixerAddress,
            preRollSeconds: preRollSeconds, recordTo: templateRecordTo, notArmedChannels: templateNotArmed))
    }

    /// The channel choice a Template saves: none where arming isn't offered, so applying it leaves the operator's choice alone (#991).
    private var templateNotArmed: Set<Int>? { ChannelArmingAvailability.isAvailableInThisBuild ? recorder.notArmedChannels : nil }

    /// A Template's choice of which USB Channels are not armed (#991): applied now, or kept until an Audio interface is Ready. A
    /// Template without one leaves the saved choice alone and drops one an earlier Template left waiting.
    func applyArming(from template: Template) {
        if let notArmed = template.notArmedChannels { recorder.setNotArmedChannels(notArmed) } else { recorder.clearPendingNotArmedChannels() }
    }

    /// Starts a Show from `template`: its name, venue and channel names, its Pre-roll and Record to (#840), and its Mixer. The Show starts
    /// at once; the Mixer is connected after, and looked for by its network name when the saved address doesn't
    /// answer or another mixer is there. Returns what to tell the operator, or nil when the Show started.
    func startShow(from template: Template) -> String? {
        guard templateAccess == .usable else { return templateAccess.note }
        do {
            try sequencer.startNewShow(from: template)
        } catch RecorderError.takeRunning {
            return "A Show can't be started during a Take."
        } catch RecorderError.finishing {
            return RecorderError.finishing.errorDescription
        } catch {
            return "The Show couldn't be created: \(error.localizedDescription)"
        }
        if preRollSeconds != template.preRollSeconds {
            preRollSeconds = template.preRollSeconds
            preRollChanged()
        }
        if let choice = template.recordTo, choice != recordTo {
            recordTo = choice
            recordToChanged()
        }
        applyArming(from: template)
        if !template.mixerAddress.isEmpty || template.mixerNetworkName != nil {
            Task { await connectMixer(for: template) }
        }
        return nil
    }

    /// The known tier changed (the App Store answered, a purchase, a refund): get ready again between Takes if the rate the
    /// input may run at changed (#316). A Take that's running keeps its rate; the change applies at the next get-ready.
    private func tierChanged() {
        sequencer.tierChanged()
        tierTelemetry.refresh()
    }

    /// At launch with no Show open: the default Template readies the next Show (its channel names now, its name when
    /// record starts it), and sets its Pre-roll, Record to (#840) and Mixer (#34).
    func applyDefaultTemplate() {
        guard templateAccess == .usable, let template = templates.defaultTemplate,
              sequencer.prepareNextShow(from: template) else { return }
        if preRollSeconds != template.preRollSeconds {
            preRollSeconds = template.preRollSeconds
            preRollChanged()
        }
        if let choice = template.recordTo, choice != recordTo {
            recordTo = choice
            recordToChanged()
        }
        applyArming(from: template)
        if !template.mixerAddress.isEmpty || template.mixerNetworkName != nil {
            Task { await connectMixer(for: template) }
        }
    }

    /// Saves a past Show's setup as a Template named `name`: its channel names and venue, with today's Pre-roll,
    /// Record to (#840) and Mixer (#34). Returns what to tell the operator, or nil when it was saved.
    func saveTemplate(fromShow folder: URL, named name: String) -> String? {
        guard var template = Template.fromShow(
            folder: folder, mixerNetworkName: mixer.networkNameForTemplates,
            mixerAddress: mixerAddress, preRollSeconds: preRollSeconds, recordTo: templateRecordTo) else { return "This Show's setup couldn't be read." }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { template.name = name }
        templates.save(template)
        return nil
    }

    /// The name a Template from this past Show starts with: the Show's, without the date.
    func templateName(forShow folder: URL) -> String {
        Template.fromShow(folder: folder, mixerNetworkName: nil, mixerAddress: "", preRollSeconds: 0)?.name ?? ""
    }

    private func connectMixer(for template: Template) async {
        // A Template's Mixer stays in it; it links only when the input is an X Air or X32 (#365).
        await mixer.follow(mixerAt: template.mixerAddress, named: template.mixerNetworkName)
    }

    /// Renames a Marker in the list, during the Take or after it. Returns what to tell the operator, or nil when
    /// every Copy has the new name.
    func renameMarker(_ entry: MarkerEntry, to name: String) async -> String? {
        guard let index = entry.operatorIndex else { return "Only your own Markers can be renamed." }
        if recorder.isRecording {
            switch recorder.renameMarker(at: index, to: name) {
            case .renamed: return nil
            case .emptyName: return "A Marker needs a name."
            case .noSuchMarker: return "That Marker isn't there any more."
            case .notRecording, .noCopyUpdated: return "The Take ended. Try again."
            }
        }
        let outcome = await recorder.renameLastTakeMarker(at: index, to: name)
        switch outcome.result {
        case .emptyName: return "A Marker needs a name."
        case .noSuchMarker: return "That Marker isn't there any more."
        case .notRecording: return "There is no Take to rename a Marker in."
        case .noCopyUpdated, .renamed:
            let problems = outcome.failed.map { "\($0.copy == .drive ? "The Drive" : "The Device") Copy still has the old name: \($0.reason)" }
            if outcome.result == .noCopyUpdated { return "Couldn't rename it. " + problems.joined(separator: " ") }
            return problems.isEmpty ? nil : problems.joined(separator: " ")
        }
    }

    /// The Pre-roll length changed in Settings: keep it, give it to the recorder, and, if Ready, Get ready again so
    /// the buffer is sized for it. That only happens between Takes (Settings is locked during one).
    func preRollChanged() {
        PreRollSetting.save(preRollSeconds)
        recorder.preRollSeconds = preRollSeconds
        sequencer.settingsChanged()
    }

    /// The Record to choice changed in Settings (#805): keep it, and give it to the recorder for the next record press.
    func recordToChanged() {
        RecordToSetting.save(recordTo)
        recorder.recordTo = RecordToSetting.forRecorder(isOffered: RecordToAvailability.isAvailableInThisBuild)
        // Drive or Both chosen while the move question waits: the Takes move and the question goes.
        recorder.driveMayHaveConnected()
    }

    /// What the chosen Pre-roll length costs in memory for the Ready input (or an 18-channel one before
    /// anything is Ready), in words for Settings.
    var preRollNote: String {
        guard preRollSeconds > 0 else { return "Off. A Take starts when you press record." }
        let bytes = PreRollSetting.memoryBytes(
            seconds: preRollSeconds,
            channelCount: recorder.isReady ? recorder.usbChannelCount : 18,
            sampleRate: readyDevice?.sampleRate ?? 48_000)
        let size = ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .memory)
        return "A Take starts with the last \(Int(preRollSeconds)) s before you press record. Uses about \(size) of memory while Ready."
    }

    /// What a Take pressed right now may do: the tier, the Free channel choice and the Ready USB Channels; nil
    /// (nothing limited) while Pro isn't offered. Read from cached state only, never waiting on the App Store, so it
    /// can be frozen at the record press.
    func currentAllowance() -> TakeAllowance? {
        pro.licensing().takeGets(channelCount: recorder.usbChannelCount, notArmed: recorder.notArmedChannels)
    }

    /// How many USB Channels a Take pressed now records: time left is counted from it. Free records every channel, whatever is chosen (#991).
    var recordedChannelCount: Int {
        pro.licensing().recordedChannelCount(channelCount: recorder.usbChannelCount, notArmed: recorder.notArmedChannels)
    }

    /// Every USB Channel is not armed and would stay so: record is off until one is armed.
    var noChannelArmed: Bool {
        ChannelArming.nothingToRecord(
            recordedChannelCount: recordedChannelCount, usbChannelCount: recorder.usbChannelCount,
            isRecording: recorder.isRecording, isStarting: recorder.isStarting)
    }

    /// The lanes (USB Channel numbers from 1) drawn as not armed: what a Take pressed now would leave out, or what the running Take did.
    var notArmedLanes: Set<Int> {
        pro.licensing().notArmedLanes(
            chosen: recorder.notArmedChannels, channelCount: recorder.usbChannelCount, takeAllowance: recorder.takeAllowance,
            isRecording: recorder.isRecording)
    }

    /// Whether a lane's menu offers arming and not arming it: where it's offered (Debug and TestFlight builds), to Pro and the Trial, between Takes (#991).
    var offersChannelArming: Bool {
        ChannelArmingAvailability.isAvailableInThisBuild && pro.licensing().canUse(.channelArming) && recorder.isReady
            && !recorder.isRecording && !recorder.isStarting && !recorder.isFinishing
    }

    /// Arms or stops arming one USB Channel (from 1); a Take that is running keeps its own (the Recorder refuses).
    func setChannelArmed(_ channel: Int, _ armed: Bool) {
        var notArmed = recorder.notArmedChannels
        if armed { notArmed.remove(channel) } else { notArmed.insert(channel) }
        recorder.setNotArmedChannels(notArmed)
    }

    var usbChannelSummary: String { RecordScreenState.usbChannelSummary(recorder.usbChannelCount) }

    /// Most input channels the Ready route offers, where the system reports it (iOS).
    private(set) var offeredChannelCount: Int?

    /// A real reason some USB Channels won't be recorded, or nil to just show the count.
    var usbChannelShortfall: USBChannelShortfall? {
        USBChannelShortfall.check(
            usbChannelCount: recorder.isReady ? recorder.usbChannelCount : 0,
            offeredChannelCount: offeredChannelCount,
            mixer: mixer.identity, capabilities: mixer.capabilities)
    }

    /// Notes what the system offered for `device`, after it was Ready or took over input.
    func noteOfferedChannels(of device: any AudioIODevice) {
        #if os(iOS)
        offeredChannelCount = (device as? SessionAudioDevice)?.maximumInputChannelCount
        #if DEBUG
        // The monitor experiment (#233) wraps the input in a `MonitorTap`.
        if device is MonitorTap { offeredChannelCount = MonitorExperiment.shared.sessionDevice?.maximumInputChannelCount }
        #endif
        #else
        offeredChannelCount = nil
        #endif
    }

    // MARK: - The loop that outlives the screen

    @ObservationIgnored private var loop: Task<Void, Never>?

    /// Starts the loop that protects and shows a Take: it gets the input ready, polls the meters, looks for a Drive
    /// joining or space running low, keeps the Mixer Link and follows route changes. It belongs to the model,
    /// not the screen, so it keeps running (and keeps a Take safe) when the screen is torn down or rebuilt.
    /// Calling it again does nothing.
    func start() {
        guard loop == nil else { return }
        loop = Task { await run() }
        pro.onTierChange = { [weak self] in self?.tierChanged() }
        tierTelemetry.refresh()
        applyDefaultTemplate()
        Task { await offerDemoSignalIfAvailable() }
        Task { await offerDriveOnlyMovesIfAvailable() }
        if DriveSpeedTestAvailability.isAvailableInThisBuild { speedTest.removeLeftovers(store: drive.store) }
        Task { await recorder.recoverAbandonedCopies() }
        runScreenshotFlags()
    }

    /// The screenshot and layout-check launch flags (`-demoDrive`, `-demoNames`, `-demoRecord`). None does anything in a
    /// normal launch.
    private func runScreenshotFlags() {
        // `-demoDrive` (screenshots) uses a folder in the app's own container as the Drive, so the shots show a second
        // Copy instead of a "No Drive" warning.
        // Both touch the container's data (the Drive bookmark, saved names), so they act only in the screenshot build,
        // whose bundle ID ends in ".screens": never in the real app's container.
        let isScreenshotBuild = DemoOnlyInputSource.isScreenshotBuild()
        if launchFlag("-demoDrive"), isScreenshotBuild {
            let folder = URL.documentsDirectory.appending(path: "Show SSD", directoryHint: .isDirectory)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            drive.choose(folder)
        }
        // `-demoNames` names the Demo signal's channels like a band's, for screenshots (typed names, in that Show only).
        if launchFlag("-demoNames"), isScreenshotBuild {
            Task {
                try? await Task.sleep(for: .seconds(1))
                var names = Self.demoChannelNames
                #if DEBUG
                if let folder = DemoStemsDevice.folder, let layout = DemoStemsDevice.layout(of: folder) { names = layout.channelNames }
                #endif
                for (index, name) in names.enumerated() { recorder.setChannelName(name, forChannel: index + 1) }
            }
        }
        // `-demoRecord` starts a Take once Ready, for screenshots (the iOS ones in the Simulator too). With `-demoSignal`
        // or `-demoStems`, only once a demo input is Ready, never a microphone a slow launch may Get ready first.
        if launchFlag("-demoRecord") {
            Task {
                for _ in 0..<60 {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard recorder.isReady, !recorder.isRecording else { continue }
                    if launchFlag("-demoSignal") || launchFlag("-demoStems"), readyDevice?.id.hasPrefix("demo") != true { continue }
                    record()
                    return
                }
            }
        }
    }

    /// The names `-demoNames` types: a band's input list, no people's names.
    static let demoChannelNames = ["Kick", "Snr", "Hat", "Tom 1", "Tom 2", "OH L", "OH R", "Bs", "Gtr 1", "Gtr 2",
                                   "Key 1", "Key 2", "Vox", "BV 1", "BV 2", "BV 3", "PB", "Clk"]

    /// The Demo signal needs StoreKit's answer (TestFlight or not), which arrives later; the input list
    /// starts without it and gets it here. Only adds an input: the selection and a Ready device stay.
    private func offerDemoSignalIfAvailable() async {
        // A Debug build offers it without StoreKit's answer, which can come late on a busy Mac.
        if !DemoSignalAvailability.isAvailableInThisBuild { await DemoSignalAvailability.resolveEnvironment() }
        guard DemoSignalAvailability.isAvailableInThisBuild, !devices.contains(where: { $0.id == "demo" }) else { return }
        devices = Self.availableDevices()
        // `-demoSignal` (Debug, screenshots): when StoreKit answered after the first get-ready, switch to the Demo signal now,
        // so a slow launch doesn't leave the built-in microphone Ready.
        if launchFlag("-demoSignal"), selectedDeviceID != "demo", !recorder.isRecording {
            selectedDeviceID = "demo"
            selectionDidChange()
        }
    }

    /// The screen appeared again: Get ready if nothing is, never over a running Take.
    func screenAppeared() {
        sequencer.screenAppeared()
    }

    /// The screen went away: stand down an unused recorder, never a running Take.
    func screenDisappeared() {
        sequencer.screenDisappeared()
    }

    /// Drive only Takes move to the Drive (#630) where Drive only is offered, which needs StoreKit's answer in a Release
    /// build. Turning it on moves any the Drive can take now; the Recorder then does after each Take, and
    /// `driveBecameAvailable` when the Drive connects.
    private func offerDriveOnlyMovesIfAvailable() async {
        if !DriveOnlyAvailability.isAvailableInThisBuild { await DemoSignalAvailability.resolveEnvironment() }
        // Record to (#805) waits for the same answer: until then, and outside it, the recorder records to Both. Set first:
        // turning moves on starts one, which reads it.
        recorder.recordTo = RecordToSetting.forRecorder(isOffered: RecordToAvailability.isAvailableInThisBuild)
        recorder.deviceWord = ThisHardware.word
        recorder.movesDriveOnlyTakes = DriveOnlyAvailability.isAvailableInThisBuild
    }

    private func run() async {
        defer { loop = nil }
        guard await hasMicrophonePermission() else {
            micDenied = true
            getReadyError = "ShowRecorder needs microphone access to record your mixer. Allow it in the system's Privacy settings, under Microphone."
            return
        }
        drive.refresh()
        sequencer.start()
        #if os(iOS)
        let routeWatcher = Task { await watchRouteChanges() }
        defer { routeWatcher.cancel() }
        let sessionWatcher = Task { await watchAudioSession() }
        defer { sessionWatcher.cancel() }
        #if DEBUG
        let monitorRouteLog = Task { await MonitorExperiment.shared.watchRoutes() }
        defer { monitorRouteLog.cancel() }
        #endif
        #endif
        #if os(macOS)
        let deviceWatcher = Task { await watchDeviceChanges() }
        defer { deviceWatcher.cancel() }
        #endif
        var tick = 0
        var wasBusy = takeBusy
        var lastPoll = ContinuousClock.now
        while !Task.isCancelled {
            tick += 1
            if tick % 30 == 0 { sequencer.tick(); refreshDestinations(); announceChanges() }
            // Re-check the Drive every few seconds so an unplugged one shows before record is pressed.
            // A Take just ended: the Drive may have changed meanwhile, so look now and not at the next count.
            let busy = takeBusy
            if tick % 90 == 0 || (wasBusy && !busy) {
                Task { [self] in await drive.refreshInBackground(whileBusy: takeBusy, stillIdle: { !takeBusy }) }
            }
            wasBusy = busy
            let now = ContinuousClock.now
            let seconds = min(max((now - lastPoll).inSeconds, 0.001), 0.25)
            lastPoll = now
            let fresh = recorder.takeChannelLevels()
            updateNoSignal(fresh)
            meterModel.update(from: fresh, seconds: seconds)
            // Clip protection reads the same windows at once; a move runs on its own, so it never holds up the meters.
            mixerGain.meters(fresh)
            levelFeed.meters(fresh, sampleRate: recorder.sampleRate)
            try? await Task.sleep(for: .milliseconds(33))
        }
        // No more ticks: a measurement under way ends rather than waiting for audio that won't come.
        levelFeed.meters([], sampleRate: nil)
    }

    /// Feeds the no-signal detector from the meter loop; outside a Take it stays reset, so each Take starts fresh.
    private func updateNoSignal(_ levels: [ChannelLevel]) {
        guard recorder.isRecording, NoSignalWarningAvailability.isAvailableInThisBuild else {
            noSignalDetector.reset()
            if noSignalSilent { noSignalSilent = false }
            return
        }
        noSignalDetector.feed(levels, sampleRate: Double(recorder.sampleRate ?? 0))
        if noSignalSilent != noSignalDetector.isSilent { noSignalSilent = noSignalDetector.isSilent }
    }

    /// The picker changed. Skips the device the model has just Ready itself after a device change.
    func selectionDidChange() {
        sequencer.select(selectedDeviceID)
    }

    func getReadySelectedDevice() {
        sequencer.getReady()
    }

    private func hasMicrophonePermission() async -> Bool {
        if launchFlag("-autoGainDemo") { return false }  // screenshots of sample results: no prompt over the sheet
        #if os(iOS)
        return await AVAudioApplication.requestRecordPermission()
        #else
        return true  // macOS asks on first input; the sandbox entitlement allows it.
        #endif
    }

    #if os(iOS)
    /// Re-gets ready when the input route really changes (a mixer plugged in or out). Comparing the route
    /// avoids getting ready again on the notifications our own session changes cause.
    private func watchRouteChanges() async {
        var readyRoute = Self.currentRouteSignature()
        for await _ in NotificationCenter.default.notifications(named: AVAudioSession.routeChangeNotification).map({ _ in () }) {
            let route = Self.currentRouteSignature()
            // Playback switches the session to play only, which drops the input from the route (#1257): not an input
            // change. readyRoute stays as it was, so the recorder's own session coming back afterwards isn't one either.
            guard player.takeNumber == nil else { continue }
            guard route != readyRoute else { continue }
            readyRoute = route
            devices = Self.availableDevices()
            guard Self.isRouteInput(selectedDeviceID) else { continue }
            // Whatever iOS just routed to is now the selection; getting ready again must not pull it back.
            selectCurrentRouteInput()
            await sequencer.routeChanged()
        }
    }

    /// Selects the input iOS is routing to now, if it's in the list.
    private func selectCurrentRouteInput() {
        guard let uid = AVAudioSession.sharedInstance().currentRoute.inputs.first?.uid,
              let choice = devices.first(where: { $0.id == Self.routeInputPrefix + uid }) else { return }
        selectedDeviceID = choice.id
        if recorder.isReady { readyDevice = choice.info }
    }

    private static let routeInputPrefix = "ios-input-"

    /// Whether `id` is an iOS input, which follows the route when it changes.
    private static func isRouteInput(_ id: String?) -> Bool {
        id?.hasPrefix(routeInputPrefix) == true
    }

    private static func currentRouteSignature() -> String {
        AVAudioSession.sharedInstance().currentRoute.inputs.map { "\($0.uid):\($0.channels?.count ?? 0)" }.joined(separator: "|")
    }
    #endif

    #if os(macOS)
    /// Refreshes the device list whenever Core Audio reports a change, until canceled.
    private func watchDeviceChanges() async {
        for await _ in CoreAudioDevice.changes() {
            // One plug or unplug arrives as a burst of notifications; let it settle first.
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await applyDeviceListChange()
        }
    }

    /// Re-reads the device list; the `TakeSequencer` keeps, switches, gets ready again or stands down as `InputDeviceChange` decides.
    private func applyDeviceListChange() async {
        await sequencer.deviceListChanged()
    }
    #endif

    /// iOS can't list a route's rates before it runs, so the picker offers these and iOS picks the nearest it can;
    /// a mixer's input keeps the mixer's rate.
    private static let sessionSampleRates = [44_100, 48_000, 96_000]

    /// The rate to ask iOS for: the choice, at most 48 kHz when capped; nil asks for nothing.
    private static func sessionRate(_ chosen: Int?, capAt48k: Bool) -> Int? {
        guard let chosen else { return nil }
        return capAt48k ? min(chosen, 48_000) : chosen
    }

    /// The sample rate choice (#195): nil is the interface's own rate, the Mac's default; iPhone and iPad default to
    /// 48 kHz, which the app has always asked iOS for.
    var sampleRateChoice: Int? {
        get { sequencer.sampleRateChoice }
        set { sequencer.sampleRateChoice = newValue }
    }

    /// The rate choice changed in Settings: keep it and, if Ready, Get ready again at it. Settings is locked during a Take.
    func sampleRateChanged() {
        SampleRateSetting.save(sampleRateChoice)
        sequencer.settingsChanged()
    }

    /// What the rate picker offers for the selected input: "Interface" and each rate it offers, or just "Interface"
    /// when it offers one (a mixer).
    var sampleRateChoices: [Int?] {
        SampleRateSetting.choices(available: devices.first { $0.id == selectedDeviceID }?.availableSampleRates ?? [])
    }

    static func availableDevices() -> [DeviceChoice] {
        var choices: [DeviceChoice] = []
        #if os(macOS)
        // Multichannel devices first (most channels first), then the system default input.
        let defaultID = CoreAudioDevice.defaultInputDeviceID()
        var defaultChoiceID: String?
        var macChoices: [DeviceChoice] = []
        for device in CoreAudioDevice.inputDevices() {
            let id = "coreaudio-\(device.uid)"
            if device.id == defaultID { defaultChoiceID = id }
            macChoices.append(DeviceChoice(
                info: InputDeviceInfo(
                    id: id, name: device.name,
                    inputChannelCount: device.inputChannelCount, sampleRate: device.sampleRate),
                name: "\(device.name) (\(device.inputChannelCount) in)",
                availableSampleRates: device.availableSampleRates,
                make: { chosen, capAt48k in
                    guard let rate = SampleRateSetting.rateToSet(
                        chosen: chosen, available: device.availableSampleRates,
                        current: Int(device.sampleRate.rounded()), capAt48k: capAt48k) else { return device }
                    return try CoreAudioDevice.settingSampleRate(rate, of: device)
                }))
        }
        for info in InputDeviceInfo.preferredOrder(macChoices.map(\.info), defaultID: defaultChoiceID) {
            if let choice = macChoices.first(where: { $0.id == info.id }) { choices.append(choice) }
        }
        #endif
        #if os(iOS)
        // Every input iOS can see, USB interfaces first, so one that isn't the current route can be chosen.
        let session = AVAudioSession.sharedInstance()
        // Inputs are only listed for a recording category; this doesn't activate the session. Play-and-record (the
        // Debug headphone monitor experiment, #233) records too, and resetting it would cut the monitor off.
        // With "Let other apps play while recording" (#1486), play-and-record mixing with others, so listing the inputs
        // never stops another app's playback.
        if ![.record, .playAndRecord].contains(session.category) {
            if RecordingSessionChoice.shared.kind == .shared {
                try? session.setCategory(.playAndRecord, mode: .measurement, options: [.mixWithOthers])
            } else {
                try? session.setCategory(.record, mode: .measurement, options: [])
            }
        }
        let current = session.currentRoute.inputs.first
        var ports = session.availableInputs ?? []
        if let current, !ports.contains(where: { $0.uid == current.uid }) { ports.append(current) }
        ports.sort { ($0.portType == .usbAudio ? 0 : 1) < ($1.portType == .usbAudio ? 0 : 1) }
        for port in ports {
            let isCurrent = port.uid == current?.uid
            let channels = isCurrent ? port.channels?.count : nil
            let uid = port.uid
            choices.append(DeviceChoice(
                info: InputDeviceInfo(
                    id: Self.routeInputPrefix + uid, name: port.portName,
                    inputChannelCount: channels ?? 0, sampleRate: session.sampleRate),
                name: port.portName + (channels.map { " (\($0) in)" } ?? ""),
                availableSampleRates: Self.sessionSampleRates,
                make: { chosen, capAt48k in
                    #if DEBUG
                    try MonitorExperiment.shared.openForGetReady(preferredInputUID: uid, sampleRate: Self.sessionRate(chosen, capAt48k: capAt48k))
                    #else
                    try SessionAudioDevice.current(
                        preferredInputUID: uid, sampleRate: Self.sessionRate(chosen, capAt48k: capAt48k),
                        plan: RecordingSessionChoice.shared.planForGetReady())
                    #endif
                }))
        }
        if ports.isEmpty {
            // Nothing listed yet (the session isn't active): offer whatever iOS picks.
            choices.append(DeviceChoice(
                info: InputDeviceInfo(id: Self.routeInputPrefix + "default", name: "Audio interface", inputChannelCount: 0, sampleRate: session.sampleRate),
                name: "Audio interface",
                availableSampleRates: Self.sessionSampleRates,
                make: { chosen, capAt48k in
                    #if DEBUG
                    try MonitorExperiment.shared.openForGetReady(preferredInputUID: nil, sampleRate: Self.sessionRate(chosen, capAt48k: capAt48k))
                    #else
                    try SessionAudioDevice.current(
                        sampleRate: Self.sessionRate(chosen, capAt48k: capAt48k), plan: RecordingSessionChoice.shared.planForGetReady())
                    #endif
                }))
        }
        #endif
        if DemoSignalAvailability.isAvailableInThisBuild {
            for (id, channelCount) in DemoAudioDevice.signals {
                choices.append(DeviceChoice(
                    info: InputDeviceInfo(id: id, name: "Demo signal", inputChannelCount: channelCount, sampleRate: 48_000),
                    name: "Demo signal (\(channelCount) channels)",
                    make: { _, _ in DemoAudioDevice(channelCount: channelCount) }))
            }
        }
        #if DEBUG
        // `-demoStems <folder>` (Debug): a folder of stems as USB Channels, for screenshots (#374).
        if let folder = DemoStemsDevice.folder, let layout = DemoStemsDevice.layout(of: folder) {
            choices.append(DeviceChoice(
                info: InputDeviceInfo(id: "demo-stems", name: "Demo stems", inputChannelCount: layout.channelCount, sampleRate: 48_000),
                name: "Demo stems (\(layout.channelCount) channels)",
                make: { _, _ in DemoStemsDevice(folder: folder, layout: layout) }))
        }
        #endif
        // The screenshot build offers only demo inputs (#374).
        return DemoOnlyInputSource.isScreenshotBuild() ? DemoOnlyInputSource.onlyDemo(choices) : choices
    }
}

/// A large Marker button with the Take's Marker count; dimmed when no Take is running.
struct MarkerButtonLabel: View {
    let count: Int
    var size: CGFloat = 88
    /// The compact landscape column (#1035): the count in a badge on the circle's top-trailing edge, no label below.
    var badge = false
    @Environment(\.appearanceMode) private var mode

    /// Yellow, or a darker amber in Sunlight where yellow on a light screen can't be seen.
    private var flagColor: Color { mode == .system ? .yellow : Color(Palette.markerFlag(mode)) }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .fill(flagColor.opacity(mode == .sunlight ? 0.25 : 0.2))
                    .frame(width: size, height: size)
                Image(systemName: "flag.fill")
                    .font(.system(size: size * 0.32, weight: .semibold))
                    .foregroundStyle(flagColor)
            }
            .overlay(alignment: .topTrailing) {
                if badge {
                    Text("\(count)")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .padding(.horizontal, 6)
                        .frame(minWidth: 22, minHeight: 22)
                        .background(Capsule().fill(Color.gray.opacity(0.35)))
                        .offset(x: 6, y: -3)
                }
            }
            if !badge {
                Text(count == 1 ? "1 Marker" : "\(count) Markers")
                    .font(.caption)
                    .monospacedDigit()
                    .secondaryText()
            }
        }
        .contentShape(Rectangle())
    }
}

private struct TransportWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 402
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

/// Said under the Stop button while the Drive still has audio to write (#817), read again each second; otherwise `fallback`.
private struct SavingToDriveLine: View {
    let progress: FinishProgress?
    let fallback: String
    let compact: Bool

    var body: some View {
        if let progress {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                if progress.isSavingToDrive {
                    // Until the Take is published, not only while audio waits: the Stems still have to be finalized.
                    let seconds = Int(progress.driveBacklogSeconds.rounded(.up))
                    let text = seconds > 0
                        ? (compact ? "Saving… \(seconds) s left. Don't unplug." : "Saving to the Drive… \(seconds) s of audio left. Don't unplug.")
                        : (compact ? "Saving. Don't unplug." : "Saving to the Drive… Don't unplug.")
                    Text(text)
                        .accessibilityLabel("Saving to the Drive. Don't unplug.")
                        .onAppear { AccessibilityNotification.Announcement("Saving to the Drive. Don't unplug.").post() }
                } else {
                    Text(fallback)
                }
            }
        } else {
            Text(fallback)
        }
    }
}

/// The Stop button while the Take is saved (#652): a ring with a spinner, in the Record button's place and size.
struct FinishingButtonLabel: View {
    var size: CGFloat = 88
    /// "Starting…" while the Drive is prepared (#914), "Finishing…" while the Take is saved.
    var title = "Finishing…"

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(.secondary, lineWidth: 4)
                .frame(width: size, height: size)
            VStack(spacing: 2) {
                ProgressView()
                Text(title)
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(width: size * 0.8)
        }
        .contentShape(Circle())
    }
}

/// A large round record button that turns into a stop square while recording.
struct RecordButtonLabel: View {
    let isRecording: Bool
    var size: CGFloat = 88

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(.secondary, lineWidth: 4)
                .frame(width: size, height: size)
            RoundedRectangle(cornerRadius: isRecording ? 8 : size * 0.39)
                .fill(.red)
                .frame(width: size * (isRecording ? 0.41 : 0.77), height: size * (isRecording ? 0.41 : 0.77))
        }
        .contentShape(Circle())
        .animation(.easeInOut(duration: 0.15), value: isRecording)
    }
}

#Preview {
    RecordScreen(model: RecordScreenModel())
}

private extension Duration {
    var inSeconds: Double { Double(components.seconds) + Double(components.attoseconds) / 1e18 }
}

/// What opens as a sheet from the record screen: the Marker list and Channel names.
enum LivePanel: Equatable {
    case markers, channelNames
}

extension View {
    /// At least 44 by 44 pt to hit, the whole area, as Apple's guidelines ask (#240).
    func tapTarget() -> some View {
        frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
    }
}

/// Record to (#805): with This iPhone chosen, asks before moving Drive only Takes to a Drive that connects. Never during
/// a Take, and not while `waits` (a sheet is up over this view).
private struct MoveOfferAlert: ViewModifier {
    let recorder: Recorder
    let waits: Bool

    func body(content: Content) -> some View {
        content.alert(
            DriveOnlyMoveOffer.question(takeCount: recorder.moveOffer ?? 0, deviceWord: ThisHardware.word),
            isPresented: Binding(get: { recorder.moveOffer != nil && !recorder.isRecording && !waits }, set: { _ in })
        ) {
            Button(DriveOnlyMoveOffer.notNowLabel, role: .cancel) { recorder.answerMoveOffer(move: false) }
            Button(DriveOnlyMoveOffer.moveLabel) { recorder.answerMoveOffer(move: true) }
        }
    }
}
