import SwiftUI

struct InstallCheckView: View {
    @State private var check = InstallCheck()
    @State private var saves = 0
    @FocusState private var editing: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 12) {
                        Image("Mascot")
                            .resizable()
                            .scaledToFit()
                            .frame(height: 132)
                            .accessibilityHidden(true)
                        Text("Type a note, then update the app. The note and the keychain value should still be here.")
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity)
                }
                .listRowBackground(Color.clear)

                Section {
                    TextField("Anything you'll recognise", text: $check.note, axis: .vertical)
                        .focused($editing)
                        .accessibilityLabel("Note")
                } header: {
                    Text("Note")
                } footer: {
                    if let problem = check.problem {
                        Text(problem).foregroundStyle(.red)
                    } else if check.hasUnsavedNote {
                        Text("Not saved yet")
                    } else if !check.savedNote.isEmpty {
                        Text("Saved on this iPhone")
                    }
                }

                Section("Keychain value first saved by") {
                    switch check.keychain {
                    case .saved(let value):
                        Text(value).textSelection(.enabled)
                    case .failed(let status):
                        Text("Not working (error \(status))").foregroundStyle(.red)
                    }
                }

                Section("This copy") {
                    row("Version", check.version)
                    row("Bundle ID", check.bundleID)
                }
            }
            .navigationTitle("Install check")
            // In the top bar so the keyboard can never cover it.
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save note", action: save)
                        .disabled(!check.hasUnsavedNote)
                }
            }
            .sensoryFeedback(.success, trigger: saves)
        }
    }

    private func save() {
        check.saveNote()
        guard check.problem == nil else { return }
        saves += 1
        editing = false
    }

    private func row(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.subheadline).foregroundStyle(.secondary)
            Text(value).textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }
}
