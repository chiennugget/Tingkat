import Foundation

/// One change that can be undone.
public struct DiaryChange: Sendable {
    /// The screen that offers Undo for it.
    public enum Scope: Hashable, Sendable { case day(DateKey), weight, savedMeals, goals, steps, diary }

    var name: String
    var scope: Scope
    var before, after: AppData
}

extension AppData {
    /// Undoes one change and leaves alone anything done since, such as a weigh-in logged after a dish was deleted.
    mutating func takeBack(_ change: DiaryChange) {
        let (before, after) = (change.before, change.after)
        func restore<Value: Equatable>(_ part: WritableKeyPath<AppData, Value>) {
            if before[keyPath: part] != after[keyPath: part] { self[keyPath: part] = before[keyPath: part] }
        }
        func restoreRows<Row: Equatable, ID: Hashable>(_ part: WritableKeyPath<AppData, [Row]>, id: (Row) -> ID) {
            let (old, new, now) = (before[keyPath: part], after[keyPath: part], self[keyPath: part])
            if old == new { return }
            if now == new { return self[keyPath: part] = old }
            let oldByID = Dictionary(old.map { (id($0), $0) }) { first, _ in first }
            let newByID = Dictionary(new.map { (id($0), $0) }) { first, _ in first }
            var rows = now.compactMap { row -> Row? in
                guard let changed = newByID[id(row)] else { return row }
                guard let original = oldByID[id(row)] else { return nil }
                return original == changed ? row : original
            }
            let present = Set(rows.map(id))
            rows += old.filter { newByID[id($0)] == nil && !present.contains(id($0)) }
            self[keyPath: part] = rows
        }
        restoreRows(\.entries) { $0.id }
        restoreRows(\.savedMeals) { $0.id }
        restoreRows(\.weighIns) { $0.date }
        restoreRows(\.exercise) { $0.id }
        restore(\.water)
        restore(\.settings.goals)
        restore(\.settings.profile)
        restore(\.settings.stepGoal)
        restore(\.settings.weightUnit)
        restore(\.settings.waterUnit)
        restore(\.meta)
    }
}
