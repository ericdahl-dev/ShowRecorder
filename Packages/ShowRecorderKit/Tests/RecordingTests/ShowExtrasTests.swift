import Destinations
import Foundation
import Synchronization
@testable import Recording
import Testing

/// `ShowExtras`, the one place that decides when a Show's extras (the Show report and the Reaper project) are brought up
/// to date (#1325): the rule, which Copies, and the writing off the main thread, one rewrite at a time.
@MainActor
@Suite("A Show's extras")
struct ShowExtrasTests {
    let root = FileManager.default.temporaryDirectory.appending(path: "ShowExtrasTests-\(UUID().uuidString)")
    let name = "2026-10-06 Show"
    var device: URL { root.appending(path: "Device/\(name)") }
    var drive: URL { root.appending(path: "Drive/\(name)") }

    enum Skip: String, CaseIterable, Sendable { case none, drive, device, both }

    @Test("Every Copy but the ones skipped (a Copy Stop gave up on, #673), the Device first", arguments: Skip.allCases)
    func copies(skip: Skip) {
        let show = Show(name: name, folder: device, driveFolder: drive, takeCount: 2)
        let skipped: Set<DestinationKind> = switch skip {
        case .none: []
        case .drive: [.drive]
        case .device: [.device]
        case .both: [.device, .drive]
        }
        let expected: [URL] = switch skip {
        case .none: [device, drive]
        case .drive: [device]
        case .device: [drive]
        case .both: []
        }
        #expect(ShowExtras.copies(of: show, skipping: skipped).map(\.folder) == expected)
    }

    @Test("A Device only Show has one Copy, and no Show has none")
    func copiesWithoutDrive() {
        #expect(ShowExtras.copies(of: Show(name: name, folder: device, takeCount: 1), skipping: []).map(\.folder) == [device])
        #expect(ShowExtras.copies(of: nil, skipping: []).isEmpty)
    }

    @Test("Each rewrite runs off the main thread, one at a time, in the order asked for")
    func offMainOneAtATime() async {
        let extras = ShowExtras()
        // Room for a loaded CI runner: the order is checked here, not the wait limit.
        extras.waitLimit = .seconds(60)
        let log = Mutex<(onMain: [Bool], order: [String], running: Int, overlapped: Bool)>(([], [], 0, false))
        extras.write = { copy, _ in
            log.withLock {
                $0.onMain.append(Thread.isMainThread)
                $0.running += 1
                if $0.running > 1 { $0.overlapped = true }
            }
            Thread.sleep(forTimeInterval: 0.05)
            log.withLock {
                $0.order.append(copy.folder.lastPathComponent)
                $0.running -= 1
            }
        }
        extras.refresh([Show(name: "A", folder: root.appending(path: "A"), takeCount: 1)], allowed: true)
        extras.refresh([Show(name: "B", folder: root.appending(path: "B"), takeCount: 1)], allowed: false)
        await extras.wait()

        let seen = log.withLock { $0 }
        #expect(seen.order == ["A", "B"])
        #expect(!seen.onMain.contains(true), "a rewrite ran on the main thread")
        #expect(!seen.overlapped, "two rewrites overlapped")
    }

    @Test("A rewrite that hangs on a Drive holds the next only for the wait limit")
    func hungRewriteHoldsTheNextOnlyAWhile() async throws {
        let extras = ShowExtras()
        extras.waitLimit = .milliseconds(200)
        let gate = DispatchSemaphore(value: 0)
        defer { gate.signal() }
        let calls = Mutex(0)
        extras.write = { _, _ in
            let call = calls.withLock { $0 += 1; return $0 }
            if call == 1 { gate.wait() }
        }
        let copy = Show(name: name, folder: device, takeCount: 1)
        extras.refresh([copy], allowed: true)
        extras.refresh([copy], allowed: true)
        await extras.wait()
        // Generous for a loaded CI runner, where the whole suite can stall for 20 seconds: the 200 ms limit is what is checked.
        let deadline = ContinuousClock.now + .seconds(60)
        while calls.withLock({ $0 }) < 2, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        #expect(calls.withLock { $0 } == 2, "the second rewrite waited for the hung one")
    }

    @Test("Delete from iPhone's rewrite runs off the main thread, without waiting for other rewrites")
    func refreshNowDoesNotWait() async {
        let extras = ShowExtras()
        extras.waitLimit = .seconds(30)
        let gate = DispatchSemaphore(value: 0)
        let calls = Mutex<[(folder: URL, onMain: Bool)]>([])
        let drive = drive, device = device
        extras.write = { copy, _ in
            calls.withLock { $0.append((copy.folder, Thread.isMainThread)) }
            if copy.folder == drive { gate.wait() }
        }
        extras.refresh([Show(name: name, folder: drive, takeCount: 1)], allowed: true)
        await extras.refreshNow(showFolder: device, allowed: false)
        gate.signal()
        await extras.wait()

        let seen = calls.withLock { $0 }
        #expect(seen.contains { $0.folder == device && !$0.onMain })
    }
}
