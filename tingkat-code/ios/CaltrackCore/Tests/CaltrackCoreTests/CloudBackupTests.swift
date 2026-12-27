@testable import CaltrackCore
import Foundation
import Testing

/// Every upload, restore and failure here goes to `StandInCloud`, never to the real backups.
@MainActor @Suite struct CloudBackupTests {
    /// A clock the test can move.
    final class Clock { var now = Date(timeIntervalSince1970: 1_798_300_800) }

    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    let cloud = StandInCloud()
    let clock = Clock()
    let store: DiaryStore
    let backup: CloudBackup

    init() {
        store = DiaryStore(folder: folder)
        backup = Self.phone(store, cloud, folder, clock)
    }

    static func phone(_ store: DiaryStore, _ cloud: StandInCloud, _ folder: URL, _ clock: Clock, settle: Duration = .seconds(60)) -> CloudBackup {
        let server = CloudServer(supabase: .init(url: "https://stand-in.invalid", key: "sb_publishable_test")!, fetch: { try await cloud.answer($0) }, access: { StandInCloud.access })
        return CloudBackup(store: store, server: server, folder: folder, settle: settle, now: { clock.now })
    }

    static func diary(_ meals: Int, _ name: String = "Laksa") -> AppData {
        var data = AppData()
        data.meta.onboarded = true
        for n in 0..<meals {
            data.entries.append(FoodEntry(id: "\(name)-\(n)", date: "2026-12-20", slot: .lunch, name: name, nutrients: Nutrients(calories: 591, protein: 25, carbs: 58, fat: 28), servings: 1, source: .quick, createdAt: Double(n)))
        }
        return data
    }

    var today: DateKey { Day.key(for: clock.now) }
    func signIn() async {
        backup.signedIn(as: "me")
        await backup.backUp()
    }
    func uploads() async -> Int { await cloud.requests.count { $0 == "POST backups" } }
    var pause: CloudBackup.Pause.Reason? { if case .paused(let pause) = backup.status { pause.reason } else { nil } }

    // MARK: Backing up

