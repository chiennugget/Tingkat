import Foundation
import Observation

/// Holds the diary and writes every change to one file on the phone before moving on.
///
/// The last good copy is kept beside it. If the file can't be read, nothing is overwritten:
/// `problem` is set, and changes stay unsaved until the person picks what to restore.
@MainActor @Observable
public final class DiaryStore {
    public struct Problem: Equatable, Sendable {
        public enum Reason: Equatable, Sendable { case damaged, newerVersion, unreadable }
        public var reason: Reason
        /// The copy from just before the last change, if that one can still be read.
        public var lastGoodCopy: AppData?
    }

    public private(set) var data: AppData
    public private(set) var problem: Problem?
    /// True while the latest change isn't on disk.
    public private(set) var saveFailed = false
    /// Told after every change, for cloud backup.
    @ObservationIgnored var changed: ((_ before: AppData) -> Void)?
    /// Newest last. Kept only while the app is open.
    private var changes: [DiaryChange] = []

    private let folder: URL
    private var file: URL { folder.appending(path: "diary.json") }
    private var previousFile: URL { folder.appending(path: "diary-previous.json") }

    public init(folder: URL) {
        self.folder = folder
        data = AppData()
        load()
    }

    /// Every change goes through here, so none can be shown without being saved.
    @discardableResult
    public func edit<Result>(_ change: (inout AppData) -> Result) -> Result {
        let before = data
        let result = change(&data)
        save()
        changed?(before)
        return result
    }

    /// An `edit` that can be undone from the screen it was made on.
    public func change(_ name: String, in scope: DiaryChange.Scope, _ edit: (inout AppData) -> Void) {
        let before = data
        self.edit(edit)
        guard data != before else { return }
        changes.append(DiaryChange(name: name, scope: scope, before: before, after: data))
        if changes.count > 30 { changes.removeFirst() }
    }

    /// What Undo would take back on that screen, such as "Delete Laksa".
    public func undoName(in scope: DiaryChange.Scope) -> String? {
        changes.last { $0.scope == scope }?.name
    }

    public func undo(in scope: DiaryChange.Scope) {
        guard let i = changes.lastIndex(where: { $0.scope == scope }) else { return }
        let change = changes.remove(at: i)
        edit { $0.takeBack(change) }
    }

    /// Removes the diary and every spare copy of it from the phone. Returns false if a file is still there.
    @discardableResult
    public func deleteEverything() -> Bool {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.lastPathComponent.hasPrefix("diary") {
            guard (try? FileManager.default.removeItem(at: file)) != nil else { return false }
        }
        let before = data
        data = AppData()
        changes = []
        problem = nil
        saveFailed = false
        changed?(before)
        return true
    }

    public func retrySave() {
        if saveFailed { save() }
    }

    /// Ends a `problem`: keeps the unreadable file under another name and carries on with `diary`.
    /// Returns false, changing nothing, if the old file couldn't be kept.
    @discardableResult
    public func resolveProblem(with diary: AppData) -> Bool {
        guard problem != nil else { return false }
        if exists(file) {
            let kept = folder.appending(path: "diary-unreadable-\(Int(Date.now.milliseconds)).json")
            guard (try? FileManager.default.moveItem(at: file, to: kept)) != nil else { return false }
        }
        let before = data
        problem = nil
        data = diary
        changes = []
        save()
        changed?(before)
        return true
    }

    // MARK: Files

    private func load() {
        if exists(file) {
            switch read(file) {
            case .success(let diary): data = diary
            case .failure(let failure): problem = Problem(reason: failure.reason, lastGoodCopy: try? read(previousFile).get())
            }
        } else if exists(previousFile) {
            switch read(previousFile) {
            case .success(let diary): data = diary
            case .failure(let failure): problem = Problem(reason: failure.reason, lastGoodCopy: nil)
            }
        }
    }

    private struct ReadFailure: Error { var reason: Problem.Reason }

    private func read(_ url: URL) -> Result<AppData, ReadFailure> {
        guard let bytes = try? Data(contentsOf: url) else { return .failure(ReadFailure(reason: .unreadable)) }
        do {
            return .success(try AppData(importing: bytes))
        } catch {
            return .failure(ReadFailure(reason: error == .newerVersion ? .newerVersion : .damaged))
        }
    }

    private func save() {
        guard problem == nil else {
            saveFailed = true
            return
        }
        do {
            let bytes = try data.json()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if exists(file) {
                // Losing the spare copy is no reason to lose the change itself.
                try? Data(contentsOf: file).write(to: previousFile, options: .atomic)
            }
            // Atomic: the file is swapped whole, so an interrupted save leaves the old one.
            try bytes.write(to: file, options: .atomic)
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }
}
