/// Which window an incoming `showrecorder://` link brings forward on the Mac (stack #1445). There is one record window:
/// the link reuses it, brings it back up if it is minimized, and opens one only when none is left. Settings is never
/// taken for it. The app reads the windows, asks `plan`, and carries it out; the link itself still only brings the app
/// to the front (`IncomingLink`).
public enum IncomingLinkWindow {
    /// What the app knows about one of its windows when a link comes in.
    public struct Window: Equatable, Sendable {
        /// The record screen's window, as opposed to Settings or an alert.
        public var isRecordWindow: Bool
        public var isVisible: Bool
        public var isMiniaturized: Bool

        public init(isRecordWindow: Bool, isVisible: Bool, isMiniaturized: Bool) {
            self.isRecordWindow = isRecordWindow
            self.isVisible = isVisible
            self.isMiniaturized = isMiniaturized
        }
    }

    public enum Plan: Equatable, Sendable {
        /// Bring this window (an index into the list given) to the front, first deminiaturizing it if asked.
        case reuse(index: Int, deminiaturize: Bool)
        /// No record window is left (it was closed): open the one record window.
        case create
        /// The app is still launching and its first record window isn't up yet: the launch opens it, so open none.
        case waitForLaunch
        /// A record window is already being opened (an earlier link's `create`): open no second one.
        case waitForPendingWindow
    }

    /// A record window that is neither visible nor minimized has been closed: SwiftUI may keep it in the window list,
    /// but bringing it back would show an empty shell, so it counts as gone. `createPending`: the app asked for a
    /// record window and it isn't up yet.
    public static func plan(windows: [Window], recordWindowHasAppeared: Bool, createPending: Bool = false) -> Plan {
        guard recordWindowHasAppeared else { return .waitForLaunch }
        if let open = windows.firstIndex(where: { $0.isRecordWindow && $0.isVisible && !$0.isMiniaturized }) {
            return .reuse(index: open, deminiaturize: false)
        }
        if let minimized = windows.firstIndex(where: { $0.isRecordWindow && $0.isMiniaturized }) {
            return .reuse(index: minimized, deminiaturize: true)
        }
        return createPending ? .waitForPendingWindow : .create
    }

    /// A link that launched the app, checked again once launch has finished: a launch for a link sometimes opens no
    /// window (seen on a Mac, stack #1445), so with no record window up the link opens one. Never waits for launch.
    public static func planAfterLaunch(windows: [Window], createPending: Bool = false) -> Plan {
        plan(windows: windows, recordWindowHasAppeared: true, createPending: createPending)
    }
}
