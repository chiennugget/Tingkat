import Foundation

/// One day's backup in the cloud, without the diary itself.
public struct CloudSnapshot: Hashable, Identifiable, Sendable {
    public var day: DateKey
    public var updatedAt: Date
    public var entryCount, weighInCount: Int

    public var id: DateKey { day }
    public var size: Int { entryCount + weighInCount }
}

/// The `backups` table the website uses: the whole diary, once per person per day.
public struct CloudServer: Sendable {
    public typealias Fetch = @Sendable (URLRequest) async throws -> (Data, URLResponse)
    public struct Access: Sendable {
        var user, token: String
        public init(user: String, token: String) { (self.user, self.token) = (user, token) }
    }

    private let supabase: OnlineFoodClient.Supabase
    private let access: @Sendable () async throws -> Access
    private let fetch: Fetch

    /// `access` gives the signed-in person's ID and a token that hasn't run out.
    public init(supabase: OnlineFoodClient.Supabase, fetch: @escaping Fetch, access: @escaping @Sendable () async throws -> Access) {
        (self.supabase, self.fetch, self.access) = (supabase, fetch, access)
    }

    /// Newest day first.
    func snapshots() async throws -> [CloudSnapshot] {
        struct Row: Decodable { var day, updated_at: String; var entry_count, weigh_in_count: Int }
        let bytes = try await send("GET", ["select": "day,updated_at,entry_count,weigh_in_count", "order": "day.desc"])
        return try JSONDecoder().decode([Row].self, from: bytes).map { row in
            guard let updated = Self.date(row.updated_at) else { throw URLError(.cannotParseResponse) }
            return CloudSnapshot(day: row.day, updatedAt: updated, entryCount: row.entry_count, weighInCount: row.weigh_in_count)
        }
    }

    /// Throws an `ImportError` if the backup itself can't be read.
    func diary(on day: DateKey) async throws -> AppData {
        let bytes = try await send("GET", ["select": "data", "day": "eq.\(day)"])
        guard let row = (try JSONSerialization.jsonObject(with: bytes) as? [[String: Any]])?.first, let data = row["data"] else { throw URLError(.fileDoesNotExist) }
        return try AppData(importing: JSONSerialization.data(withJSONObject: data, options: .fragmentsAllowed))
    }

    /// Replaces that day's backup, if there is one.
    func upload(_ diary: AppData, on day: DateKey, at time: Date) async throws {
        struct Row: Encodable {
            var user_id, day: String
            var data: AppData
            var data_version, entry_count, weigh_in_count: Int
            var updated_at: String
        }
        let access = try await access()
        let row = Row(
            user_id: access.user, day: day, data: diary, data_version: diary.version, entry_count: diary.entries.count,
            weigh_in_count: diary.weighIns.count, updated_at: Self.text(time)
        )
        try await send("POST", ["on_conflict": "user_id,day"], body: JSONEncoder().encode(row), prefer: "resolution=merge-duplicates,return=minimal", access: access)
    }

    func remove(_ days: [DateKey]) async throws {
        if !days.isEmpty { try await send("DELETE", ["day": "in.(\(days.joined(separator: ",")))"]) }
    }

    @discardableResult
    private func send(_ method: String, _ query: [String: String], body: Data? = nil, prefer: String? = nil, access known: Access? = nil) async throws -> Data {
        let access = if let known { known } else { try await access() }
        var request = URLRequest(url: supabase.url.appending(path: "rest/v1/backups").appending(queryItems: query.sorted { $0.key < $1.key }.map { .init(name: $0.key, value: $0.value) }))
        request.httpMethod = method
        request.httpBody = body
        request.timeoutInterval = 30
        request.cachePolicy = .reloadIgnoringLocalCacheData
        var headers = ["apikey": supabase.key, "Authorization": "Bearer \(access.token)"]
        if body != nil { headers["Content-Type"] = "application/json" }
        headers["Prefer"] = prefer
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        let (bytes, response) = try await fetch(request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard 200..<300 ~= status else { throw OnlineFoodClient.BadReply(status: status) }
        return bytes
    }

    static func text(_ time: Date) -> String { time.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)) }

    /// "2026-12-26T14:22:01.123456+00:00". The fraction is left out when it's zero.
    static func date(_ text: String) -> Date? {
        (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))) ?? (try? Date(text, strategy: .iso8601))
    }
}
