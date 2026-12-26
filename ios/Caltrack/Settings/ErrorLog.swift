import Observation
import SwiftUI

/// The last 50 things that went wrong, kept on the phone. Never holds food or weight.
@MainActor @Observable
final class ErrorLog {
    struct Entry: Codable, Hashable { var date: Date, text: String }

    static let shared = ErrorLog()
    private(set) var entries: [Entry]
    private static let key = "error-log"

    private init() {
        entries = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
    }

    func add(_ text: String) {
        entries = Array(([Entry(date: .now, text: text)] + entries).prefix(50))
        UserDefaults.standard.set(try? JSONEncoder().encode(entries), forKey: Self.key)
    }
}

struct ErrorLogView: View {
    var body: some View {
        let entries = ErrorLog.shared.entries
        List(entries, id: \.self) { entry in
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.text)
                Text(entry.date.formatted(date: .abbreviated, time: .shortened)).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if entries.isEmpty { ContentUnavailableView("No Errors", systemImage: "checkmark.circle", description: Text("Problems with saving or importing show here.")) }
        }
        .navigationTitle("Error Log").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !entries.isEmpty {
                ToolbarItem(placement: .topBarTrailing) { ShareLink(item: entries.map { "\($0.date.ISO8601Format())  \($0.text)" }.joined(separator: "\n")) }
            }
        }
    }
}
