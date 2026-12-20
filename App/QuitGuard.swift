#if os(macOS)
import AppKit
import Recording
import SwiftUI

/// The app's delegate on the Mac.
///
/// Command-Q (or Quit from the Dock) during a Take asks "Stop the Take?" first, as closing the window does.
/// Keep Going cancels the quit; Stop Take ends the Take and quits (see `TakeSequencer.quitRequested`).
///
/// It also takes every incoming `showrecorder://` link (`application(_:open:)`). The intent: with the delegate
/// answering links, SwiftUI no longer hands them to the WindowGroup, which answered each one with another record
/// window (stack #1445; a second window shares the model, shows the same Take and asks to stop it once per window).
/// That rests on reported SwiftUI behavior, not on Apple's docs, so a real-Mac check of the stack confirms it.
final class QuitGuard: NSObject, NSApplicationDelegate {
    /// Set by the app once its model exists.
    @MainActor static weak var model: RecordScreenModel?
    /// The record window's scene id, for opening it again when a link comes in after it was closed.
    static let recordWindowID = "record"
    /// The record windows shown so far, tagged by `RecordWindowTag`. Weak, so a closed and released one drops out.
    @MainActor static let recordWindows = NSHashTable<NSWindow>.weakObjects()
    /// Opens the record window. Set when the first one appears, so it is nil while the app is still launching.
    @MainActor static var openRecordWindow: (() -> Void)?

    /// A `showrecorder://` link only brings ShowRecorder to the front (`IncomingLink`): it never starts, stops or arms
    /// a Take. The one record window comes forward (back up if minimized), and one opens only if none is left.
    @MainActor
    func application(_ application: NSApplication, open urls: [URL]) {
        guard urls.contains(where: { IncomingLink.action(for: $0) == .bringToFront }) else { return }
        application.unhide(nil)
        application.activate()
        let windows = application.windows
        let plan = IncomingLinkWindow.plan(
            windows: windows.map {
                IncomingLinkWindow.Window(
                    isRecordWindow: Self.recordWindows.contains($0), isVisible: $0.isVisible,
                    isMiniaturized: $0.isMiniaturized)
            },
            recordWindowHasAppeared: Self.openRecordWindow != nil)
        switch plan {
        case .reuse(let index, let deminiaturize):
            if deminiaturize { windows[index].deminiaturize(nil) }
            windows[index].makeKeyAndOrderFront(nil)
        case .create:
            Self.openRecordWindow?()
        case .waitForLaunch:
            // A link that launched the app: the launch opens the record window itself.
            break
        }
    }

    @MainActor
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model = Self.model, model.sequencer.quitRequested() == .askToStop else {
            return .terminateNow
        }
        // Stop was already pressed: nothing left to decide, so the app waits for the Stems to be written.
        if !model.recorder.isRecording {
            Task {
                await model.stop()
                sender.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        }
        let alert = NSAlert()
        alert.messageText = "Stop the Take?"
        alert.informativeText = "\(model.takeTitle) is still recording. Quitting ends it."
        alert.addButton(withTitle: "Keep Going")
        alert.addButton(withTitle: "Stop Take").hasDestructiveAction = true
        guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        // Quit waits for the Take to finish (Stems written), then replies.
        Task {
            await model.stop()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

/// Marks the window it sits in as the record window, so an incoming link can tell it from Settings.
struct RecordWindowTag: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { [weak view] in Self.tag(view?.window) }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async { [weak view] in Self.tag(view?.window) }
    }

    @MainActor private static func tag(_ window: NSWindow?) {
        guard let window else { return }
        QuitGuard.recordWindows.add(window)
    }
}
#endif
