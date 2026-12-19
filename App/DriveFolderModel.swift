import Destinations
import Recording
import SwiftUI
import Telemetry
import os

#if DEBUG
/// Whether the Drive folder was found on the Device's own volume (#992), in Debug builds only.
private let sharedVolumeLog = Logger(subsystem: "dev.ericdahl.ShowRecorder", category: "SharedVolume")
#endif

/// The Drive folder and the Device's free space, kept current by the record screen's model so the
/// status strip, Settings and the recorder all read the same state, whether or not Settings is open.
@MainActor
@Observable
final class DriveFolderModel {
    private(set) var status: DriveStatus = .notChosen {
        didSet { driveTelemetry.observe(status) }
    }
    /// Drive connected and lost (ADR 0007, #1026): it decides from each status read whether the Drive came or went.
    @ObservationIgnored private let driveTelemetry = DriveTelemetry(send: { AppTelemetry.shared.send($0) })
    private(set) var deviceAvailableBytes: Int64 = 0
    /// The Drive folder is on this iPhone's, iPad's or Mac's own volume, the Device Copy's (#992): Settings says so, and
    /// time left counts both Copies against that one free space. Always false where `SharedVolumeAvailability` is off.
    private(set) var sharesDeviceVolume = false
    /// Shared with the recorder, which opens the folder at record time.
    let store: DriveFolderStore
    /// A read of the Drive is under way (`refreshInBackground`).
    private var isRefreshing = false

    init(store: DriveFolderStore = DriveFolderStore()) {
        self.store = store
    }

    /// Bumped by every synchronous read, so a background read that began before it doesn't overwrite what it found.
    private var generation = 0

    /// The periodic re-read (#814). The Device's free space is read off the main actor every time, so its chip keeps
    /// counting down during a Take. The Drive is not asked during a Take (`busy`), when a Drive that is writing answers
    /// slowly and the recorder already knows how it is doing; between Takes it is asked on a thread of its own, one read at
    /// a time. What a read found is dropped if a newer one has been published meanwhile or a Take began (`stillIdle`).
    func refreshInBackground(whileBusy busy: Bool, stillIdle: @MainActor () -> Bool = { true }) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let started = generation
        // Where the Device Copy is written, so the two can't drift apart.
        let deviceFolder = Recorder.defaultDeviceFolder
        let device = await DriveFolderStore.onOwnThread { DriveFolderStore.availableBytes(forFolder: deviceFolder) }
        if started == generation { deviceAvailableBytes = device }
        guard !busy else { return }
        let found = await store.currentStatus()
        // Asking a volume which it is can be slow on a USB stick, so on a thread of its own like the status.
        let shares = await DriveFolderStore.onOwnThread { Self.sharesDeviceVolume(found, deviceFolder: deviceFolder) }
        guard started == generation, stillIdle() else { return }
        status = found
        sharesDeviceVolume = shares
    }

    func refresh() {
        generation += 1
        status = store.status()
        sharesDeviceVolume = Self.sharesDeviceVolume(status, deviceFolder: Recorder.defaultDeviceFolder)
        // Where the Device Copy is written, so the two can't drift apart.
        deviceAvailableBytes = DriveFolderStore.availableBytes(forFolder: Recorder.defaultDeviceFolder)
    }

    /// Whether an available Drive's folder is on the volume the Device Copy is written to (#992). An external drive, a
    /// cloud folder the system can't place, or the rule off: false, as before.
    nonisolated private static func sharesDeviceVolume(_ status: DriveStatus, deviceFolder: URL) -> Bool {
        guard SharedVolumeAvailability.isAvailableInThisBuild, case .available(let drive) = status else { return false }
        let shares = SharedVolume.same(deviceFolder, drive.folder, volume: { VolumeID.ofLocalOnly($0) })
        #if DEBUG
        // So a device check can tell whether the match worked (#992): Console, subsystem dev.ericdahl.ShowRecorder.
        let sameVolume = SharedVolume.same(deviceFolder, drive.folder, volume: VolumeID.of)
        let localOnly = LocalOnlyFolder.check(drive.folder)
        sharedVolumeLog.debug(
            "Drive folder \(drive.folder.path, privacy: .public): same volume as the Device \(sameVolume), local-only \(localOnly), counted as sharing \(shares)")
        #endif
        return shares
    }

    func choose(_ url: URL) {
        do {
            try store.choose(url)
            refresh()
        } catch {
            status = .unavailable(error)
        }
    }
}
