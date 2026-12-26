import Foundation
import Observation
import Security

/// Stage 0 only: shows whether a file and a keychain value survive an app update.
@MainActor @Observable
final class InstallCheck {
    enum KeychainState: Equatable {
        case saved(String)
        case failed(OSStatus)
    }

    var note = ""
    private(set) var savedNote = ""
    private(set) var keychain = KeychainState.failed(errSecItemNotFound)
    private(set) var problem: String?

    let bundleID = Bundle.main.bundleIdentifier ?? "Unknown"
    let version: String
    private let build: String
    private let noteURL = URL.applicationSupportDirectory.appending(path: "install-check.txt")

    init() {
        let info = Bundle.main.infoDictionary
        build = info?["CFBundleVersion"] as? String ?? "?"
        version = "\(info?["CFBundleShortVersionString"] as? String ?? "?") (build \(build))"
        loadNote()
        loadKeychain()
    }

    var hasUnsavedNote: Bool { note != savedNote }

    func saveNote() {
        do {
            try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            try Data(note.utf8).write(to: noteURL, options: .atomic)
            savedNote = note
            problem = nil
        } catch {
            problem = "The note was not saved. \(error.localizedDescription)"
        }
    }

    private func loadNote() {
        guard FileManager.default.fileExists(atPath: noteURL.path) else { return }
        do {
            savedNote = try String(contentsOf: noteURL, encoding: .utf8)
            note = savedNote
        } catch {
            problem = "The saved note could not be read. \(error.localizedDescription)"
        }
    }

    /// Writes the value once, on first launch. Later builds only read it.
    private func loadKeychain() {
        let item: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "caltrack.install-check",
            kSecAttrAccount: "first-run",
        ]
        var result: CFTypeRef?
        let read = SecItemCopyMatching(item.merging([kSecReturnData: true]) { $1 } as CFDictionary, &result)
        if read == errSecSuccess, let data = result as? Data {
            keychain = .saved(String(decoding: data, as: UTF8.self))
            return
        }
        guard read == errSecItemNotFound else {
            keychain = .failed(read)
            return
        }
        let value = "Build \(build), \(Date.now.formatted(date: .abbreviated, time: .shortened))"
        let write = SecItemAdd(item.merging([
            kSecValueData: Data(value.utf8),
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]) { $1 } as CFDictionary, nil)
        keychain = write == errSecSuccess ? .saved(value) : .failed(write)
    }
}
