#if os(macOS)
import AppKit
import Recording
import SwiftUI
import os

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
    /// Opens the record window. Set by `RecordWindowCommands` when the menu bar is built, before any window exists, so
    /// a link can open the window even when the launch opened none.
    @MainActor static var openRecordWindow: (() -> Void)?
    /// A record window has appeared at least once this run, so the app is no longer launching.
    @MainActor static var recordWindowHasAppeared = false
    /// Launch has finished (`applicationDidFinishLaunching`).
    @MainActor private static var launched = false
    /// A link came in while the app was launching, and its check once launched is already queued.
    @MainActor private static var launchCheckQueued = false
    /// A record window was asked for and isn't tagged yet, so a second link opens no other one. Cleared when a record
    /// window is tagged, or after `createPendingTimeout` in case none ever comes.
    @MainActor private static var createPending = false
    @MainActor private static var createPendingRequest = 0
    private static let createPendingTimeout: Duration = .seconds(3)

    /// Before launch finishes, so a link that launches the app comes here too (AppKit delivers it after this).
    @MainActor
    func applicationWillFinishLaunching(_ notification: Notification) {
        installLinkHandler()
        linkLog("handler installed (will finish launching); log file \(LinkLogFile.url.path)")
    }

    /// Again once launched, in case SwiftUI put its own handler back in between.
    @MainActor
    func applicationDidFinishLaunching(_ notification: Notification) {
        installLinkHandler()
        Self.launched = true
        linkLog("handler installed (did finish launching); openWindow ready: \(Self.openRecordWindow != nil)")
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
        MainActor.assumeIsolated { Self.open(url.map { [$0] } ?? [], from: "Get URL Apple Event") }
    }

    /// Kept in case a link ever reaches the delegate this way: the same handling.
    @MainActor
    func application(_ application: NSApplication, open urls: [URL]) {
        Self.open(urls, from: "application(_:open:)")
    }

    /// A `showrecorder://` link only brings ShowRecorder to the front (`IncomingLink`): it never starts, stops or arms
    /// a Take. The one record window comes forward (back up if minimized), and one opens only if none is left.
    @MainActor
    private static func open(_ urls: [URL], from source: String) {
        linkLog("\(source): schemes \(urls.map { $0.scheme ?? "none" })")
        guard urls.contains(where: { IncomingLink.action(for: $0) == .bringToFront }) else {
            linkLog("not a showrecorder link: ignored")
            return
        }
        bringAppForward()
        let windows = NSApplication.shared.windows
        let plan = IncomingLinkWindow.plan(
            windows: snapshot(windows), recordWindowHasAppeared: recordWindowHasAppeared, createPending: createPending)
        linkLog("plan \(plan) (\(windows.count) windows, create pending \(createPending))")
        carryOut(plan, in: windows)
    }

    /// Activation is cooperative since macOS 14: the app comes to the front when the sender yields, as an app opening
    /// the link through NSWorkspace does; from a shell's `open` it may stay behind.
    @MainActor
    private static func bringAppForward() {
        NSApplication.shared.unhide(nil)
        NSRunningApplication.current.activate(options: [.activateAllWindows])
        NSApplication.shared.activate()
    }

    /// A link that launched the app. Such a launch opens no window of its own (AppKit sends Get URL instead of the
    /// open-app event, and SwiftUI never sees it), so its only window is one macOS restores from the last run, which
    /// comes up just after launch finishes; with none saved, nothing comes (stack #1445, seen on a Mac). So once launch
    /// has finished, the check waits up to a second for a restored window, then brings it forward, or opens one.
    @MainActor
    private static func queueLaunchCheck() {
        guard !launchCheckQueued else { return }
        launchCheckQueued = true
        Task { @MainActor in
            for _ in 0..<100 where !launched { try? await Task.sleep(for: .milliseconds(100)) }
            for _ in 0..<10 where !recordWindowUp { try? await Task.sleep(for: .milliseconds(100)) }
            launchCheckQueued = false
            bringAppForward()
            let windows = NSApplication.shared.windows
            let plan = IncomingLinkWindow.planAfterLaunch(windows: snapshot(windows), createPending: createPending)
            linkLog("after launch: plan \(plan) (\(windows.count) windows, active \(NSApplication.shared.isActive))")
            carryOut(plan, in: windows)
        }
    }

    @MainActor
    private static func carryOut(_ plan: IncomingLinkWindow.Plan, in windows: [NSWindow]) {
        switch plan {
        case .reuse(let index, let deminiaturize):
            if deminiaturize { windows[index].deminiaturize(nil) }
            windows[index].makeKeyAndOrderFront(nil)
            linkLog("reused the record window (deminiaturized: \(deminiaturize))")
        case .create:
            markCreatePending()
            if let openRecordWindow {
                linkLog("opening a record window with openWindow (window appeared before: \(recordWindowHasAppeared))")
                openRecordWindow()
            } else {
                // Not expected: the menu bar is built before any link is handled.
                openFirstRecordWindow()
            }
        case .waitForLaunch:
            queueLaunchCheck()
        case .waitForPendingWindow:
            linkLog("a record window is already being opened: opening no other")
        }
    }

    @MainActor
    private static func markCreatePending() {
        createPending = true
        createPendingRequest += 1
        let request = createPendingRequest
        Task { @MainActor in
            try? await Task.sleep(for: createPendingTimeout)
            guard createPending, createPendingRequest == request else { return }
            createPending = false
            linkLog("no record window came within \(createPendingTimeout): no longer pending")
        }
    }

    /// `RecordWindowTag` saw a new record window: one asked for has arrived. Pending until it is on screen, so a link
    /// in between doesn't take it for closed and open another.
    @MainActor
    static func recordWindowArrived(_ window: NSWindow) {
        Task { @MainActor [weak window] in
            for _ in 0..<20 where window?.isVisible == false { try? await Task.sleep(for: .milliseconds(100)) }
            createPending = false
        }
    }

    /// Last resort, if `RecordWindowCommands` never gave an `openWindow`: ask SwiftUI to reopen the app, then try New
    /// Window's action. On a Mac neither opened a window at launch (a1d2038d, stack #1445), so this mostly logs why.
    @MainActor
    private static func openFirstRecordWindow() {
        linkLog("no record window yet: asking SwiftUI to reopen the app")
        let app = NSApplication.shared
        _ = app.delegate?.applicationShouldHandleReopen?(app, hasVisibleWindows: false)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            if recordWindowUp {
                linkLog("reopen opened the record window")
                return
            }
            linkLog("reopen opened nothing: sending newWindowForTab")
            let sent = app.sendAction(#selector(NSResponder.newWindowForTab(_:)), to: nil, from: nil)
            try? await Task.sleep(for: .milliseconds(500))
            linkLog("newWindowForTab sent: \(sent); record window now: \(recordWindowUp)")
        }
    }

    /// A tagged record window is on screen or minimized.
    @MainActor
    private static var recordWindowUp: Bool {
        recordWindows.allObjects.contains { $0.isVisible || $0.isMiniaturized }
    }

    @MainActor
    private static func snapshot(_ windows: [NSWindow]) -> [IncomingLinkWindow.Window] {
        windows.map {
            IncomingLinkWindow.Window(
                isRecordWindow: recordWindows.contains($0), isVisible: $0.isVisible, isMiniaturized: $0.isMiniaturized)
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
///
/// It tags from `viewDidMoveToWindow`, which AppKit calls whenever the view joins a window. Reading `view.window` once
/// on the next run loop turn missed it when the view wasn't in its window yet: 2 cold launches in 10 left the record
/// window untagged, and the next link took it for closed and opened a second one (stack #1445, 07a155bb on a Mac).
struct RecordWindowTag: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { TaggingView() }

    func updateNSView(_ view: NSView, context: Context) {
        Self.tag(view.window)
    }

    final class TaggingView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            RecordWindowTag.tag(window)
        }
    }

    @MainActor fileprivate static func tag(_ window: NSWindow?) {
        guard let window, !QuitGuard.recordWindows.contains(window) else { return }
        QuitGuard.recordWindows.add(window)
        QuitGuard.recordWindowArrived(window)
        linkLog("record window tagged (\(QuitGuard.recordWindows.allObjects.count) so far)")
    }
}

/// Debug builds only: what happened to each incoming link and window, for checking on a Mac. In the unified log
/// (`log stream --predicate 'subsystem == "dev.ericdahl.ShowRecorder" AND category == "IncomingLink"' --level debug`)
/// and appended to `LinkLogFile.url`, in case the unified log drops it.
/// The message is an autoclosure, so a Release build never builds it.
@MainActor func linkLog(_ message: @autoclosure () -> String) {
    #if DEBUG
    let message = message()
    Logger(subsystem: "dev.ericdahl.ShowRecorder", category: "IncomingLink").notice("\(message, privacy: .public)")
    LinkLogFile.append(message)
    #endif
}

enum LinkLogFile {
    /// In the app's temporary folder: for the sandboxed app,
    /// ~/Library/Containers/<bundle id>/Data/tmp/IncomingLink.log.
    static var url: URL { FileManager.default.temporaryDirectory.appendingPathComponent("IncomingLink.log") }

    static func append(_ message: String) {
        let stamp = Date().formatted(.iso8601)
        let line = Data("\(stamp) [\(ProcessInfo.processInfo.processIdentifier)] \(message)\n".utf8)
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: line)
        } else {
            try? line.write(to: url)
        }
    }
}
#endif

