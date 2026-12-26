import Auth
import CaltrackCore
import Network
import SwiftUI

/// Signing in to the website's account, and the backup that runs while signed in.
@MainActor @Observable
final class Cloud {
    let backup: CloudBackup
    private let auth: AuthClient

    /// Nil when the app was built without the server's address, which leaves cloud backup out of the app.
    convenience init?(store: DiaryStore) {
        guard let supabase = OnlineFoodClient.app.supabase else { return nil }
        #if DEBUG
        // Sample diaries never reach the real server.
        if let kind = UserDefaults.standard.string(forKey: "sample") {
            self.init(store: store, supabase: supabase, pretending: UserDefaults.standard.string(forKey: "cloud") ?? "off", new: kind == "new")
            return
        }
        #endif
        self.init(store: store, supabase: supabase, folder: DiaryStore.folder, keychain: "Tingkat") { try await URLSession.shared.data(for: $0) }
    }

    fileprivate init(store: DiaryStore, supabase: OnlineFoodClient.Supabase, folder: URL, keychain: String, fetch: @escaping CloudServer.Fetch) {
        let auth = AuthClient(configuration: .init(
            url: supabase.url.appending(path: "auth/v1"),
            headers: ["apikey": supabase.key],
            flowType: .implicit,
            localStorage: KeychainLocalStorage(service: keychain),
            fetch: fetch,
            emitLocalSessionAsInitialSession: true
        ))
        self.auth = auth
        let server = CloudServer(supabase: supabase, fetch: fetch) {
            let session = try await auth.session
            return .init(user: session.user.id.uuidString.lowercased(), token: session.accessToken)
        }
        backup = CloudBackup(store: store, server: server, folder: folder)
        if let email = auth.currentSession?.user.email { backup.signedIn(as: email) }
    }

    /// Follows signing in and out, including a session ended from somewhere else.
    func followAccount() async {
        for await (_, session) in auth.authStateChanges {
            if let email = session?.user.email { backup.signedIn(as: email) } else { backup.signedOut() }
        }
    }

    func followConnection() async {
        for await path in NWPathMonitor() where path.status == .satisfied { backup.resume() }
    }

    /// iOS allows about 30 seconds after the app is left, enough to send what's waiting.
    func leaveApp() {
        guard backup.email != nil else { return }
        var task = UIBackgroundTaskIdentifier.invalid
        func end() {
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }
        task = UIApplication.shared.beginBackgroundTask { MainActor.assumeIsolated { end() } }
        Task {
            await backup.finish()
            end()
        }
    }

    // MARK: Signing in

    struct SignInFailure: Error { var message: String }

    /// The email and code go only to the account's own server.
    func sendCode(to email: String) async throws(SignInFailure) {
        do { try await auth.signInWithOTP(email: email) } catch { throw failure(error) }
    }

    func signIn(email: String, code: String) async throws(SignInFailure) {
        do {
            let session = try await auth.verifyOTP(email: email, token: code, type: .email)
            backup.signedIn(as: session.user.email ?? email)
        } catch { throw failure(error) }
    }

    /// Ends this iPhone's session only. The website stays signed in.
    func signOut() async {
        backup.signedOut()
        try? await auth.signOut(scope: .local)
    }

    private func failure(_ error: any Error) -> SignInFailure {
        if error.isOffline { return SignInFailure(message: "This iPhone is offline. Connect, then try again.") }
        ErrorLog.shared.add("Signing in to Cloud Backup failed: \((error as? AuthError)?.errorCode.rawValue ?? error.localizedDescription)")
        let message = switch (error as? AuthError)?.errorCode {
        case .otpExpired: "That code is wrong or has expired. Check it, or ask for a new one."
        case .overEmailSendRateLimit, .overRequestRateLimit: "Too many tries. Wait a minute, then try again."
        case .validationFailed, ErrorCode("email_address_invalid"): "Check the email address, then try again."
        default: "The backup server didn’t answer. Try again in a few minutes."
        }
        return SignInFailure(message: message)
    }
}

#if DEBUG
extension Cloud {
    /// `-cloud off` (the default), `on`, `other` (a newer backup from the website), `behind` (failing for four days),
    /// `never` (four days without turning it on), `offline`, `down` or `none` (signed in, no backups). The code is 123456.
    fileprivate convenience init(store: DiaryStore, supabase: OnlineFoodClient.Supabase, pretending kind: String, new: Bool) {
        let folder = DiaryStore.sampleFolder, keep = CommandLine.arguments.contains("-keep"), keychain = "Tingkat sample"
        let stand = StandInCloud(file: folder.appending(path: "stand-in.json")), today = Day.key()
        let signedIn = !["off", "never"].contains(kind)
        if !keep {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if ["behind", "never"].contains(kind) {
                try? Data("{\"changedAt\": \(Date.now.timeIntervalSinceReferenceDate - 4 * 86_400)}".utf8).write(to: folder.appending(path: "cloud.json"))
            }
            SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: keychain] as CFDictionary)
        }
        let diary = new ? AppData.sample(today: today, logToday: true) : store.data
        self.init(store: store, supabase: supabase, folder: folder, keychain: keychain) { request in
            // Set up on the first request, which always comes before anything is read.
            if !keep, await stand.requests.isEmpty {
                if kind != "none" {
                    for ago in [1, 2, 3, 5, 6, 40, 75] {
                        var older = diary
                        older.entries.removeAll { $0.date > Day.adding(-ago, to: today) }
                        older.weighIns.removeAll { $0.date > Day.adding(-ago, to: today) }
                        await stand.put(older, on: Day.adding(-ago, to: today), at: .now.addingTimeInterval(Double(-ago) * 86_400 - 5000))
                    }
                }
                if kind == "other" {
                    var web = diary
                    if !web.entries.isEmpty { web.entries.removeLast() }
                    await stand.put(web, on: today, at: .now.addingTimeInterval(-3600))
                }
            }
            if ["behind", "down"].contains(kind), !request.url!.path.contains("auth") { await stand.fail(with: .serverDown) }
            if kind == "offline" { await stand.fail(with: request.url!.path.contains("verify") ? nil : .offline) }
            return try await stand.answer(request)
        }
        if signedIn && !keep {
            Task {
                try? await signIn(email: "someone@example.com", code: "123456")
                // As if this phone had made the earlier backups itself.
                if kind == "on" { await backup.keepThisDiary() }
            }
        }
    }
}
#endif
