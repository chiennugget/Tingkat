import CaltrackCore
import SwiftUI

extension DiaryStore {
    static let folder = URL.applicationSupportDirectory.appending(path: "Diary")
}

@main
struct CaltrackApp: App {
    @State private var store: DiaryStore
    @State private var cloud: Cloud?

    init() {
        let store = Self.openDiary()
        _store = State(initialValue: store)
        _cloud = State(initialValue: Cloud(store: store))
    }

    var body: some Scene {
        WindowGroup {
            RootView {
                store = Self.openDiary()
                cloud = Cloud(store: store)
            }
            .environment(store)
            .environment(cloud)
            .task(id: cloud.map(ObjectIdentifier.init)) { await cloud?.followAccount() }
            .task(id: cloud.map(ObjectIdentifier.init)) { await cloud?.followConnection() }
        }
    }

    private static func openDiary() -> DiaryStore {
        #if DEBUG
        if let sample = DiaryStore.sampleForTesting() { return sample }
        #endif
        return DiaryStore(folder: DiaryStore.folder)
    }
}
