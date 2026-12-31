import Foundation
@testable import Recording
import Testing

/// Find Mixers' one automatic retry (#1470): an empty search retries once, a short pause later, when the Local Network
/// prompt was likely just shown: the first search of this install, or the app left the front during the search.
@Suite("Find Mixers: retry once after the Local Network prompt")
@MainActor
struct FindMixersRetryTests {
    /// A fresh store for each test, as on a fresh install.
    static func freshStore() -> UserDefaults {
        let name = "FindMixersRetryTests.\(UUID().uuidString)"
        let store = UserDefaults(suiteName: name)!
        store.removePersistentDomain(forName: name)
        return store
    }

    /// A store where the first search has already run.
    static func usedStore() -> UserDefaults {
        let store = freshStore()
        store.set(true, forKey: FindMixersRetry.firstSearchDoneKey)
        return store
    }

    /// Scans that answer from a script, one result per scan, and count how often they ran and paused.
    @MainActor
    final class Script {
        var results: [[String]]
        /// The blocked-replies note each scan gives with its result; none past the end.
        var blockedNotes: [String?]
        var scans = 0
        var pauses = 0
        /// Runs during each scan, before it answers: the test's way to move the app away from the front and back.
        var duringScan: @MainActor (Int) -> Void = { _ in }

        init(_ results: [[String]], blockedNotes: [String?] = []) {
            self.results = results
            self.blockedNotes = blockedNotes
        }

        func scan() -> (found: [String], repliesBlockedNote: String?) {
            scans += 1
            duringScan(scans)
            return (results.isEmpty ? [] : results.removeFirst(), blockedNotes.isEmpty ? nil : blockedNotes.removeFirst())
        }
    }

    func search(_ script: Script, store: UserDefaults, front: FindMixersFront = FindMixersFront()) async
        -> FindMixersRetry.Outcome<String> {
        await FindMixersRetry.search(store: store, front: front, pause: { script.pauses += 1 }, scan: { script.scan() })
    }

    @Test("First search of an install finds nothing, then the retry finds the Mixer")
    func firstInstallRetryFinds() async {
        let script = Script([[], ["XR18"]])
        let outcome = await search(script, store: Self.freshStore())
        #expect(outcome.found == ["XR18"])
        #expect(outcome.scans == 2)
        #expect(outcome.retried)
        #expect(script.pauses == 1)
    }

    @Test("Not the first search, and the app stayed at the front: an empty search does not retry")
    func notFirstEmptyNoRetry() async {
        let script = Script([[], ["XR18"]])
        let outcome = await search(script, store: Self.usedStore())
        #expect(outcome.found.isEmpty)
        #expect(outcome.scans == 1)
        #expect(!outcome.retried)
        #expect(script.pauses == 0)
    }

    @Test("A search that finds a Mixer never retries, even the first")
    func foundNoRetry() async {
        let script = Script([["XR18"]])
        let outcome = await search(script, store: Self.freshStore())
        #expect(outcome.found == ["XR18"])
        #expect(outcome.scans == 1)
        #expect(script.pauses == 0)
    }

    @Test("The retry also finds nothing: the search ends empty, so Find Mixers shows its note")
    func retryAlsoEmpty() async {
        let script = Script([[], []])
        let outcome = await search(script, store: Self.freshStore())
        #expect(outcome.found.isEmpty)
        #expect(outcome.scans == 2)
        #expect(outcome.retried)
    }

    @Test("The app left the front and came back during a later search: it retries once")
    func cameToFrontMidSearch() async {
        let front = FindMixersFront()
        let script = Script([[], ["XR18"]])
        script.duringScan = { scan in
            if scan == 1 {
                front.update(isFront: false)
                front.update(isFront: true)
            }
        }
        let outcome = await search(script, store: Self.usedStore(), front: front)
        #expect(outcome.found == ["XR18"])
        #expect(outcome.scans == 2)
        #expect(script.pauses == 1)
    }

    /// Yields until `front` holds a waiting search. Bounded, so a broken wait fails the test instead of hanging it.
    func untilWaiting(_ front: FindMixersFront) async -> Bool {
        for _ in 0..<10_000 where front.waitingCount == 0 { await Task.yield() }
        return front.waitingCount > 0
    }

    @Test("Still away when the search ends: no retry while away; once at the front, it pauses, then scans")
    func waitsForFrontBeforeRetry() async {
        let front = FindMixersFront()
        let script = Script([[], ["XR18"]])
        var frontAtPause: Bool?
        script.duringScan = { scan in
            if scan == 1 { front.update(isFront: false) }
        }
        let search = Task {
            await FindMixersRetry.search(store: Self.usedStore(), front: front, pause: {
                frontAtPause = front.isFront
                script.pauses += 1
            }, scan: { script.scan() })
        }
        #expect(await untilWaiting(front))
        #expect(script.scans == 1)
        #expect(script.pauses == 0)
        front.update(isFront: true)
        let outcome = await search.value
        #expect(frontAtPause == true)
        #expect(outcome.found == ["XR18"])
        #expect(outcome.scans == 2)
        #expect(front.waitingCount == 0)
    }

    @Test("Find Mixers left the screen while the app was away: the wait is released, no retry, the first result stands")
    func cancelWaitingEndsSearch() async {
        let front = FindMixersFront()
        let script = Script([[], ["XR18"]])
        script.duringScan = { scan in
            if scan == 1 { front.update(isFront: false) }
        }
        let search = Task {
            await FindMixersRetry.search(store: Self.freshStore(), front: front, pause: { script.pauses += 1 },
                                         scan: { script.scan() })
        }
        #expect(await untilWaiting(front))
        front.cancelWaiting()
        let outcome = await search.value
        #expect(outcome.found.isEmpty)
        #expect(outcome.scans == 1)
        #expect(!outcome.retried)
        #expect(script.scans == 1)
        #expect(script.pauses == 0)
        #expect(front.waitingCount == 0)
    }

