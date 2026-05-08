import Foundation

/// Lightweight UserDefaults wrapper for non-secret prefs.
/// Secrets live in KeychainStore.
final class SettingsStore {
    static let shared = SettingsStore()

    private let defaults = UserDefaults.standard
    private enum Key {
        static let cleanupEnabled = "cleanupEnabled"
        static let language = "language"
        static let pasteRestoreDelayMs = "pasteRestoreDelayMs"
        static let perAppPasteDelays = "perAppPasteDelaysMs"
        static let onboardingCompleted = "onboardingCompleted"
        static let restoreClipboard = "restoreClipboard"
    }

    var cleanupEnabled: Bool {
        get { defaults.object(forKey: Key.cleanupEnabled) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.cleanupEnabled) }
    }

    /// Whisper hint language. nil = auto.
    var language: String? {
        get {
            let v = defaults.string(forKey: Key.language) ?? "en"
            return v.isEmpty ? nil : v
        }
        set { defaults.set(newValue ?? "", forKey: Key.language) }
    }

    /// Default paste-restore delay in ms (used when no per-app override).
    var pasteRestoreDelayMs: Int {
        get { defaults.object(forKey: Key.pasteRestoreDelayMs) as? Int ?? 150 }
        set { defaults.set(newValue, forKey: Key.pasteRestoreDelayMs) }
    }

    /// Per-bundle-id overrides for paste-restore delay (ms).
    var perAppPasteDelaysMs: [String: Int] {
        get { defaults.dictionary(forKey: Key.perAppPasteDelays) as? [String: Int] ?? Self.defaultPerAppDelays }
        set { defaults.set(newValue, forKey: Key.perAppPasteDelays) }
    }

    /// Whether to restore the previous pasteboard contents after dictation.
    var restoreClipboard: Bool {
        get { defaults.object(forKey: Key.restoreClipboard) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.restoreClipboard) }
    }

    var onboardingCompleted: Bool {
        get { defaults.bool(forKey: Key.onboardingCompleted) }
        set { defaults.set(newValue, forKey: Key.onboardingCompleted) }
    }

    private static let defaultPerAppDelays: [String: Int] = [
        "com.tinyspeck.slackmacgap": 250,
        "notion.id": 250,
        "com.microsoft.VSCode": 200,
        "md.obsidian": 200,
    ]
}
