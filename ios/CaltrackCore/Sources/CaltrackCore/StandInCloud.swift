#if DEBUG
import Foundation

/// Answers like Supabase's sign-in and `backups` table, so nothing tested here can reach a real backup.
/// The code is always 123456. With a file, backups last from one run to the next.
public actor StandInCloud {
    public struct Row: Codable, Sendable { public var day: String, updatedAt: String, json: Data, entries: Int, weighIns: Int }
    public enum Trouble: Sendable { case offline, serverDown }

    public private(set) var rows: [String: Row] = [:]
    public private(set) var requests: [String] = []
    private var trouble: Trouble?
    private var email = "someone@example.com"
    private let file: URL?
    private static let user = "00000000-0000-4000-8000-000000000001"
    public static let access = CloudServer.Access(user: user, token: "token")

    public init(file: URL? = nil) {
        self.file = file
        rows = file.flatMap { try? JSONDecoder().decode([String: Row].self, from: Data(contentsOf: $0)) } ?? [:]
    }

    public func fail(with trouble: Trouble?) { self.trouble = trouble }

    /// Adds a backup as another device would.
    public func put(_ diary: AppData, on day: DateKey, at time: Date) {
        rows[day] = Row(day: day, updatedAt: CloudServer.text(time), json: try! diary.json(), entries: diary.entries.count, weighIns: diary.weighIns.count)
        save()
    }

    /// Leaves something in that day's backup that isn't a diary.
    public func breakBackup(on day: DateKey) { rows[day]?.json = Data(#"{"oops": true}"#.utf8) }

    private func save() { if let file { try? JSONEncoder().encode(rows).write(to: file) } }

    public func answer(_ request: URLRequest) async throws -> (Data, URLResponse) {
        try? await Task.sleep(for: .milliseconds(file == nil ? 1 : 500))
        if trouble == .offline { throw URLError(.notConnectedToInternet) }
        let url = request.url!, method = request.httpMethod ?? "GET"
        let query = Dictionary(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.map { ($0.name, $0.value ?? "") } ?? []) { a, _ in a }
        requests.append("\(method) \(url.lastPathComponent)")
        func reply(_ status: Int, _ body: Any = [String: Any]()) throws -> (Data, URLResponse) {
            (try JSONSerialization.data(withJSONObject: body), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json", "x-supabase-api-version": "2024-01-01"])!)
        }
        if trouble == .serverDown { return try reply(503) }
        let body = (request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]) ?? [:]
        switch (method, url.lastPathComponent) {
        case (_, "otp"):
            email = body["email"] as? String ?? email
            return try reply(200)
        case (_, "verify") where body["token"] as? String != "123456":
            return try reply(403, ["code": "otp_expired", "message": "Token has expired or is invalid"])
        case (_, "verify"), (_, "token"):
            let time = "2026-01-01T00:00:00Z"
            let user: [String: Any] = ["id": Self.user, "aud": "authenticated", "email": email, "created_at": time, "updated_at": time, "app_metadata": [String: Any](), "user_metadata": [String: Any]()]
            return try reply(200, ["access_token": "token", "token_type": "bearer", "expires_in": 3600, "expires_at": Date.now.timeIntervalSince1970 + 3600, "refresh_token": "refresh", "user": user])
        case (_, "logout"):
            return try reply(204)
        case (_, "backups") where request.value(forHTTPHeaderField: "Authorization") != "Bearer token":
            return try reply(401)
        case ("GET", "backups"):
            if let day = query["day"]?.dropFirst(3) {
                return try reply(200, rows[String(day)].map { [["data": try JSONSerialization.jsonObject(with: $0.json)]] } ?? [])
            }
            return try reply(200, rows.values.sorted { $0.day > $1.day }.map { ["day": $0.day, "updated_at": $0.updatedAt, "entry_count": $0.entries, "weigh_in_count": $0.weighIns] })
        case ("POST", "backups"):
            guard query["on_conflict"] == "user_id,day", request.value(forHTTPHeaderField: "Prefer")?.contains("merge-duplicates") == true,
                  body["user_id"] as? String == Self.user, let day = body["day"] as? String, let data = body["data"], let time = body["updated_at"] as? String
            else { return try reply(400) }
            rows[day] = Row(day: day, updatedAt: time, json: try JSONSerialization.data(withJSONObject: data), entries: body["entry_count"] as? Int ?? 0, weighIns: body["weigh_in_count"] as? Int ?? 0)
            save()
            return try reply(201)
        case ("DELETE", "backups"):
            for day in query["day"]?.dropFirst(4).dropLast().split(separator: ",") ?? [] { rows[String(day)] = nil }
            save()
            return try reply(204)
        default:
            return try reply(404)
        }
    }
}
#endif