    @Test("Releasing with no search waiting does nothing: the next search still retries as usual")
    func cancelWaitingWithNoWaiter() async {
        let front = FindMixersFront()
        front.cancelWaiting()
        let script = Script([[], ["XR18"]])
        let outcome = await search(script, store: Self.freshStore(), front: front)
        #expect(outcome.scans == 2)
        #expect(outcome.found == ["XR18"])
    }

    @Test("Only one retry: the app leaving the front during the retry itself does not retry again")
    func onlyOneRetryPerSearch() async {
        let front = FindMixersFront()
        let script = Script([[], [], ["XR18"]])
        script.duringScan = { _ in
            front.update(isFront: false)
            front.update(isFront: true)
        }
        let outcome = await search(script, store: Self.freshStore(), front: front)
        #expect(outcome.scans == 2)
        #expect(outcome.found.isEmpty)
        #expect(script.pauses == 1)
    }

    @Test("Only one retry, ever, for the first search: the next empty search of the install does not retry")
    func firstInstallTriggerOnce() async {
        let store = Self.freshStore()
        let first = Script([[], []])
        _ = await search(first, store: store)
        #expect(first.scans == 2)
        #expect(store.bool(forKey: FindMixersRetry.firstSearchDoneKey))

        let second = Script([[], ["XR18"]])
        let outcome = await search(second, store: store)
        #expect(second.scans == 1)
        #expect(outcome.found.isEmpty)
    }

    @Test("The first search is marked done even when it finds a Mixer at once")
    func firstSearchMarkedWhenFound() async {
        let store = Self.freshStore()
        _ = await search(Script([["XR18"]]), store: store)
        #expect(store.bool(forKey: FindMixersRetry.firstSearchDoneKey))
    }

    @Test("Leaving the front during one search does not carry over: the next search, with the app at the front, does not retry")
    func frontTriggerOncePerSearch() async {
        let front = FindMixersFront()
        let store = Self.usedStore()
        let first = Script([[], []])
        first.duringScan = { _ in
            front.update(isFront: false)
            front.update(isFront: true)
        }
        _ = await search(first, store: store, front: front)
        #expect(first.scans == 2)

        let second = Script([[], ["XR18"]])
        _ = await search(second, store: store, front: front)
        #expect(second.scans == 1)
    }

    // MARK: Blocked replies (ShowKit #119)

    @Test("One scan, its replies blocked: the search carries the note")
    func blockedWithoutRetry() async {
        let outcome = await search(Script([[]], blockedNotes: ["blocked"]), store: Self.usedStore())
        #expect(outcome.scans == 1)
        #expect(outcome.repliesBlockedNote == "blocked")
    }

    @Test("The retry's replies were blocked, the first scan's not: the search carries the retry's note")
    func blockedOnRetry() async {
        let outcome = await search(Script([[], []], blockedNotes: [nil, "blocked"]), store: Self.freshStore())
        #expect(outcome.scans == 2)
        #expect(outcome.repliesBlockedNote == "blocked")
    }

    @Test("The first scan was blocked, then the retry finds a Mixer: no note")
    func blockedThenFound() async {
        let outcome = await search(Script([[], ["XR18"]], blockedNotes: ["blocked", nil]), store: Self.freshStore())
        #expect(outcome.found == ["XR18"])
        #expect(outcome.repliesBlockedNote == nil)
    }

    @Test("The first scan was blocked, then the retry reads normally and finds nothing: no note")
    func blockedThenEmpty() async {
        let outcome = await search(Script([[], []], blockedNotes: ["blocked", nil]), store: Self.freshStore())
        #expect(outcome.scans == 2)
        #expect(outcome.repliesBlockedNote == nil)
    }

    @Test("Blocked, and Find Mixers left the screen before the retry: the first scan's note stands with its result")
    func blockedThenReleased() async {
        let front = FindMixersFront()
        let script = Script([[], ["XR18"]], blockedNotes: ["blocked", nil])
        script.duringScan = { _ in front.update(isFront: false) }
        let running = Task { await search(script, store: Self.usedStore(), front: front) }
        #expect(await untilWaiting(front))
        front.cancelWaiting()
        let outcome = await running.value
        #expect(outcome.scans == 1)
        #expect(outcome.repliesBlockedNote == "blocked")
    }

    @Test("The force-blocked flag, for the blocked-note screenshot, works in a Debug build only, never in Release")
    func forceBlockedDebugOnly() {
        let flag = FindMixersRetry.forceBlockedFlag
        #expect(flag == "-findMixersForceBlocked")
        #expect(LaunchFlags.isSet(flag, in: ["ShowRecorder", flag], isDebugBuild: true))
        #expect(!LaunchFlags.isSet(flag, in: ["ShowRecorder", flag], isDebugBuild: false))
    }

    @Test("The force-empty flag, for the empty-state screenshot, works in a Debug build only, never in Release")
    func forceEmptyDebugOnly() {
        let flag = FindMixersRetry.forceEmptyFlag
        #expect(flag == "-findMixersForceEmpty")
        #expect(LaunchFlags.isSet(flag, in: ["ShowRecorder", flag], isDebugBuild: true))
        #expect(!LaunchFlags.isSet(flag, in: ["ShowRecorder", flag], isDebugBuild: false))
        #expect(!LaunchFlags.isSet(flag, in: ["ShowRecorder"], isDebugBuild: true))
    }
}
