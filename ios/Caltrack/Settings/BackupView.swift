import CaltrackCore
import SwiftUI
import UniformTypeIdentifiers

struct BackupView: View {
    @Environment(DiaryStore.self) private var store
    @State private var importing = false
    @State private var found: AppData?
    @State private var deleting = false
    @State private var deleteFailed = false

    var body: some View {
        let data = store.data, today = Day.key()
        Form {
            Section {
                let name = "tingkat-backup-\(today).json"
                ShareLink(item: BackupFile(data: data, name: name), preview: SharePreview(name)) { Label("Export Backup", systemImage: "square.and.arrow.up") }
                Button("Import Backup", systemImage: "square.and.arrow.down") { importing = true }
            } footer: {
                Text("A backup holds \(data.contents), with your goals and settings. It opens here and on the Caltrack website.")
            }
            Section("Spreadsheets") {
                let diary = "food-diary-\(today).csv", weight = "weigh-ins-\(today).csv"
                ShareLink(item: SpreadsheetFile(data: data, name: diary, text: \.diaryCSV), preview: SharePreview(diary)) { Label("Export Diary", systemImage: "tablecells") }
                    .disabled(data.entries.isEmpty)
                ShareLink(item: SpreadsheetFile(data: data, name: weight, text: \.weightCSV), preview: SharePreview(weight)) { Label("Export Weigh-Ins", systemImage: "tablecells") }
                    .disabled(data.weighIns.isEmpty)
            }
            Section { Button("Delete All Data", role: .destructive) { deleting = true } }
        }
        .navigationTitle("Import and Export").navigationBarTitleDisplayMode(.inline)
        .toolbar { UndoButton(scope: .diary) }
        .importsBackup(isPresented: $importing) { found = $0 }
        .alert("Replace Your Diary?", isPresented: Binding { found != nil } set: { if !$0 { found = nil } }, presenting: found) { backup in
            Button("Replace", role: .destructive) { store.change("Import", in: .diary) { $0 = backup.restored() } }
            Button("Cancel", role: .cancel) {}
        } message: { backup in
            Text("The backup has \(backup.contents).")
        }
        .alert("Delete All Data?", isPresented: $deleting) {
            Button("Delete", role: .destructive) { deleteFailed = !store.deleteEverything() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your diary, weigh-ins, saved meals and goals will be removed from this iPhone. You can’t undo this. Cloud backups stay.")
        }
        .alert("Couldn’t Delete Your Data", isPresented: $deleteFailed) {} message: { Text("Restart your iPhone, then try again.") }
    }
}

extension View {
    /// The file picker for backups, with its error message. `read` gets a diary that opened properly.
    func importsBackup(isPresented: Binding<Bool>, read: @escaping (AppData) -> Void) -> some View {
        modifier(BackupImporter(isPresented: isPresented, read: read))
    }
}

private struct BackupImporter: ViewModifier {
    @Binding var isPresented: Bool
    var read: (AppData) -> Void
    @State private var problem: String?

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $isPresented, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get()
                    let secured = url.startAccessingSecurityScopedResource()
                    defer { if secured { url.stopAccessingSecurityScopedResource() } }
                    read(try AppData(importing: Data(contentsOf: url)))
                } catch {
                    ErrorLog.shared.add("Import failed: \(error.localizedDescription)")
                    problem = switch error as? ImportError {
                    case .newerVersion: "It was made by a newer version of the app. Update this app, then import it again."
                    case .some: "It’s damaged, or it isn’t a Tingkat or Caltrack backup. Your diary hasn’t changed."
                    case nil: "The file couldn’t be opened. If it’s in iCloud, download it in Files first."
                    }
                }
            }
            .alert("Couldn’t Import This File", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }, presenting: problem) { _ in } message: { Text($0) }
    }
}

// MARK: Files to share. Each is written only when a share target asks for it.

private struct BackupFile: Transferable {
    var data: AppData, name: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { file in
            var data = file.data
            data.meta.lastBackupAt = Date.now.milliseconds
            return try .temporary(file.name, data.json(pretty: true))
        }
    }
}

private struct SpreadsheetFile: Transferable {
    var data: AppData, name: String
    var text: KeyPath<AppData, String> & Sendable

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { file in
            try .temporary(file.name, Data(file.data[keyPath: file.text].utf8))
        }
    }
}

extension SentTransferredFile {
    fileprivate static func temporary(_ name: String, _ bytes: Data) throws -> SentTransferredFile {
        let url = URL.temporaryDirectory.appending(path: name)
        try bytes.write(to: url, options: .atomic)
        return SentTransferredFile(url)
    }
}
