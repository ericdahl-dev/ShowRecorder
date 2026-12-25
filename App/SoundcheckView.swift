import MixerLink
import Recording
import SwiftUI

/// The Soundcheck (#63): proves the rig in about a minute. Mixer Link, USB Channels, a 30 s test Take on every Copy,
/// and the files it writes; each step passes or says what to do. Never during a Take.
struct SoundcheckView: View {
    @Bindable var model: RecordScreenModel
    @Environment(\.dismiss) private var dismiss
    @State private var steps: [Soundcheck.Step] = []
    @State private var current: Soundcheck.Step.Kind?
    @State private var running = false
    /// The routing check from the last run (#1400), where it is on.
    @State private var routing: RoutingCheck.Outcome?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Checks the Mixer Link, the USB Channels, a 30 s test Take on every Copy, and the report and Reaper project it writes. Play something through the Mixer while it runs.")
                    if let show = model.recorder.currentShow, !running, steps.isEmpty {
                        Text("The test Take goes into its own Show, so \(show.name) is ended first.")
                            .secondaryText()
                    }
                }
                Section {
                    ForEach(Soundcheck.Step.Kind.allCases, id: \.self) { kind in row(kind) }
                    // The routing check (#1400): every USB Channel's source, and what's wrong with it, from the run.
                    if model.offersRoutingCheck, let routing, !running {
                        NavigationLink("Routing Check") { RoutingCheckView(model: model, outcome: routing) }
                    }
                }
                // Only once the run is over: mid-run, "Everything checked out" showed before the Take was judged.
                // A step that warns (the USB routing not read, #1400) is never "Everything checked out".
                if !running, let verdict = Soundcheck.verdict(steps) {
                    switch verdict {
                    case .fix(let kind):
                        Section { Text("Fix \(title(kind)) and run it again.").font(.headline) }
                    case .notChecked(let kind):
                        Section { Text("Everything else checked out. \(title(kind)) wasn't fully checked: see above.").font(.headline) }
                    case .allPassed:
                        Section { Text("Everything checked out. The rig is ready.").font(.headline) }
                    }
                }
            }
            .navigationTitle("Soundcheck")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(steps.isEmpty ? "Not Now" : "Done") { dismiss() }.disabled(running)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(steps.isEmpty ? "Start" : "Run Again") { Task { await run() } }
                        .disabled(running || model.takeBusy || !model.recorder.isReady)
                }
            }
        }
        #if os(macOS)
        // A Mac sheet sizes to its content, and a List has none of its own: without this the List was 470x0 and only the
        // title and buttons drew (#1400). The Routing Check screen is pushed inside this sheet, so it gets the same room.
        .frame(minWidth: 480, minHeight: 560)
        #endif
        // Opening it, from the banner or Settings, counts as the one offer.
        .onAppear { model.soundcheckOffered = true }
        .interactiveDismissDisabled(running)
    }

    private func run() async {
        running = true
        steps = []
        routing = nil
        // Each result shows as soon as it's known; the Mixer's doesn't wait for the 30 s Take.
        steps = await model.runSoundcheck(progress: { current = $0 }, result: { steps.append($0) }, routing: { routing = $0 })
        current = nil
        running = false
    }

    private func row(_ kind: Soundcheck.Step.Kind) -> some View {
        let step = steps.first { $0.kind == kind }
        return HStack(alignment: .top, spacing: 12) {
            Group {
                if let step {
                    Image(systemName: !step.passed ? "xmark.octagon.fill" : step.isWarning ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(!step.passed ? .red : step.isWarning ? .orange : .green)
                } else if Soundcheck.isChecking(kind, current: current) {
                    ProgressView()
                } else {
                    Image(systemName: "circle").secondaryText()
                }
            }
            .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title(kind)).font(.headline)
                if let step { Text(step.message).font(.subheadline).fixedSize(horizontal: false, vertical: true) }
            }
        }
        // Say passed or failed in words; the icons alone read as "Selected" and "Error".
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title(kind))
        .accessibilityValue(step.map { "\(!$0.passed ? "Failed" : $0.isWarning ? "Not fully checked" : "Passed"). \($0.message)" } ?? (Soundcheck.isChecking(kind, current: current) ? "Checking" : "Not checked yet"))
    }

    /// The USB Channels step is the routing check where that is on (#1400).
    private func title(_ kind: Soundcheck.Step.Kind) -> String {
        kind == .channels && model.offersRoutingCheck ? "USB Routing" : Self.title(kind)
    }

    static func title(_ kind: Soundcheck.Step.Kind) -> String {
        switch kind {
        case .mixer: "Mixer Link"
        case .channels: "USB Channels"
        case .take: "Test Take"
        case .files: "Report and Reaper project"
        }
    }
}