    @Test func aBackupRestoresTheSameDiaryOnAFreshPhone() async throws {
        // A diary written by the web app, so this also shows the website's backups open here.
        let web = try #require((try fixture("diaries")["diaries"] as? [Object])?.first?["data"])
        let diary = try AppData(importing: jsonData(web)).restored()
        store.edit { $0 = diary }
        await signIn()
        #expect(backup.status == .upToDate && backup.lastBackup == clock.now)

        let newFolder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let newStore = DiaryStore(folder: newFolder), newPhone = Self.phone(newStore, cloud, newFolder, clock)
        newPhone.signedIn(as: "me")
        await newPhone.backUp()
        #expect(newPhone.status == .paused(.init(reason: .notSetUp, newest: try await newPhone.snapshots().first)))
        #expect(newPhone.notice == nil)
        let found = try await newPhone.open(try #require(try await newPhone.snapshots().first))
        #expect(await newPhone.restore(found))
        #expect(newStore.data.hasSameDiary(as: store.data) && newStore.data.meta.onboarded)
        #expect(newPhone.status == .upToDate)
        #expect(DiaryStore(folder: newFolder).data.hasSameDiary(as: store.data))
        #expect(newStore.undoName(in: .diary) == nil)
        await newPhone.backUp()
        #expect(await uploads() == 1)
    }

    @Test func theRowIsWhatTheWebsiteWrites() async throws {
        store.edit { $0 = Self.diary(3) }
        await signIn()
        let row = try #require(await cloud.rows[today])
        #expect(row.entries == 3 && row.weighIns == 0)
        #expect(CloudServer.date(row.updatedAt) == clock.now)
        #expect(try AppData(importing: row.json).hasSameDiary(as: store.data))
        #expect(store.data.meta.lastBackupAt == clock.now.milliseconds)
    }

    /// Supabase trims zeros from the fraction, and leaves it out when there's nothing left.
    @Test(arguments: [("14:22:01.123456+00:00", 0.123456), ("14:22:01.123+00:00", 0.123), ("14:22:01.5+00:00", 0.5), ("14:22:01+00:00", 0), ("14:22:01.123Z", 0.123)])
    func timesFromTheServerAreRead(_ text: String, _ fraction: Double) throws {
        let time = try #require(CloudServer.date("2026-12-26T\(text)"))
        #expect(abs(time.timeIntervalSince1970 - 1_798_294_921 - fraction) < 0.002)
    }

    @Test func nothingGoesUpTwice() async {
        store.edit { $0 = Self.diary(3) }
        await signIn()
        await backup.backUp()
        store.edit { $0.meta.backupReminderDismissedAt = 5 }
        await backup.backUp()
        #expect(await uploads() == 1)
    }

    @Test func changesGoUpTogetherOnceTheyStop() async throws {
        let phone = Self.phone(store, cloud, folder, clock, settle: .milliseconds(150))
        store.edit { $0 = Self.diary(1) }
        phone.signedIn(as: "me")
        await phone.backUp()
        for n in 2...5 { store.edit { $0 = Self.diary(n) } }
        #expect(phone.status == .waiting)
        for _ in 0..<100 where phone.status != .upToDate { try await Task.sleep(for: .milliseconds(20)) }
        #expect(await uploads() == 2)
        #expect(await cloud.rows[today]?.entries == 5)
    }

    @Test func leavingTheAppSendsWhatIsWaiting() async {
        store.edit { $0 = Self.diary(3) }
        await signIn()
        store.edit { $0 = Self.diary(4) }
        #expect(backup.status == .waiting)
        await backup.finish()
        #expect(backup.status == .upToDate)
        #expect(await cloud.rows[today]?.entries == 4)
        await backup.finish()
        #expect(await uploads() == 2)
    }

    @Test func oneBackupADayAndOldOnesAreThinned() async {
        for ago in [1, 29, 30, 40, 41] { await cloud.put(Self.diary(3), on: Day.adding(-ago, to: today), at: clock.now.addingTimeInterval(Double(-ago) * 86_400)) }
        store.edit { $0 = Self.diary(3) }
        await signIn()
        store.edit { $0 = Self.diary(4) }
        await backup.backUp()
        let expected = ([0, 1, 29, 30, 40, 41].map { Day.adding(-$0, to: today) })
        let removed = BackupRules.backupsToDelete(expected, today: today)
        #expect(!removed.isEmpty)
        #expect(await Set(cloud.rows.keys) == Set(expected).subtracting(removed))
    }

    // MARK: Safeguards

    @Test func aWipedPhoneNeverReplacesTheBackup() async {
        store.edit { $0 = Self.diary(20) }
        await signIn()
        store.edit { $0.entries = [] }
        await backup.backUp()
        #expect(pause == .empty && backup.notice == .paused)
        store.edit { $0 = Self.diary(9) }
        await backup.backUp()
        #expect(pause == .shrunk)
        #expect(await cloud.rows[today]?.entries == 20)
        await backup.keepThisDiary()
        #expect(backup.status == .upToDate && backup.notice == nil)
        #expect(await cloud.rows[today]?.entries == 9)
    }

    @Test func deletingEverythingLeavesTheBackup() async {
        store.edit { $0 = Self.diary(20) }
        await signIn()
        store.deleteEverything()
        await backup.backUp()
        #expect(pause == .notSetUp && backup.notice == nil)
        #expect(await cloud.rows[today]?.entries == 20)
    }

    @Test func anotherDevicesBackupIsNeverReplacedUnasked() async throws {
        store.edit { $0 = Self.diary(20) }
        await cloud.put(Self.diary(22, "Web"), on: today, at: clock.now)
        await signIn()
        #expect(pause == .otherDevice && backup.notice == .paused)
        #expect(await uploads() == 0)
        let found = try await backup.open(try #require(try await backup.snapshots().first))
        await backup.restore(found)
        #expect(store.data.entries.count == 22 && backup.status == .upToDate)
        store.undo(in: .diary)
        #expect(store.data.entries.count == 20)
        // Undoing it must not send this diary over the one just turned down.
        await backup.backUp()
        #expect(pause == .otherDevice)
        #expect(await cloud.rows[today]?.entries == 22)
    }

    @Test func anotherDeviceBackingUpLaterIsNoticed() async {
        store.edit { $0 = Self.diary(20) }
        await signIn()
        await cloud.put(Self.diary(22, "Web"), on: today, at: clock.now.addingTimeInterval(60))
        store.edit { $0 = Self.diary(21) }
        await backup.backUp()
        #expect(pause == .otherDevice)
        #expect(await cloud.rows[today]?.entries == 22)
    }

    @Test func theSameDiaryFromTheWebsiteNeedsNoChoice() async {
        store.edit { $0 = Self.diary(20) }
        await cloud.put(Self.diary(20), on: today, at: clock.now)
        await signIn()
        #expect(backup.status == .upToDate)
        #expect(await uploads() == 0)
    }

    @Test func restoringAnOlderSmallerBackupIsAChoice() async throws {
        store.edit { $0 = Self.diary(40) }
        await signIn()
        await backup.restore(Self.diary(12))
        #expect(backup.status == .upToDate)
        store.edit { $0 = Self.diary(13) }
        await backup.backUp()
        #expect(backup.status == .upToDate)
        #expect(await cloud.rows[today]?.entries == 13)
    }

    @Test func aBackupThatCannotBeReadChangesNothing() async throws {
        store.edit { $0 = Self.diary(3) }
        await signIn()
        let before = store.data
        await cloud.breakBackup(on: today)
        let snapshot = try #require(try await backup.snapshots().first)
        await #expect(throws: ImportError.self) { try await backup.open(snapshot) }
        #expect(store.data == before)
    }

    // MARK: Failures

    @Test(arguments: [StandInCloud.Trouble.offline, .serverDown]) func aFailureIsTriedAgain(_ trouble: StandInCloud.Trouble) async {
        await cloud.fail(with: trouble)
        store.edit { $0 = Self.diary(3) }
        await signIn()
        #expect(backup.status == .failed(offline: trouble == .offline))
        #expect(await cloud.rows.isEmpty)
        #expect(store.data.entries.count == 3)
        await cloud.fail(with: nil)
        backup.resume()
        for _ in 0..<100 where backup.status != .upToDate { try? await Task.sleep(for: .milliseconds(20)) }
        #expect(await cloud.rows[today]?.entries == 3)
    }

    @Test func signingOutStopsUploadsAndKeepsTheDiary() async {
        store.edit { $0 = Self.diary(3) }
        await signIn()
        backup.signedOut()
        store.edit { $0 = Self.diary(4) }
        await backup.finish()
        await backup.backUp()
        #expect(backup.status == .off && store.data.entries.count == 4)
        #expect(await uploads() == 1)
    }

    // MARK: The notice

    @Test func theNoticeWaitsThreeDaysFromTheFirstChange() async {
        store.edit { $0 = Self.diary(3) }
        await signIn()
        await cloud.fail(with: .serverDown)
        clock.now += 40 * 86_400
        #expect(backup.notice == nil)
        store.edit { $0 = Self.diary(4) }
        await backup.backUp()
        clock.now += 3 * 86_400 - 1
        #expect(backup.notice == nil)
        store.edit { $0 = Self.diary(5) }
        clock.now += 1
        #expect(backup.notice == .behind(days: 3))
        // Still there after the app is reopened.
        let reopened = Self.phone(DiaryStore(folder: folder), cloud, folder, clock)
        reopened.signedIn(as: "me")
        #expect(reopened.notice == .behind(days: 3))
        await cloud.fail(with: nil)
        await backup.backUp()
        #expect(backup.notice == nil)
    }

    @Test func neverTurnedOnCanBePutOff() {
        store.edit { $0 = Self.diary(3) }
        clock.now += 3 * 86_400
        #expect(backup.notice == .neverOn)
        backup.remindLater()
        #expect(backup.notice == nil)
        clock.now += 3 * 86_400
        #expect(backup.notice == .neverOn)
    }
}
