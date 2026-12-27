import CryptoKit
import Foundation
import Observation

/// Backs the diary up by itself while someone is signed in, following the website's rules, plus one of its own:
/// it never replaces a backup made on another device until the person has picked which diary to keep.
@MainActor @Observable
public final class CloudBackup {
    public struct Pause: Equatable, Sendable {
        public enum Reason: Equatable, Sendable { case notSetUp, empty, shrunk, otherDevice }
        public var reason: Reason
        public var newest: CloudSnapshot?
    }

    public enum Status: Equatable, Sendable {
        case off, checking, upToDate, waiting, uploading
        case paused(Pause)
        case failed(offline: Bool)
    }

    public enum Notice: Equatable, Sendable {
        case paused
        /// Signed in, but nothing has gone up for this many days.
        case behind(days: Int)
        case neverOn
    }

    /// What this phone knows about its last backup, kept beside the diary.
    private struct Record: Codable {
        var account: String?
        /// Which diary was backed up, and when.
        var digest: String?
        var updatedAt: Date?
        /// Its size, for the wipe safeguard. After a restore, the size of the diary the person chose.
        var size: Int?
        /// When the first change since then was made.
        var changedAt: Date?
    }

    public private(set) var email: String?
    public private(set) var status = Status.off
    /// The newest backup in the account, whichever device made it.
    public private(set) var lastBackup: Date?
    private var record: Record

    private let store: DiaryStore
    private let server: CloudServer
    private let file: URL
    private let settle: Duration
    private let now: () -> Date
    private var pruned = false
    /// What was known before the last restore, for when it's undone.
    private var beforeRestore: (digest: String?, record: Record)?
    private var failures = 0
    private var timer: Task<Void, Never>?
    private var queue: Task<Void, Never>?

    /// Uploads go up once changes have stopped for `settle`.
    public init(store: DiaryStore, server: CloudServer, folder: URL, settle: Duration = .seconds(20), now: @escaping () -> Date = { .now }) {
        (self.store, self.server, self.settle, self.now) = (store, server, settle, now)
        file = folder.appending(path: "cloud.json")
        record = (try? JSONDecoder().decode(Record.self, from: Data(contentsOf: file))) ?? Record()
        // Catches a change saved just before the app was closed.
        if store.problem == nil, store.data.size > 0, record.changedAt == nil, record.digest != store.data.digest { note { $0.changedAt = now() } }
        store.changed = { [weak self] before in self?.diaryChanged(from: before) }
    }

    // MARK: Signing in and out

    public func signedIn(as email: String) {
        guard email != self.email else { return }
        self.email = email
        if record.account != email { note { $0 = Record(account: email, changedAt: $0.changedAt) } }
        (pruned, failures, lastBackup) = (false, 0, nil)
        status = .checking
        start(after: .zero)
    }

    public func signedOut() {
        timer?.cancel()
        (email, status, lastBackup) = (nil, .off, nil)
    }

    // MARK: Backing up

    /// For "Back Up Now" and "Try Again".
    public func backUp() async { await run(replacing: false) }

    /// The person chose this phone's diary over the one in the cloud. Earlier days' backups stay.
    public func keepThisDiary() async { await run(replacing: true) }

    /// Sends anything waiting at once, for when the app is about to be closed.
    public func finish() async {
        await queue?.value
        if status == .waiting || isFailed { await run(replacing: false) }
    }

    /// For when the connection returns or the app is opened again.
    public func resume() {
        if isFailed || status == .waiting { start(after: .zero) }
    }

    private var isFailed: Bool { if case .failed = status { true } else { false } }

    private func diaryChanged(from before: AppData) {
        guard !store.data.hasSameDiary(as: before) else { return }
        if let old = beforeRestore, old.digest == store.data.digest {
            // The restore was undone, so the choice between this diary and the cloud's is open again.
            note { $0 = old.record }
            beforeRestore = nil
        }
        if record.changedAt == nil { note { $0.changedAt = now() } }
        guard email != nil else { return }
        if status == .upToDate { status = .waiting }
        // While it's failing, the longer wait before the next try stands.
        if !isFailed { start(after: settle) }
    }

    private func start(after wait: Duration) {
        timer?.cancel()
        timer = Task { [weak self] in
            guard (try? await Task.sleep(for: wait)) != nil else { return }
            // Its own task, so a change made meanwhile can't cancel an upload halfway.
            Task { await self?.run(replacing: false) }
        }
    }

    /// One at a time.
    private func run(replacing: Bool) async { await inLine { await self.upload(replacing: replacing) } }

    private func inLine(_ work: @escaping @MainActor () async -> Void) async {
        let previous = queue
        let task = Task {
            await previous?.value
            await work()
        }
        queue = task
        await task.value
    }

