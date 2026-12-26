import CaltrackCore
import SwiftUI

extension OnlineFoodClient {
    static let app: OnlineFoodClient = {
        let info = Bundle.main.infoDictionary ?? [:]
        return OnlineFoodClient(
            supabase: Supabase(url: info["SupabaseURL"] as? String, key: info["SupabaseKey"] as? String),
            agent: "Tingkat/\(info["CFBundleShortVersionString"] as? String ?? "0") (iPhone)"
        )
    }()
}

#if DEBUG
extension OnlineFoodClient {
    /// `-net offline` fails like a phone with no connection, `-net packaged` like one service being down.
    static func pretend(_ source: OnlineFood.Source) throws {
        let net = UserDefaults.standard.string(forKey: "net")
        if net == "offline" { throw URLError(.notConnectedToInternet) }
        if net == source.rawValue { throw URLError(.timedOut) }
    }
}
#endif

extension OnlineFood.Source {
    var title: String {
        switch self {
        case .restaurant: "Restaurants"
        case .packaged: "Packaged Food"
        case .fatSecret: "More Restaurants and Brands"
        }
    }

    /// How many letters it takes to start, and how long to wait for typing to stop. The outside services
    /// get one search per pause, never one per letter.
    fileprivate var pace: (letters: Int, wait: Duration) {
        self == .restaurant ? (2, .milliseconds(250)) : (3, .milliseconds(900))
    }
}

/// Searches each online source by itself, so a slow or broken one never holds up the others.
@MainActor @Observable
final class OnlineSearch {
    enum Progress: Equatable { case idle, searching, found([OnlineFood]), failed(offline: Bool) }

    private(set) var progress: [OnlineFood.Source: Progress] = [:]
    private var term = ""
    private var tasks: [OnlineFood.Source: Task<Void, Never>] = [:]
    private let client = OnlineFoodClient.app

    var sources: [OnlineFood.Source] { client.sources }

    func foods(_ source: OnlineFood.Source) -> [OnlineFood] {
        if case .found(let foods) = progress[source] { foods } else { [] }
    }

    /// True once every source has answered and none found anything.
    var foundNothing: Bool { sources.allSatisfy { progress[$0] ?? .idle == .idle || progress[$0] == .found([]) } }

    var isSearching: Bool { sources.contains { progress[$0] == .searching } }

    /// True when the phone has no connection, so one message can stand for them all.
    var isOffline: Bool { sources.allSatisfy { progress[$0] == .failed(offline: true) } }

    func type(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text != term else { return }
        term = text
        for source in sources { start(source, after: source.pace.wait) }
    }

    /// The Search key: no need to wait for a pause.
    func searchNow() {
        for source in sources where progress[source] == .searching { start(source, after: .zero) }
    }

    func retry() {
        for source in sources { if case .failed = progress[source] { start(source, after: .zero) } }
    }

    private func start(_ source: OnlineFood.Source, after wait: Duration) {
        tasks[source]?.cancel()
        guard term.count >= source.pace.letters else { progress[source] = .idle; return }
        // Restaurants answer quickly, so the last results stay up instead of blinking at every letter.
        if source != .restaurant || foods(source).isEmpty { progress[source] = .searching }
        tasks[source] = Task { [client, term] in
            do {
                try await Task.sleep(for: wait)
                #if DEBUG
                try OnlineFoodClient.pretend(source)
                #endif
                let foods = try await client.search(source, for: term)
                guard !Task.isCancelled else { return }
                progress[source] = .found(foods)
            } catch {
                guard !Task.isCancelled else { return }
                progress[source] = .failed(offline: error.isOffline)
            }
        }
    }
}

extension Error {
    var isOffline: Bool {
        [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff].contains((self as? URLError)?.code)
    }
}

extension OnlineFood {
    /// What tapping + logs, such as "541 kcal · Tall", with the menu it's from when that isn't Singapore's.
    var summary: String {
        let entry = entry(measures[0], amount: measures[0].usual, on: "", slot: .snacks)
        var parts = ["\(entry.nutrients.calories.whole) kcal", entry.servingLabel ?? "1 serving"]
        if let menu { parts.append(menu) }
        return parts.joined(separator: " · ")
    }

    private var menu: String? {
        switch region {
        case nil, "SG": nil
        case "AU": "Australian menu"
        case "JP": "Japanese menu"
        case "US": "US menu"
        case let other?: "\(other) menu"
        }
    }

    /// What to know before trusting the numbers.
    var caveats: [String] {
        var text: [String] = []
        switch source {
        case .fatSecret: text.append("An estimate from FatSecret, often for a US menu.")
        case .packaged: text.append("Added by Open Food Facts volunteers, so check it against the packet.")
        case .restaurant:
            if let menu { text.append("From the \(menu), because this chain doesn’t publish figures for Singapore. Recipes and portions may differ.") }
            if menu == nil, let note { text.append(note.hasSuffix(".") ? note : note + ".") }
            if origin == .calculated { text.append("Worked out from the restaurant’s own figures.") }
        }
        if macrosIncomplete { text.append("Some of protein, carbs and fat weren’t published, so they count as 0.") }
        return text
    }
}
