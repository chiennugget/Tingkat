import CaltrackCore
import SwiftUI

@main
struct CaltrackApp: App {
    @State private var store = CaltrackApp.openDiary()

    var body: some Scene {
        WindowGroup {
            RootView { store = Self.openDiary() }
                .environment(store)
        }
    }

    private static func openDiary() -> DiaryStore {
        #if DEBUG
        if let sample = DiaryStore.sampleForTesting() { return sample }
        #endif
        return DiaryStore(folder: .applicationSupportDirectory.appending(path: "Diary"))
    }
}
