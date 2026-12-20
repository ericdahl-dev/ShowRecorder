import MixerLink
import Recording
import SwiftUI

/// Under AppTests (#679) the app is only the tests' host: a bare window and nothing else, so no model, audio,
/// Mixer discovery, Mixer Link, StoreKit or Drive moves, and no `QuitGuard`. Debug only: AppTests run Debug, and a
/// shipped build has no test host.
@main
@MainActor
enum ShowRecorderMain {
    static func main() {
        #if DEBUG
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            TestHostApp.main()
            return
        }
        #endif
        // The WING family (#417) is offered only where its rule allows; elsewhere nothing asks for a WING.
        MixerFamily.offersWing = WingAvailability.isAvailableInThisBuild
        ShowRecorderApp.main()
    }
}

#if DEBUG
private struct TestHostApp: App {
    var body: some Scene { WindowGroup { EmptyView() } }
}
#endif

struct ShowRecorderApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(QuitGuard.self) private var quitGuard
    #endif
    /// Owned here so the record screen and the Mac Settings scene share one model.
    @State private var model = RecordScreenModel()

    var body: some Scene {
        windowScene
            .commands { takeCommands }
        #if os(macOS)
        Settings {
            SettingsView(model: model)
                .frame(width: 520, height: 520)
                .showRecorderAppearance(model.appearance)
        }
        #endif
    }

    /// The Take menu: the one place for the shortcuts (Mac menu bar, and the iPad shortcut list). Stop asks first,
    /// like the Stop button. Marker is Shift-Command-M because Command-M is Minimize on the Mac.
    @CommandsBuilder private var takeCommands: some Commands {
        #if os(macOS)
        CommandGroup(replacing: .newItem) {}
        #endif
        CommandMenu("Take") {
            Button("Record") { model.record() }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(!model.recorder.isReady || model.takeBusy)
            Button("Stop Take…") { model.confirmingStop = true }
                .keyboardShortcut(".", modifiers: .command)
                .disabled(!model.recorder.isRecording)
            Button("Add Marker") { model.sequencer.addMarker() }
                .keyboardShortcut("m", modifiers: [.command, .shift])
                .disabled(!model.recorder.isRecording)
        }
    }

    private var windowScene: some Scene {
        #if os(macOS)
        // One window: a second one would share this model, and closing it would stand down the recorder, so File >
        // New Window is removed (see `takeCommands`).
        WindowGroup {
            RecordScreen(model: model)
                .showRecorderAppearance(model.appearance)
                // Crash reports and usage (ADR 0007): once per run.
                .task { await AppTelemetry.launch() }
                .onAppear {
                    QuitGuard.model = model
                    // `-screenshotWindow` (Debug only): a 1280 x 800 window, title bar included, which captures at
                    // 2560 x 1600 on a Retina display, one of the Mac App Store's 16:10 sizes (2880 x 1800 needs a taller screen).
                    if launchFlag("-screenshotWindow") {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                            for window in NSApplication.shared.windows where window.isVisible && window.title == "ShowRecorder" {
                                // On a Retina screen when there is one, so it captures at 2x.
                                let screen = NSScreen.screens.first { $0.backingScaleFactor >= 2 } ?? window.screen
                                let origin = screen?.visibleFrame.origin ?? .zero
                                window.setFrame(NSRect(x: origin.x + 20, y: origin.y + 20, width: 1280, height: 800), display: true)
                            }
                        }
                    }
                }
                .incomingLinks()
        }
        // A `showrecorder://` link must never open a second window: the open window takes it (its view prefers every
        // event, see `incomingLinks`), and the scene takes it only when no window is open, so the link opens the one
        // window. Without this, a WindowGroup can answer a link with a new window.
        .handlesExternalEvents(matching: ["*"])
        .defaultSize(width: 1100, height: 720)
        #else
        WindowGroup {
            RecordScreen(model: model)
                .showRecorderAppearance(model.appearance)
                // Crash reports and usage (ADR 0007): once per run.
                .task { await AppTelemetry.launch() }
                .incomingLinks()
        }
        .handlesExternalEvents(matching: ["*"])
        #endif
    }
}

private extension View {
    /// Incoming `showrecorder://` links (Eric, 2026-12-19) only bring ShowRecorder to the front. `IncomingLink` reads
    /// no path or query, so a link never starts, stops or arms a Take, changes a setting or touches a file. The window
    /// showing this view claims every link, so an open window takes it rather than a new one.
    func incomingLinks() -> some View {
        handlesExternalEvents(preferring: ["*"], allowing: ["*"])
            .onOpenURL { url in
                switch IncomingLink.action(for: url) {
                case .bringToFront:
                    #if os(macOS)
                    // Opening the link activates the app; a minimized window also comes back up.
                    NSApplication.shared.activate()
                    for window in NSApplication.shared.windows where window.isMiniaturized && window.canBecomeMain {
                        window.deminiaturize(nil)
                    }
                    #endif
                // iOS brings the app forward itself.
                case .ignore:
                    break
                }
            }
    }
}
