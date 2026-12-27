import CaltrackCore
import SwiftUI

struct WelcomeView: View {
    @Environment(DiaryStore.self) private var store
    @State private var settingGoals = false
    @State private var importing = false
    @State private var openingCloud = false
    @Environment(Cloud.self) private var cloud: Cloud?

    var body: some View {
        NavigationStack {
            GeometryReader { space in
                ScrollView {
                    VStack(spacing: 8) {
                        Image("AppMark").clipShape(.rect(cornerRadius: 29, style: .continuous))
                            .accessibilityHidden(true).padding(.bottom, 16)
                        Text("Tingkat").font(.largeTitle.bold())
                        Text("Log what you eat, from chicken rice to teh C, and see how it adds up.")
                            .foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 32)
                    .frame(maxWidth: .infinity, minHeight: space.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .background(Color(.systemGroupedBackground))
            .safeAreaBar(edge: .bottom) {
                VStack(spacing: 12) {
                    Button { settingGoals = true } label: { Text("Start Fresh").frame(maxWidth: .infinity) }
                        .buttonStyle(.glassProminent).tint(.prominent)
                    Menu {
                        if cloud != nil { Button("From Cloud Backup", systemImage: "icloud") { openingCloud = true } }
                        Button("From a File", systemImage: "folder") { importing = true }
                    } label: {
                        Text("Restore a Backup").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                }
                .controlSize(.extraLarge)
                // Any larger and the buttons would leave no room for the text above.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .padding(.horizontal, 24).padding(.bottom, 12)
            }
            .navigationDestination(isPresented: $settingGoals) { GoalsForm(goals: store.data.settings.goals, isFirstRun: true) }
        }
        .sheet(isPresented: $openingCloud) { if let cloud { CloudBackupSheet(cloud: cloud) } }
        .importsBackup(isPresented: $importing) { backup in store.edit { $0 = backup.restored() } }
    }
}
