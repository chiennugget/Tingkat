import Foundation

public enum UploadBlock: String, Sendable {
    case notOnboarded = "not-onboarded"
    case empty, shrunk
}

/// When a cloud backup may go up by itself, and which old ones to keep.
public enum BackupRules {
    /// The wipe safeguard. A phone that lost its diary looks like a new install, and backing that up would
    /// bury the good backup. `cloudSize` is the newest backup's `size`, or nil if there isn't one.
    public static func blockingUpload(of data: AppData, cloudSize: Int?) -> UploadBlock? {
        guard data.meta.onboarded else { return .notOnboarded }
        guard let cloudSize else { return nil }
        if data.size == 0 && cloudSize > 0 { return .empty }
        if cloudSize >= 10 && Double(data.size) < Double(cloudSize) * 0.5 { return .shrunk }
        return nil
    }

    /// Keeps every backup from the last 30 days, then the newest one of each earlier month.
    public static func backupsToDelete(_ days: [DateKey], today: DateKey) -> [DateKey] {
        let cutoff = Day.adding(-29, to: today)
        let old = days.filter { $0 < cutoff }
        let keep = Set(Dictionary(grouping: old) { $0.prefix(7) }.values.compactMap { $0.max() })
        return old.filter { !keep.contains($0) }
    }

    /// 1, 2, 4 minutes and so on, up to 30.
    public static func retryDelay(afterFailures failures: Int) -> Duration {
        .seconds(60 * min(30, pow(2, Double(max(0, failures - 1)))))
    }
}

extension AppData {
    /// How much diary there is, for comparing with the cloud.
    public var size: Int { entries.count + weighIns.count }

    /// Same diary, ignoring housekeeping, so noting "backed up at" doesn't cause another backup.
    public func hasSameDiary(as other: AppData) -> Bool {
        var a = self, b = other
        a.meta = Meta()
        b.meta = Meta()
        return a == b
    }

    /// Shown before a restore, such as "312 diary entries · 45 weigh-ins · 2026-01-03 to 2026-11-20".
    public var backupSummary: String {
        func count(_ n: Int, _ one: String, _ many: String) -> String { "\(n.formatted()) \(n == 1 ? one : many)" }
        var parts = [count(entries.count, "diary entry", "diary entries"), count(weighIns.count, "weigh-in", "weigh-ins")]
        if !savedMeals.isEmpty { parts.append(count(savedMeals.count, "saved meal", "saved meals")) }
        let dates = entries.map(\.date) + weighIns.map(\.date)
        if let first = dates.min(), let last = dates.max() { parts.append(first == last ? first : "\(first) to \(last)") }
        return parts.joined(separator: " · ")
    }
}
