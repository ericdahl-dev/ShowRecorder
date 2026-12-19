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
                if !running, let failed = steps.first(where: { !$0.passed }) {
                    Section { Text("Fix \(title(failed.kind)) and run it again.").font(.headline) }
                } else if !running, !steps.isEmpty {
                    Section { Text("Everything checked out. The rig is ready.").font(.headline) }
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
                    Image(systemName: step.passed ? "checkmark.circle.fill" : "xmark.octagon.fill")
                        .foregroundStyle(step.passed ? .green : .red)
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
        .accessibilityValue(step.map { "\($0.passed ? "Passed" : "Failed"). \($0.message)" } ?? (Soundcheck.isChecking(kind, current: current) ? "Checking" : "Not checked yet"))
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
    @State private var confirming: Confirming?

    struct Confirming: Identifiable {
        let current: USBSendRouting
        let changes: USBSendRouting
        var id: Int { 0 }
    }

    private var fix: RoutingFix { model.routingFix }
    private var recording: Bool { model.recorder.isRecording }

    var body: some View {
        List {
            Section { Text(RoutingCheck.explanation) }
            if let outcome {
                if let report = outcome.report {
                    findings(report)
                    if case .routing(let current) = outcome.reading {
                        lastTwo(current)
                        setUp(current)
                    }
                    Section("USB Channels") {
                        ForEach(report.rows) { row in
                            channelRow(row.label, hadSignal: row.hadSignal, note: row.isEmptySocket ? "This model has no such input" : nil)
                        }
                    }
                } else {
                    Section {
                        if let message = RoutingCheck.fallbackMessage(outcome.reading) { Text(message) }
                        Link("Recording Guide", destination: model.routingGuideURL)
                    }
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
        .task { if outcome == nil { outcome = await model.routingCheckNow() } }
        .sheet(item: $confirming) { confirming in
            RoutingFixConfirmSheet(lines: RoutingFix.changeLines(confirming.changes, from: confirming.current), mixer: model.linkedMixer) {
                self.confirming = nil
                Task {
                    await fix.setUp(from: confirming.current, lastTwo: RoutingCheck.lastTwo(model.routingLastTwo, for: confirming.current))
                    outcome = await model.routingCheckNow(keepingSignalOf: outcome)
                }
            }
            .showRecorderAppearance(model.appearance)
        }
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
    private func setUp(_ current: USBSendRouting) -> some View {
        let changes = RoutingFix.changes(to: current, lastTwo: RoutingCheck.lastTwo(model.routingLastTwo, for: current))
        let offered = model.usbRoutingControl != nil && RoutingFix.offersSetUp(changes: changes, isRecording: recording)
        if offered || fix.canUndo || fix.message != nil {
            Section {
                if offered, let changes {
                    Button("Set It Up for Recording…") { confirming = Confirming(current: current, changes: changes) }
                        .disabled(fix.isWriting)
                }
                if fix.canUndo {
                    Button("Undo") {
                        Task {
                            await fix.undo()
                            outcome = await model.routingCheckNow(keepingSignalOf: outcome)
                        }
                    }
                    .disabled(fix.isWriting || recording)
                }
                if fix.isWriting { ProgressView("Writing to the Mixer…") }
                if let message = fix.message { Text(message) }
            } footer: {
                if recording {
                    Text("Not during a Take.")
                } else if offered {
                    Text("Writes the standard routing to the Mixer: each USB Channel from its own input, before the fader. You see every change first, and Undo puts it back.")
                }
            }
        }
    }

    @ViewBuilder
    private func findings(_ report: RoutingCheck.Report) -> some View {
        Section {
            if report.isFine {
                Label("Every USB Channel carries one input, taken before the fader.", systemImage: "checkmark.circle.fill")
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

/// Every change "Set it up for recording" will write, shown before anything is written (#1400).
private struct RoutingFixConfirmSheet: View {
    let lines: [String]
    let mixer: String?
    let confirm: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(lines, id: \.self) { Text($0) }
                } header: {
                    Text(mixer.map { "Changes on \($0)" } ?? "Changes on the Mixer")
                } footer: {
                    Text("Undo puts the routing back as it is now.")
                }
            }
            .navigationTitle("Set Up for Recording")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Set Up") { confirm() } }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 420)
        #endif
    }
}
