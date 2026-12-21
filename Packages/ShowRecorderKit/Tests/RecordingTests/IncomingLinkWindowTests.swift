import Recording
import Testing

/// On the Mac a `showrecorder://` link reuses the one record window (stack #1445): it never opens a second one while a
/// record window is up or minimized, never mistakes Settings for it, and opens one only when none is left.
@Suite("Which window an incoming link brings forward")
struct IncomingLinkWindowTests {
    private typealias Window = IncomingLinkWindow.Window

    private let record = Window(isRecordWindow: true, isVisible: true, isMiniaturized: false)
    private let minimized = Window(isRecordWindow: true, isVisible: false, isMiniaturized: true)
    /// A record window after Close: SwiftUI can keep it in the window list, neither visible nor minimized. Bringing it
    /// back would show an empty shell.
    private let closed = Window(isRecordWindow: true, isVisible: false, isMiniaturized: false)
    private let settings = Window(isRecordWindow: false, isVisible: true, isMiniaturized: false)

    private func plan(_ windows: [Window], appeared: Bool = true) -> IncomingLinkWindow.Plan {
        IncomingLinkWindow.plan(windows: windows, recordWindowHasAppeared: appeared)
    }

    @Test("At launch, before the first record window is up, the link only waits: the launch opens the one window")
    func coldLaunch() {
        #expect(plan([], appeared: false) == .waitForLaunch)
        #expect(plan([settings], appeared: false) == .waitForLaunch)
    }

    @Test("An open record window is reused")
    func reuseOpen() {
        #expect(plan([record]) == .reuse(index: 0, deminiaturize: false))
    }

    @Test("A minimized record window comes back up and is reused")
    func reuseMinimized() {
        #expect(plan([minimized]) == .reuse(index: 0, deminiaturize: true))
    }

    @Test("With the record window closed, the link opens one")
    func createWhenClosed() {
        #expect(plan([]) == .create)
        #expect(plan([closed]) == .create)
    }

    @Test("Settings in front is not the record window: the record window behind it is reused")
    func settingsInFront() {
        #expect(plan([settings, record]) == .reuse(index: 1, deminiaturize: false))
        #expect(plan([settings, minimized]) == .reuse(index: 1, deminiaturize: true))
    }

    @Test("Settings alone, with the record window closed, gets a new record window, not Settings")
    func settingsOnly() {
        #expect(plan([settings]) == .create)
        #expect(plan([settings, closed]) == .create)
    }

    @Test("An open record window is preferred to a minimized or closed one")
    func preferOpen() {
        #expect(plan([closed, minimized, record]) == .reuse(index: 2, deminiaturize: false))
        #expect(plan([closed, minimized]) == .reuse(index: 1, deminiaturize: true))
    }

    @Test("Once a link-launched app has finished launching, no record window means open one: the launch may skip it")
    func afterLaunchNoWindow() {
        #expect(IncomingLinkWindow.planAfterLaunch(windows: []) == .create)
        #expect(IncomingLinkWindow.planAfterLaunch(windows: [settings]) == .create)
        #expect(IncomingLinkWindow.planAfterLaunch(windows: [closed]) == .create)
    }

    @Test("Once launched with the record window up, the link reuses it and opens no second one")
    func afterLaunchWindowUp() {
        #expect(IncomingLinkWindow.planAfterLaunch(windows: [record]) == .reuse(index: 0, deminiaturize: false))
        #expect(IncomingLinkWindow.planAfterLaunch(windows: [settings, record]) == .reuse(index: 1, deminiaturize: false))
    }

    @Test("While a record window is being opened, a second link waits for it instead of opening another")
    func createPendingWaits() {
        #expect(IncomingLinkWindow.plan(windows: [], recordWindowHasAppeared: true, createPending: true) == .waitForPendingWindow)
        #expect(IncomingLinkWindow.plan(windows: [settings, closed], recordWindowHasAppeared: true, createPending: true)
            == .waitForPendingWindow)
        #expect(IncomingLinkWindow.planAfterLaunch(windows: [], createPending: true) == .waitForPendingWindow)
    }

    @Test("Once the pending window is up it is reused like any other")
    func createPendingReusesWindow() {
        #expect(IncomingLinkWindow.plan(windows: [record], recordWindowHasAppeared: true, createPending: true)
            == .reuse(index: 0, deminiaturize: false))
        #expect(IncomingLinkWindow.planAfterLaunch(windows: [minimized], createPending: true) == .reuse(index: 0, deminiaturize: true))
    }

    @Test("Still launching beats a pending window: the launch opens the window")
    func launchingWithPending() {
        #expect(IncomingLinkWindow.plan(windows: [], recordWindowHasAppeared: false, createPending: true) == .waitForLaunch)
    }

    @Test("A minimized window is brought back up even if AppKit also reports it visible")
    func minimizedAndVisible() {
        let both = Window(isRecordWindow: true, isVisible: true, isMiniaturized: true)
        #expect(plan([both]) == .reuse(index: 0, deminiaturize: true))
    }
}
