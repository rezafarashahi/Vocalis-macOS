import Foundation
import Combine

/// Persists user preferences in `UserDefaults`. The API key is intentionally
/// NOT stored here — it lives in the Keychain (see `KeychainService`).
@MainActor
final class SettingsStore: ObservableObject {
    private let defaults: UserDefaults

    /// Known Gemini Flash models offered as quick presets in the UI.
    static let suggestedModels = [
        "gemini-2.5-flash",
        "gemini-2.0-flash",
        "gemini-2.5-flash-lite",
        "gemini-1.5-flash"
    ]

    /// Common language presets. "Auto" lets Gemini detect the language.
    static let languages = [
        "Auto", "English", "Spanish", "French", "German", "Italian",
        "Portuguese", "Dutch", "Russian", "Arabic", "Hindi",
        "Chinese", "Japanese", "Korean"
    ]

    private enum Keys {
        static let model = "model"
        static let defaultMode = "defaultMode"
        static let autoPaste = "autoPaste"
        static let playSounds = "playSounds"
        static let saveHistory = "saveHistory"
        static let language = "language"
        static let restoreClipboard = "restoreClipboard"
        static let debugKeepAudio = "debugKeepAudio"
        static let hasCompletedOnboarding = "hasCompletedOnboarding"
        static let shortcut = "shortcut"
        static let modeShortcut = "modeShortcut"
        static let pushToTalkEnabled = "pushToTalkEnabled"
        static let doubleTapOptionEnabled = "doubleTapOptionEnabled"
        static let modelThinkingEnabled = "modelThinkingEnabled"
    }

    @Published var model: String {
        didSet { defaults.set(model, forKey: Keys.model) }
    }
    @Published var defaultMode: PromptMode {
        didSet { defaults.set(defaultMode.rawValue, forKey: Keys.defaultMode) }
    }
    @Published var autoPaste: Bool {
        didSet { defaults.set(autoPaste, forKey: Keys.autoPaste) }
    }
    @Published var playSounds: Bool {
        didSet { defaults.set(playSounds, forKey: Keys.playSounds) }
    }
    @Published var saveHistory: Bool {
        didSet { defaults.set(saveHistory, forKey: Keys.saveHistory) }
    }
    @Published var language: String {
        didSet { defaults.set(language, forKey: Keys.language) }
    }
    @Published var restoreClipboard: Bool {
        didSet { defaults.set(restoreClipboard, forKey: Keys.restoreClipboard) }
    }
    @Published var debugKeepAudio: Bool {
        didSet { defaults.set(debugKeepAudio, forKey: Keys.debugKeepAudio) }
    }
    @Published var pushToTalkEnabled: Bool {
        didSet { defaults.set(pushToTalkEnabled, forKey: Keys.pushToTalkEnabled) }
    }
    @Published var doubleTapOptionEnabled: Bool {
        didSet { defaults.set(doubleTapOptionEnabled, forKey: Keys.doubleTapOptionEnabled) }
    }
    @Published var modelThinkingEnabled: Bool {
        didSet { defaults.set(modelThinkingEnabled, forKey: Keys.modelThinkingEnabled) }
    }
    @Published var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding) }
    }
    @Published var shortcut: GlobalShortcut {
        didSet {
            if let data = try? JSONEncoder().encode(shortcut) {
                defaults.set(data, forKey: Keys.shortcut)
            }
        }
    }
    @Published var modeShortcut: GlobalShortcut {
        didSet {
            if let data = try? JSONEncoder().encode(modeShortcut) {
                defaults.set(data, forKey: Keys.modeShortcut)
            }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        defaults.register(defaults: [
            Keys.model: "gemini-2.5-flash",
            Keys.defaultMode: PromptMode.cleanDictation.rawValue,
            Keys.autoPaste: true,
            Keys.playSounds: true,
            Keys.saveHistory: true,
            Keys.language: "Auto",
            Keys.restoreClipboard: true,
            Keys.debugKeepAudio: false,
            Keys.hasCompletedOnboarding: false,
            Keys.pushToTalkEnabled: true,
            Keys.doubleTapOptionEnabled: true,
            Keys.modelThinkingEnabled: false
        ])

        self.model = defaults.string(forKey: Keys.model) ?? "gemini-2.5-flash"
        self.defaultMode = PromptMode(rawValue: defaults.string(forKey: Keys.defaultMode) ?? "")
            ?? .cleanDictation
        self.autoPaste = defaults.bool(forKey: Keys.autoPaste)
        self.playSounds = defaults.bool(forKey: Keys.playSounds)
        self.saveHistory = defaults.bool(forKey: Keys.saveHistory)
        self.language = defaults.string(forKey: Keys.language) ?? "Auto"
        self.restoreClipboard = defaults.bool(forKey: Keys.restoreClipboard)
        self.debugKeepAudio = defaults.bool(forKey: Keys.debugKeepAudio)
        self.hasCompletedOnboarding = defaults.bool(forKey: Keys.hasCompletedOnboarding)
        self.pushToTalkEnabled = defaults.bool(forKey: Keys.pushToTalkEnabled)
        self.doubleTapOptionEnabled = defaults.bool(forKey: Keys.doubleTapOptionEnabled)
        self.modelThinkingEnabled = defaults.bool(forKey: Keys.modelThinkingEnabled)

        if let data = defaults.data(forKey: Keys.shortcut),
           let decoded = try? JSONDecoder().decode(GlobalShortcut.self, from: data) {
            // Migrate existing installs off the old conflicting ⌥⌘Space default.
            if decoded == GlobalShortcut.legacyConflicting {
                self.shortcut = .default
                if let migrated = try? JSONEncoder().encode(GlobalShortcut.default) {
                    defaults.set(migrated, forKey: Keys.shortcut)
                }
            } else {
                self.shortcut = decoded
            }
        } else {
            self.shortcut = .default
        }

        if let data = defaults.data(forKey: Keys.modeShortcut),
           let decoded = try? JSONDecoder().decode(GlobalShortcut.self, from: data) {
            self.modeShortcut = decoded
        } else {
            self.modeShortcut = .modeDefault
        }
    }
}