/// The routing check (#1400): what each USB Channel carries, as the Mixer reports it, and what's wrong with that for a
/// multitrack. From the Soundcheck, with the test Take's signal; opened on its own (from auto-gain), it reads the Mixer
/// now, with no signal. A Mixer whose routing can't be read gets the test Take's signal and its recording guide.
struct RoutingCheckView: View {
    let model: RecordScreenModel
    /// From the Soundcheck; nil reads the Mixer when the screen opens.
    @State var outcome: RoutingCheck.Outcome?
    /// The changes to confirm, while the confirm sheet is up.
    @State private var confirming: RoutingFix.Confirmation?
    /// Undo's changes to confirm after a reconnect, while their sheet is up.
    @State private var confirmingUndo: RoutingFix.UndoConfirmation?
    /// From the tap on Set Up, Undo or Put Back until the Mixer was read again, and while the screen opened again reads it.
    @State private var busy = false

    private var fix: RoutingFix { model.routingFix }
    private var recording: Bool {
        RoutingFix.takeUnderWay(isRecording: model.recorder.isRecording, isStarting: model.recorder.isStarting, startRequested: model.startRequested)
    }

    var body: some View {
        List {
            Section { Text(RoutingCheck.explanation) }
            if let outcome {
                if let report = outcome.report {
                    findings(report)
                    if case .routing(let current) = outcome.reading {
                        lastTwo(current)
                        setUp(current, readOn: outcome.connection)
                    }
                    Section("USB Channels") {
                        ForEach(report.rows) { row in
                            channelRow(row.label, hadSignal: row.hadSignal, note: row.isEmptySocket ? "This model has no such input" : nil)
                        }
                    }
                } else {
                    Section {
                        if let message = RoutingCheck.fallbackMessage(outcome.reading) { Text(message) }
                        if RoutingCheck.offersFindMixers(outcome.reading) {
                            // Several Mixers of this kind (#1018): pick the USB one here, then read again.
                            FindMixersRow(model: model, disabled: model.takeBusy)
                            Button("Check Again") {
                                Task { self.outcome = await model.routingCheckNow(keepingSignalOf: outcome) }
                            }
                            .disabled(model.takeBusy)
                        } else {
                            Link("Recording Guide", destination: model.routingGuideURL)
                        }
                    }
                    // The Mixer Link is down, say: a failed Undo and its message stay.
                    if fix.hasUndoOrMessage { Section { undoRows } }
                    Section("USB Channels") {
                        ForEach(outcome.signalRows) { row in channelRow(row.label, hadSignal: row.hadSignal, note: nil) }
                    }
                }
            } else {
                Section { ProgressView("Reading the Mixer's USB routing…") }
            }
        }
        .navigationTitle("USB Routing")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task {
            guard outcome == nil || fix.readsAgainWhenOpened else { return }
            busy = true
            outcome = await model.routingCheckNow(keepingSignalOf: outcome)
            busy = false
        }
        .sheet(item: $confirming) { confirming in
            RoutingFixConfirmSheet(title: "Set Up Mixer", action: "Set Up",
                                   placement: confirming.reason == nil ? .confirmationAction : Self.noReturnPlacement,
                                   confirmation: confirming, question: confirming.question,
                                   intro: confirming.reason.map { [$0] } ?? [], note: fix.undoNote(for: confirming)) {
                self.confirming = nil
                busy = true
                Task {
                    await fix.setUp(confirming, lastTwo: RoutingCheck.lastTwo(model.routingLastTwo, for: confirming.current))
                    outcome = await model.routingCheckNow(keepingSignalOf: outcome)
                    busy = false
                    // The routing changed on the Mixer since the check: the changes as they are now, to confirm again.
                    if let again = fix.reconfirm { self.confirming = again }
                }
            }
            .showRecorderAppearance(model.appearance)
        }
        .sheet(item: $confirmingUndo) { confirming in
            RoutingFixConfirmSheet(title: "Undo Set-Up", action: "Put Back", placement: Self.noReturnPlacement,
                                   confirmation: confirming.confirmation, question: confirming.question,
                                   intro: [RoutingFix.UndoConfirmation.explanation]) {
                confirmingUndo = nil
                busy = true
                Task {
                    await fix.undo(confirming)
                    outcome = await model.routingCheckNow(keepingSignalOf: outcome)
                    busy = false
                }
            }
            .showRecorderAppearance(model.appearance)
        }
    }

    /// On the Mac a confirmation action is the Return key's: once a sheet asks which Mixer this is, a stray Return must
    /// never write.
    private static var noReturnPlacement: ToolbarItemPlacement {
        #if os(macOS)
        .destructiveAction
        #else
        .confirmationAction
        #endif
    }

    /// The last two USB Channels of the standard routing (#1400): on the X Air the inputs there or the main mix, which
    /// the check and "Set it up for recording" both follow; on the X32 only the inputs, said in a plain line (#1406).
    @ViewBuilder
    private func lastTwo(_ current: USBSendRouting) -> some View {
        Section {
            switch current {
            case .xAir:
                Picker("USB 17-18", selection: Binding(
                    get: { model.routingLastTwo },
                    set: { choice in
                        model.routingLastTwo = choice
                        Task { outcome = await model.routingCheckNow(keepingSignalOf: outcome) }
                    }
                )) {
                    Text("Aux in L/R").tag(LastTwoUSBChannels.inputs)
                    Text("Main mix L/R").tag(LastTwoUSBChannels.mainMix)
                }
            case .x32:
                Text(RoutingCheck.x32MainMixNote)
            }
        } footer: {
            Text("What the last two USB Channels record when the Mixer is set up for recording.")
        }
    }

