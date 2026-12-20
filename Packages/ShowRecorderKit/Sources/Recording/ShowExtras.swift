import Destinations
import Foundation
import ProjectExport
import ShowReport

/// A Show's extras, the Show report and the Reaper project (Pro, ADR 0004), and the one place that decides when they are
/// brought up to date after the Show's files change (#438, #1325). Every change reports here: deleting a Take or a Stem,
/// renaming a channel or a Marker, Stop, a Repair that finishes, a move and the launch's recoveries.
///
/// - The rule: each extra is written when the License allows it, or when it is already there, so a Free Show never gets
///   one it didn't have and a kept one never goes stale (`bringUpToDate`).
/// - Which Copies: every Copy of the Show but the ones skipped, such as a Copy Stop gave up on, whose Destination may be
///   hung (#673; `copies(of:skipping:)`).
/// - Where: off the main thread, one rewrite at a time, so a Drive that hangs can't block the UI and two rewrites never
///   overlap (#588; `refresh(_:allowed:)`). Deleters and renamers already run off the main thread and call the rule
///   directly.
@MainActor
final class ShowExtras {
    /// Brings one Copy's extras up to date by the rule. Tests replace it.
    var write: @Sendable (Show, _ allowed: Bool) -> Void = { copy, allowed in
        ShowExtras.bringUpToDate(showFolder: copy.folder, allowed: allowed)
    }
    /// How long a rewrite, or `wait()`, waits for an earlier rewrite before going on without it.
    var waitLimit: Duration = .seconds(10)
    private var task: Task<Void, Never>?

    /// The rule: rewrites the Show report and the Reaper project in `showFolder`, each when `allowed` (the License allows
    /// them), or when it is already there, so a kept report never shows stale names (#438). Blocking file work: call it
    /// off the main thread.
    nonisolated static func bringUpToDate(showFolder: URL, allowed: Bool) {
        let show = Show(name: showFolder.lastPathComponent, folder: showFolder, takeCount: 0)
        let fm = FileManager.default
        if allowed || fm.fileExists(atPath: showFolder.appending(path: ShowReport.htmlFileName).path) {
            try? ShowReport.write(showFolder: showFolder)
        }
        if allowed || fm.fileExists(atPath: showFolder.appending(path: "\(show.name).\(ReaperExporter().fileExtension)").path) {
            try? show.writeProjects()
        }
    }

    /// The Copies of `show` whose extras a change brings up to date, Device first: every one but those in `skipped`.
    nonisolated static func copies(of show: Show?, skipping skipped: Set<DestinationKind>) -> [Show] {
        let copies = show?.copies ?? [:]
        return DestinationKind.allCases.filter { !skipped.contains($0) }.compactMap { copies[$0] }
    }

    /// Brings `copies`' extras up to date off the main thread, after any earlier rewrite: one that hangs on a Drive holds
    /// this one only for `waitLimit`, since they all rewrite the same files.
    func refresh(_ copies: [Show], allowed: Bool) {
        let previous = task, write = write, limit = waitLimit
        task = Task {
            await waitBounded(previous, for: limit)
            await runOffPool { for copy in copies { write(copy, allowed) } }
        }
    }

    /// Brings one Show folder's extras up to date off the main thread and returns once that is done, without waiting for
    /// other rewrites: for a change whose own file work just ran, such as Delete from iPhone.
    func refreshNow(showFolder: URL, allowed: Bool) async {
        let write = write, copy = Show(name: showFolder.lastPathComponent, folder: showFolder, takeCount: 0)
        await runOffPool { write(copy, allowed) }
    }

    /// Waits for the rewrites asked for so far, for `waitLimit` at most.
    func wait() async {
        await waitBounded(task, for: waitLimit)
    }
}
