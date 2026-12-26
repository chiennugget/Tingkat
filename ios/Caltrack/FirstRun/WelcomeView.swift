import CaltrackCore
import SwiftUI

struct WelcomeView: View {
    @Environment(DiaryStore.self) private var store
    @State private var settingGoals = false
    @State private var importing = false

    var body: some View {
        NavigationStack {
            GeometryReader { space in
                ScrollView {
                    VStack(spacing: 8) {
                        Image("AppMark").clipShape(.rect(cornerRadius: 29, style: .continuous))
                            .accessibilityHidden(true).padding(.bottom, 16)
                        Text("Caltrack").font(.largeTitle.bold())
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
                    Button { importing = true } label: { Text("Import a Backup").frame(maxWidth: .infinity) }
                        .buttonStyle(.glass)
                }
                .controlSize(.extraLarge)
                // Any larger and the buttons would leave no room for the text above.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .padding(.horizontal, 24).padding(.bottom, 12)
            }
            .navigationDestination(isPresented: $settingGoals) { GoalsForm(goals: store.data.settings.goals, isFirstRun: true) }
        }
        .importsBackup(isPresented: $importing) { backup in store.edit { $0 = backup.restored() } }
    }
}
