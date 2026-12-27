import CaltrackCore
import SwiftUI

/// Shown when the diary file can't be read. Nothing is overwritten until the person picks what to do.
struct RepairView: View {
    var problem: DiaryStore.Problem
    var reopen: () -> Void
    @Environment(DiaryStore.self) private var store
    @State private var importing = false
    @State private var openingCloud = false
    @Environment(Cloud.self) private var cloud: Cloud?
    @State private var startingOver = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ContentUnavailableView("Your Diary Didn’t Open", systemImage: "exclamationmark.triangle", description: Text(explanation))
                }
                .listRowBackground(Color.clear)
                if problem.reason != .damaged { Section { Button("Try Again", action: reopen) } }
                if let copy = problem.lastGoodCopy {
                    Section { Button("Restore the Last Good Copy") { resolve(with: copy) } } footer: {
                        Text("From just before your last change, with \(copy.contents).")
                    }
                }
                Section {
                    if cloud != nil { Button("Restore From Cloud Backup") { openingCloud = true } }
                    Button("Import a Backup") { importing = true }
                }
                Section { Button("Start Fresh", role: .destructive) { startingOver = true } } footer: {
                    Text("Whatever you choose, the file that didn’t open is kept on this iPhone.")
                }
            }
        }
        .onAppear { ErrorLog.shared.add("The diary file could not be opened (\(problem.reason)).") }
        .sheet(isPresented: $openingCloud) { if let cloud { CloudBackupSheet(cloud: cloud) } }
        .importsBackup(isPresented: $importing) { resolve(with: $0.restored()) }
        .alert("Start With an Empty Diary?", isPresented: $startingOver) {
            Button("Start Fresh", role: .destructive) { resolve(with: AppData()) }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Couldn’t Set the Old File Aside", isPresented: $failed) {} message: { Text("Free up some storage, then try again.") }
    }

    private var explanation: String {
        switch problem.reason {
        case .damaged: "The file it’s kept in is damaged."
        case .newerVersion: "It was saved by a newer version of Tingkat. Update the app to open it."
        case .unreadable: "This iPhone couldn’t read the file. Trying again often works."
        }
    }

    private func resolve(with diary: AppData) { failed = !store.resolveProblem(with: diary) }
}