    /// "Set it up for recording" and Undo (#1400). Never offered during a Take; the fix refuses one that starts while
    /// the confirm sheet is up, too.
    @ViewBuilder
    private func setUp(_ current: USBSendRouting, readOn connection: MixerConnection?) -> some View {
        let confirmation = connection.flatMap {
            RoutingFix.confirmation(for: current, connection: $0, lastTwo: RoutingCheck.lastTwo(model.routingLastTwo, for: current))
        }
        let offered = model.usbRoutingControl != nil && RoutingFix.offersSetUp(changes: confirmation?.changes, isRecording: recording)
        if offered || fix.hasUndoOrMessage {
            Section {
                if offered, let confirmation {
                    Button("Set It Up for Recording…") { confirming = confirmation }
                        .disabled(fix.isWriting || busy)
                }
                undoRows
            } footer: {
                if recording {
                    Text("Not during a Take.")
                } else if offered {
                    Text("Writes the standard routing to the Mixer: each USB Channel from its own input, before the fader. You see every change first, and Undo puts it back.")
                }
            }
        }
    }

    /// Undo, and what the last set up or Undo did.
    @ViewBuilder
    private var undoRows: some View {
        if fix.canUndo {
            Button("Undo") {
                busy = true
                Task {
                    await fix.undo()
                    outcome = await model.routingCheckNow(keepingSignalOf: outcome)
                    busy = false
                    // The Mixer Link reconnected since the set up: the operator confirms the Mixer and the changes.
                    confirmingUndo = fix.undoConfirmation
                }
            }
            .disabled(fix.isWriting || busy || recording)
        }
        if fix.isWriting || busy {
            ProgressView("Talking to the Mixer…")
        } else if let message = fix.message {
            Text(message)
        }
    }

    @ViewBuilder
    private func findings(_ report: RoutingCheck.Report) -> some View {
        if RoutingCheck.allClear(report) != nil || !report.problems.isEmpty || !report.cantCheck.isEmpty {
            Section {
                if let clear = RoutingCheck.allClear(report) {
                    Label(clear, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
                ForEach(Array(report.problems.enumerated()), id: \.offset) { _, problem in
                    Label(problem.message, systemImage: "xmark.octagon.fill").labelStyle(FindingLabelStyle(color: .red))
                }
                ForEach(Array(report.cantCheck.enumerated()), id: \.offset) { _, line in
                    Label(line.message, systemImage: "questionmark.circle").labelStyle(FindingLabelStyle(color: .secondary))
                }
            }
        }
        if !report.notes.isEmpty {
            Section(RoutingCheck.notesHeading) {
                ForEach(Array(report.notes.enumerated()), id: \.offset) { _, note in
                    Label(note.message, systemImage: "info.circle").labelStyle(FindingLabelStyle(color: .secondary))
                }
            }
        }
    }

    private func channelRow(_ label: String, hadSignal: Bool?, note: String?) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                if let note { Text(note).font(.footnote).secondaryText() }
            }
            Spacer()
            if let hadSignal {
                Text(hadSignal ? "Signal" : "No signal").font(.subheadline).foregroundStyle(hadSignal ? Color.green : Color.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A finding's icon in its color, its words in the body color, so a red X doesn't make the sentence hard to read.
private struct FindingLabelStyle: LabelStyle {
    let color: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            configuration.icon.foregroundStyle(color).accessibilityHidden(true)
            configuration.title.fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Every change "Set it up for recording" will write, or Undo after a reconnect, shown before anything is written (#1400).
private struct RoutingFixConfirmSheet: View {
    let title: String
    /// The confirm button.
    let action: String
    var placement = ToolbarItemPlacement.confirmationAction
    let confirmation: RoutingFix.Confirmation
    /// What to answer before confirming; for a set up, only after a reconnect.
    var question: String?
    /// What to know before the changes; for a set up, only why the sheet opened again.
    var intro: [String] = []
    /// What Undo will put back (`RoutingFix.undoNote`); none for Undo itself.
    var note: String?
    let confirm: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if !intro.isEmpty {
                    Section {
                        if let question { Text(question).font(.headline) }
                        ForEach(intro, id: \.self) { Text($0) }
                    }
                }
                Section {
                    ForEach(confirmation.lines, id: \.self) { line in
                        Text(line).accessibilityLabel(line.replacingOccurrences(of: " → ", with: ", changes to "))
                    }
                } header: {
                    Text("Changes on \(confirmation.mixer)")
                } footer: {
                    if let note { Text(note) }
                }
            }
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: placement) { Button(action) { confirm() } }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 420)
        #endif
    }
}
