import CaltrackCore
import SwiftUI

/// Sign-in, what the backup is doing, and the list of backups to restore.
struct CloudBackupView: View {
    var cloud: Cloud

    var body: some View {
        Form {
            if cloud.backup.email == nil {
                SignInRows(cloud: cloud)
            } else {
                StatusRows(backup: cloud.backup)
                BackupRows(backup: cloud.backup)
                AccountRows(cloud: cloud)
            }
        }
        .animation(.state, value: cloud.backup.email)
        .navigationTitle("Cloud Backup").navigationBarTitleDisplayMode(.inline)
        .toolbar { UndoButton(scope: .diary) }
    }
}

/// The same screen over Today, the first-run screen or the repair screen.
struct CloudBackupSheet: View {
    var cloud: Cloud
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            CloudBackupView(cloud: cloud)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark", role: .close) { dismiss() } } }
        }
    }
}

// MARK: Signed out

private struct SignInRows: View {
    var cloud: Cloud
    @State private var email = ""
    @State private var code = ""
    @State private var sentTo: String?
    @State private var problem: String?
    @State private var busy = false
    @FocusState private var focus: Field?
    private enum Field { case email, code }

    var body: some View {
        if let sentTo {
            Section {
                TextField("6-Digit Code", text: $code)
                    .keyboardType(.numberPad).textContentType(.oneTimeCode).monospacedDigit().focused($focus, equals: .code)
                action("Sign In", ready: digits.count >= 6, run: signIn)
            } footer: {
                footer("Sent to \(sentTo). If it isn’t there in a minute, look in your spam folder.")
            }
            .onAppear { focus = .code }
            Section {
                Button("Send a New Code") { run { try await cloud.sendCode(to: sentTo); code = "" } }.disabled(busy)
                Button("Use Another Email") {
                    withAnimation(.state) { self.sentTo = nil; problem = nil; code = "" }
                    focus = .email
                }
                .disabled(busy)
            }
        } else {
            Section {
                TextField("Email", text: $email)
                    .keyboardType(.emailAddress).textContentType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.send).onSubmit { if canSend { send() } }.focused($focus, equals: .email)
                action("Send Code", ready: canSend, run: send)
            } footer: {
                footer("Tingkat backs up your diary after every change. Sign in with a code sent to your email. The email you use on the Caltrack website brings its backups here.")
            }
        }
    }

    private var address: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSend: Bool { address.contains(/^\S+@\S+\.\S+$/) }
    private var digits: String { code.filter(\.isNumber) }

    private func action(_ title: String, ready: Bool, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack {
                Text(title)
                Spacer()
                if busy { ProgressView() }
            }
        }
        .disabled(!ready || busy)
    }

    /// The problem takes the footer's place, next to the field it's about.
    private func footer(_ text: String) -> some View {
        Group {
            if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.primary) } else { Text(text) }
        }
    }

    private func send() {
        run {
            try await cloud.sendCode(to: address)
            withAnimation(.state) { sentTo = address }
        }
    }

    private func signIn() {
        guard let sentTo else { return }
        run { try await cloud.signIn(email: sentTo, code: digits) }
    }

    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        busy = true
        problem = nil
        Task {
            do { try await work() } catch {
                problem = (error as? Cloud.SignInFailure)?.message
                if let problem { AccessibilityNotification.Announcement(problem).post() }
            }
            busy = false
        }
    }
}

// MARK: Signed in

private struct StatusRows: View {
    var backup: CloudBackup
    @State private var replacing = false

