#if os(macOS)
import AppKit
import Recording
import SwiftUI

/// The app's delegate on the Mac.
///
/// Command-Q (or Quit from the Dock) during a Take asks "Stop the Take?" first, as closing the window does.
/// Keep Going cancels the quit; Stop Take ends the Take and quits (see `TakeSequencer.quitRequested`).
///
/// It also takes every incoming `showrecorder://` link, by answering the Get URL Apple Event itself
/// (`installLinkHandler`). SwiftUI's own handler answered each link with another WindowGroup window, even with the
/// delegate implementing `application(_:open:)` and the open window preferring every event (checked on a Mac,
/// stack #1445); a second window shares the model, shows the same Take and asks to stop it once per window. With
/// this handler in place SwiftUI never sees the link, so it opens no window for it.
final class QuitGuard: NSObject, NSApplicationDelegate {
    /// Set by the app once its model exists.
    @MainActor static weak var model: RecordScreenModel?
    /// The record window's scene id, for opening it again when a link comes in after it was closed.
    static let recordWindowID = "record"
    /// The record windows shown so far, tagged by `RecordWindowTag`. Weak, so a closed and released one drops out.
    @MainActor static let recordWindows = NSHashTable<NSWindow>.weakObjects()
    /// Opens the record window. Set when the first one appears, so it is nil while the app is still launching.
    @MainActor static var openRecordWindow: (() -> Void)?

    /// Before launch finishes, so a link that launches the app comes here too (AppKit delivers it after this).
    @MainActor
    func applicationWillFinishLaunching(_ notification: Notification) {
        installLinkHandler()
    }

    /// Again once launched, in case SwiftUI put its own handler back in between.
    @MainActor
    func applicationDidFinishLaunching(_ notification: Notification) {
        installLinkHandler()
    }

    /// Replaces whatever handler the Get URL Apple Event had (SwiftUI's), so links come only to `handleGetURL`.
    @MainActor
    private func installLinkHandler() {
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleGetURL(_:withReplyEvent:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    @objc private func handleGetURL(_ event: NSAppleEventDescriptor, withReplyEvent reply: NSAppleEventDescriptor) {
        let url = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue.flatMap { URL(string: $0) }
        MainActor.assumeIsolated { Self.open(url.map { [$0] } ?? []) }
    }

    /// Kept in case a link ever reaches the delegate this way: the same handling.
    @MainActor
    func application(_ application: NSApplication, open urls: [URL]) {
        Self.open(urls)
    }

    /// A `showrecorder://` link only brings ShowRecorder to the front (`IncomingLink`): it never starts, stops or arms
    /// a Take. The one record window comes forward (back up if minimized), and one opens only if none is left.
    @MainActor
    private static func open(_ urls: [URL]) {
        guard urls.contains(where: { IncomingLink.action(for: $0) == .bringToFront }) else { return }
        let application = NSApplication.shared
        application.unhide(nil)
        application.activate()
        let windows = application.windows
        let plan = IncomingLinkWindow.plan(
            windows: windows.map {
                IncomingLinkWindow.Window(
                    isRecordWindow: recordWindows.contains($0), isVisible: $0.isVisible,
                    isMiniaturized: $0.isMiniaturized)
            },
            recordWindowHasAppeared: openRecordWindow != nil)
        #if DEBUG
        // For checking on a Mac: log stream --predicate 'eventMessage CONTAINS "Incoming link"'
        NSLog("Incoming link: %@ windows, plan %@", "\(windows.count)", "\(plan)")
        #endif
        switch plan {
        case .reuse(let index, let deminiaturize):
            if deminiaturize { windows[index].deminiaturize(nil) }
            windows[index].makeKeyAndOrderFront(nil)
        case .create:
            openRecordWindow?()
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