    private func upload(replacing: Bool) async {
        guard let account = email, store.problem == nil else { return }
        timer?.cancel()
        do {
            // Looked at every time, in case another device has backed up since.
            let newest = try await look()
            guard account == email else { return }
            if !replacing {
                if let newest, newest.updatedAt.timeIntervalSince(record.updatedAt ?? .distantPast) > 1 {
                    let theirs = try await download(newest.day)
                    guard account == email else { return }
                    guard let theirs, theirs.hasSameDiary(as: store.data) else {
                        status = .paused(Pause(reason: store.data.meta.onboarded ? .otherDevice : .notSetUp, newest: newest))
                        return
                    }
                    backedUp(theirs, at: newest.updatedAt)
                }
                if newest != nil, store.data.digest == record.digest {
                    failures = 0
                    status = .upToDate
                    return
                }
                if let block = BackupRules.blockingUpload(of: store.data, cloudSize: newest.map { record.size ?? $0.size }) {
                    status = .paused(Pause(reason: block.pause, newest: newest))
                    return
                }
            }
            let diary = store.data
            status = .uploading
            let time = now()
            try await server.upload(diary, on: Day.key(for: time), at: time)
            guard account == email else { return }
            (failures, lastBackup) = (0, time)
            backedUp(diary, at: time)
            store.edit { $0.meta.lastBackupAt = time.milliseconds }
            status = record.changedAt == nil ? .upToDate : .waiting
            if status == .waiting { start(after: settle) }
            if !pruned {
                pruned = true
                // Tidying up can wait until next time if it fails.
                if let days = try? await server.snapshots().map(\.day) {
                    try? await server.remove(BackupRules.backupsToDelete(days, today: Day.key(for: time)))
                }
            }
        } catch {
            guard account == email else { return }
            failures += 1
            status = .failed(offline: error.isOffline)
            start(after: BackupRules.retryDelay(afterFailures: failures))
        }
    }

    private func look() async throws -> CloudSnapshot? {
        let all = try await server.snapshots()
        lastBackup = all.map(\.updatedAt).max()
        return all.first
    }

    /// Nil when the backup itself can't be read, as opposed to the server not answering.
    private func download(_ day: DateKey) async throws -> AppData? {
        do { return try await server.diary(on: day) } catch is ImportError { return nil }
    }

    /// Notes that this diary is in the cloud. Changes made during the upload still count as waiting.
    private func backedUp(_ diary: AppData, at time: Date) {
        let same = store.data.hasSameDiary(as: diary)
        note {
            $0.digest = diary.digest
            $0.updatedAt = time
            $0.size = diary.size
            $0.changedAt = same ? nil : now()
        }
    }

    private func note(_ change: (inout Record) -> Void) {
        change(&record)
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(record).write(to: file, options: .atomic)
    }

    // MARK: Restoring

    public func snapshots() async throws -> [CloudSnapshot] {
        let all = try await server.snapshots()
        lastBackup = all.map(\.updatedAt).max()
        return all
    }

    /// The diary in a backup, to show what's in it before anything is replaced.
    public func open(_ snapshot: CloudSnapshot) async throws -> AppData { try await server.diary(on: snapshot.day) }

    /// Puts a backup's diary on this phone. It can be undone unless the phone had no diary.
    /// Returns false if a diary file that wouldn't open couldn't be set aside.
    @discardableResult
    public func restore(_ diary: AppData) async -> Bool {
        var restored = true
        await inLine { [self] in
            let old = (digest: store.data.digest, record: record)
            if store.problem != nil {
                restored = store.resolveProblem(with: diary.restored())
            } else if store.data.size == 0 && !store.data.meta.onboarded {
                store.edit { $0 = diary.restored() }
            } else {
                store.change("Restore", in: .diary) { $0 = diary.restored() }
            }
            guard restored else { return }
            timer?.cancel()
            beforeRestore = old
            // The person has now chosen, so nothing already in the account counts as unseen.
            failures = 0
            backedUp(store.data, at: max(lastBackup ?? now(), record.updatedAt ?? .distantPast))
            if email != nil { status = .upToDate }
        }
        return restored
    }

    // MARK: The notice on Today

    /// Paused says so at once. Otherwise only after three days of changes that aren't backed up.
    public var notice: Notice? {
        if case .paused(let pause) = status, pause.reason != .notSetUp { return .paused }
        let wait = 3 * 86_400.0, time = now()
        guard let changedAt = record.changedAt, time.timeIntervalSince(changedAt) >= wait else { return nil }
        // "Later" is only offered before backup is turned on, so it never hides one that's failing.
        if email == nil, let later = store.data.meta.backupReminderDismissedAt, time.milliseconds - later < wait * 1000 { return nil }
        return email == nil ? .neverOn : .behind(days: Int(time.timeIntervalSince(changedAt) / 86_400))
    }

    public func remindLater() { store.edit { $0.meta.backupReminderDismissedAt = now().milliseconds } }
}

extension UploadBlock {
    fileprivate var pause: CloudBackup.Pause.Reason {
        switch self { case .notOnboarded: .notSetUp; case .empty: .empty; case .shrunk: .shrunk }
    }
}

extension AppData {
    /// Tells two diaries apart without keeping a copy. Ignores housekeeping, like `hasSameDiary`.
    var digest: String? {
        var copy = self
        copy.meta = Meta()
        return try? SHA256.hash(data: copy.json()).map { String(format: "%02x", $0) }.joined()
    }
}

extension Error {
    /// The phone has no connection, as opposed to a service not working.
    public var isOffline: Bool {
        [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff].contains((self as? URLError)?.code)
    }
}