    var body: some View {
        Section {
            CloudRow(title: backup.title, detail: detail, symbol: backup.isBusy ? nil : backup.symbol)
            switch backup.status {
            case .paused(let pause) where pause.reason != .notSetUp:
                Button("Keep This iPhone’s Diary") { replacing = true }
            case .waiting: Button("Back Up Now") { Task { await backup.backUp() } }
            case .failed: Button("Try Again") { Task { await backup.backUp() } }
            default: EmptyView()
            }
        }
        .alert("Keep This iPhone’s Diary?", isPresented: $replacing) {
            Button("Keep and Back Up") { Task { await backup.keepThisDiary() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It replaces today’s backup, if there is one. Backups from earlier days stay.")
        }
    }

    private var detail: String? {
        let today = Day.key()
        switch backup.status {
        case .upToDate: return backup.lastBackup?.when(today: today)
        case .waiting: return "Backs up 20 seconds after your last change."
        case .failed(let offline):
            let last = backup.lastBackup.map { " Last backup: \($0.when(today: today, startsLine: false))." } ?? ""
            return (offline ? "Backs up when you’re connected again." : "Tingkat keeps trying. If this lasts, open your Supabase dashboard: a free project pauses after a week without use.") + last
        case .paused(let pause):
            let newest = pause.newest.map { "\($0.counts), from \($0.updatedAt.when(today: today, startsLine: false))" } ?? "more in it"
            return switch pause.reason {
            case .notSetUp: pause.newest == nil ? "Close this and tap Start Fresh. Backups begin with your first meal." : "Choose one below to bring your diary to this iPhone."
            case .empty: "This iPhone’s diary is empty. The newest backup has \(newest). Restore it below, or keep the empty diary."
            case .shrunk: "This iPhone has less than half as much as the newest backup, which has \(newest). Restore it below, or keep this diary if you deleted things on purpose."
            case .otherDevice: "The newest backup came from somewhere else, such as the website. Restore it below, or keep this iPhone’s diary."
            }
        case .off, .checking, .uploading: return nil
        }
    }
}

private struct BackupRows: View {
    var backup: CloudBackup
    @Environment(DiaryStore.self) private var store
    @State private var snapshots: [CloudSnapshot]?
    @State private var failedOffline: Bool?
    @State private var opening: CloudSnapshot?
    @State private var found: Found?
    @State private var problem: String?
    @State private var restored = 0
    @State private var showingAll = false
    private struct Found { var snapshot: CloudSnapshot, diary: AppData }

    var body: some View {
        let today = Day.key()
        Section {
            if let snapshots {
                ForEach(snapshots.prefix(showingAll ? .max : 5)) { snapshot in
                    Button { open(snapshot) } label: {
                        LabeledContent {
                            if opening == snapshot { ProgressView() }
                        } label: {
                            Text(snapshot.day.name(today: today))
                            Text(snapshot.counts).foregroundStyle(.secondary)
                        }
                        .contentShape(.rect)
                    }
                    .foregroundStyle(.primary)
                    .accessibilityHint("Shows what’s in it before restoring")
                }
                if snapshots.count > 5, !showingAll { Button("Show All \(snapshots.count) Backups") { withAnimation(.state) { showingAll = true } } }
                if snapshots.isEmpty { Text("No backups yet").foregroundStyle(.secondary) }
            } else if let failedOffline {
                FailedRow(offline: failedOffline) { Task { await load() } }
            } else {
                HStack(spacing: 12) { ProgressView(); Text("Loading").foregroundStyle(.secondary) }
            }
        } header: {
            Text("Restore")
        } footer: {
            if snapshots?.isEmpty == false { Text("Tap a backup to see what’s in it. Tingkat keeps one for each of the last 30 days, then one a month.") }
        }
        .animation(.state, value: snapshots)
        .task(id: backup.lastBackup) { await load() }
        .sensoryFeedback(.success, trigger: restored)
        .alert(store.data.size == 0 ? "Restore This Backup?" : "Replace Your Diary?", isPresented: $found.isSet(), presenting: found) { found in
            Button(store.data.size == 0 ? "Restore" : "Replace", role: store.data.size == 0 ? nil : .destructive) { restore(found.diary) }
            Button("Cancel", role: .cancel) {}
        } message: { found in
            Text("The backup from \(found.snapshot.updatedAt.when(today: today, startsLine: false)) has \(found.diary.contents).")
        }
        .alert("Couldn’t Restore This Backup", isPresented: $problem.isSet(), presenting: problem) { _ in } message: { Text($0) }
    }

    private func load() async {
        failedOffline = nil
        do { snapshots = try await backup.snapshots() } catch {
            // A list that's already showing is better than none.
            if !Task.isCancelled, snapshots == nil { failedOffline = error.isOffline }
        }
    }

    private func open(_ snapshot: CloudSnapshot) {
        guard opening == nil else { return }
        opening = snapshot
        Task {
            do { found = Found(snapshot: snapshot, diary: try await backup.open(snapshot)) } catch {
                problem = switch error as? ImportError {
                case .newerVersion: "It was made by a newer version of the app. Update this app, then try again."
                case .some: "It’s damaged. Choose another day. Your diary hasn’t changed."
                case nil: error.isOffline ? "This iPhone is offline. Connect, then try again." : "The backup server didn’t answer. Try again in a few minutes."
                }
                ErrorLog.shared.add("Opening a cloud backup failed: \(error.localizedDescription)")
            }
            opening = nil
        }
    }

    private func restore(_ diary: AppData) {
        Task {
            if await backup.restore(diary) { restored += 1 } else { problem = "The old diary file couldn’t be set aside. Free up some storage, then try again." }
        }
    }
}

private struct AccountRows: View {
    var cloud: Cloud
    @State private var leaving = false

    var body: some View {
        Section {
            LabeledContent("Account", value: cloud.backup.email ?? "")
            Button("Sign Out") { leaving = true }.disabled(leaving)
        } footer: {
            Text("Signing out stops new backups. Your diary stays on this iPhone, and your backups stay in the cloud.")
        }
        .onChange(of: leaving) { _, now in if now { Task { await cloud.signOut() } } }
    }
}

/// What the backup is doing, with a spinner in place of a symbol while it's working.
private struct CloudRow: View {
    var title: String, detail: String?, symbol: String?
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            if let symbol {
                // The words say it too, and at the largest sizes they need the room.
                if !size.isAccessibilitySize { Image(systemName: symbol).foregroundStyle(.tint).frame(width: 28).accessibilityHidden(true) }
            } else {
                ProgressView().frame(width: 28)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail { Text(detail).font(.subheadline).foregroundStyle(.secondary) }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: The notice on Today

struct BackupNotice: View {
    var cloud: Cloud
    var notice: CloudBackup.Notice
    var open: () -> Void

    var body: some View {
        Section {
            CloudRow(title: title, detail: detail, symbol: "exclamationmark.icloud")
            HStack {
                Button(notice == .neverOn ? "Set Up" : "Open Cloud Backup", action: open)
                Spacer()
                if notice == .neverOn { Button("Later") { withAnimation(.state) { cloud.backup.remindLater() } } }
            }
            // Without this, a tap anywhere in the row presses both.
            .buttonStyle(.borderless)
        }
    }

    private var title: String {
        switch notice {
        case .paused: "Backup Paused"
        case .behind(let days): "Not Backed Up for \(days) Days"
        case .neverOn: "Your Diary Isn’t Backed Up"
        }
    }

    private var detail: String {
        switch notice {
        case .paused: "The newest backup doesn’t match this iPhone. Choose which diary to keep."
        case .behind: "Your latest meals are only on this iPhone."
        case .neverOn: "It’s only on this iPhone. If you lose the phone, you lose the diary."
        }
    }
}

// MARK: Wording

extension CloudBackup {
    var title: String {
        switch status {
        case .off: "Off"
        case .checking: "Checking Your Backups"
        case .upToDate: "Backed Up"
        case .waiting: "Changes Waiting"
        case .uploading: "Backing Up"
        case .paused(let pause) where pause.reason == .notSetUp: pause.newest == nil ? "No Backups Yet" : "Backups Found"
        case .paused: "Backup Paused"
        case .failed(let offline): offline ? "Offline" : "Couldn’t Back Up"
        }
    }

    fileprivate var symbol: String {
        switch status {
        case .upToDate: "checkmark.icloud"
        case .paused(let pause) where pause.reason != .notSetUp: "exclamationmark.icloud"
        case .failed: "exclamationmark.icloud"
        default: "icloud"
        }
    }

    fileprivate var isBusy: Bool { status == .checking || status == .uploading }
}

extension CloudSnapshot {
    /// "312 entries, 45 weigh-ins"
    fileprivate var counts: String {
        "\(entryCount.formatted()) \(entryCount == 1 ? "entry" : "entries"), \(weighInCount.formatted()) \(weighInCount == 1 ? "weigh-in" : "weigh-ins")"
    }
}

extension Date {
    /// "Today at 2:41 PM", or "today at 2:41 PM" inside a sentence.
    fileprivate func when(today: DateKey, startsLine: Bool = true) -> String {
        let day = Day.key(for: self), name = day.name(today: today)
        return "\(startsLine || day < Day.adding(-1, to: today) ? name : name.lowercased()) at \(formatted(date: .omitted, time: .shortened))"
    }
}

extension Binding where Value: Sendable {
    /// For an alert that shows while something is there.
    fileprivate func isSet<Item>() -> Binding<Bool> where Value == Item? {
        Binding<Bool> { wrappedValue != nil } set: { if !$0 { wrappedValue = nil } }
    }
}
