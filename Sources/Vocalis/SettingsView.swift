import SwiftUI

/// The Settings window. Lets the user configure the API key, model, shortcut,
/// modes, behavior toggles, and review permissions.
struct SettingsView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var settings: SettingsStore
    @ObservedObject var permissions: PermissionsManager

    @State private var apiKeyField: String = ""
    @State private var apiKeyDirty = false
    @State private var savedConfirmation = false
    @State private var testState: TestState = .idle

    private let gemini = GeminiClient()

    private enum TestState: Equatable {
        case idle
        case testing
        case success
        case failure(String)
    }

    init(appState: AppState) {
        self.appState = appState
        self.settings = appState.settings
        self.permissions = appState.permissions
    }

    var body: some View {
        Form {
            apiSection
            transcriptionSection
            shortcutSection
            behaviorSection
            permissionsSection
            privacySection
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 620)
        .onAppear {
            if let existing = KeychainService.loadAPIKey() {
                apiKeyField = existing
            }
            permissions.refresh()
        }
    }

    // MARK: - Sections

    private var apiSection: some View {
        Section("Gemini API") {
            SecureField("API key", text: $apiKeyField)
                .textFieldStyle(.roundedBorder)
                .onChange(of: apiKeyField) {
                    apiKeyDirty = true
                    savedConfirmation = false
                    testState = .idle
                }

            HStack {
                Button("Save Key") { saveAPIKey() }
                    .disabled(!apiKeyDirty)
                Button("Test Key") { testAPIKey() }
                    .disabled(apiKeyField.trimmingCharacters(in: .whitespaces).isEmpty || testState == .testing)
                if savedConfirmation {
                    Label("Saved", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.caption)
                }
                Spacer()
            }

            testResultView

            Link("Get a Gemini API key", destination: URL(string: "https://aistudio.google.com/apikey")!)
                .font(.caption)
        }
    }

    @ViewBuilder
    private var testResultView: some View {
        switch testState {
        case .idle:
            EmptyView()
        case .testing:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Testing…").font(.caption)
            }
        case .success:
            Label("API key works", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .font(.caption)
        case .failure(let message):
            Label(message, systemImage: "xmark.octagon.fill")
                .foregroundStyle(.red)
                .font(.caption)
        }
    }

    private var transcriptionSection: some View {
        Section("Transcription") {
            Picker("Model", selection: $settings.model) {
                ForEach(SettingsStore.suggestedModels, id: \.self) { model in
                    Text(model).tag(model)
                }
                if !SettingsStore.suggestedModels.contains(settings.model) {
                    Text(settings.model).tag(settings.model)
                }
            }

            TextField("Custom model", text: $settings.model)
                .textFieldStyle(.roundedBorder)

            Picker("Default mode", selection: $settings.defaultMode) {
                ForEach(PromptMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .onChange(of: settings.defaultMode) { _, newValue in
                // Keep the live mode in sync when not mid-recording.
                if !appState.isBusy { appState.setMode(newValue) }
            }

            Picker("Language", selection: $settings.language) {
                ForEach(SettingsStore.languages, id: \.self) { language in
                    Text(language).tag(language)
                }
            }

            Toggle("Enable model thinking (reasoning)", isOn: $settings.modelThinkingEnabled)
            Text("Allows Gemini models to think before responding. This can improve cleanup/restructuring quality but increases latency and token costs.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var shortcutSection: some View {
        Section("Global Shortcuts") {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Toggle recording")
                    Spacer()
                    ShortcutRecorder(shortcut: $settings.shortcut) { newShortcut in
                        appState.updateShortcut(newShortcut)
                    }
                    .frame(width: 200, height: 26)
                }
                if !appState.shortcutRegistered {
                    Label("This shortcut couldn't be registered — it may already be in use. Try another combination.",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.caption)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Next mode")
                    Spacer()
                    ShortcutRecorder(shortcut: $settings.modeShortcut) { newShortcut in
                        appState.updateModeShortcut(newShortcut)
                    }
                    .frame(width: 200, height: 26)
                }
                if !appState.modeShortcutRegistered {
                    Label("This shortcut couldn't be registered — it may already be in use. Try another combination.",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.caption)
                }
            }

            Text("Press these shortcuts anywhere to toggle recording or cycle transcription modes. Avoid system shortcuts like ⌘Space or ⌥⌘Space.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()

            Toggle("Push-to-talk: hold Right Option (⌥) to record", isOn: $settings.pushToTalkEnabled)
                .onChange(of: settings.pushToTalkEnabled) { _, enabled in
                    appState.setPushToTalk(enabled: enabled)
                }
            Text("Hold the Right Option key to record, release to transcribe. Requires Accessibility / Input Monitoring permission to work in other apps.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Toggle("Double-press Option (⌥) to toggle recording", isOn: $settings.doubleTapOptionEnabled)
                .onChange(of: settings.doubleTapOptionEnabled) { _, enabled in
                    appState.setDoubleTapOption(enabled: enabled)
                }
            Text("Quickly press the Option key twice to start or stop recording. Requires Accessibility / Input Monitoring permission to work in other apps.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var behaviorSection: some View {
        Section("Behavior") {
            Toggle("Auto-paste into the active app", isOn: $settings.autoPaste)
            Toggle("Restore previous clipboard after paste", isOn: $settings.restoreClipboard)
                .disabled(!settings.autoPaste)
            Toggle("Play sounds", isOn: $settings.playSounds)
            Toggle("Save transcript history", isOn: $settings.saveHistory)
            Toggle("Keep audio files (debug)", isOn: $settings.debugKeepAudio)
        }
    }

    private var permissionsSection: some View {
        Section("Permissions") {
            HStack {
                Label("Microphone", systemImage: micSymbol)
                Spacer()
                Text(micStatusText).foregroundStyle(.secondary)
                if permissions.micStatus != .granted {
                    Button("Open Settings") { permissions.openMicrophoneSettings() }
                }
            }
            HStack {
                Label("Accessibility (auto-paste)", systemImage: permissions.accessibilityGranted ? "checkmark.circle.fill" : "exclamationmark.triangle")
                Spacer()
                Text(permissions.accessibilityGranted ? "Granted" : "Not granted")
                    .foregroundStyle(.secondary)
                if !permissions.accessibilityGranted {
                    Button("Grant") { _ = permissions.checkAccessibility(prompt: true) }
                }
            }
            Button("Refresh permission status") { permissions.refresh() }
                .font(.caption)
        }
    }

    private var privacySection: some View {
        Section("Privacy") {
            Text("Your audio is sent to Google's Gemini API for transcription using your own API key. Recordings are stored only temporarily and deleted after transcription (unless debug mode is on). The API key is stored in the macOS Keychain.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Permission display helpers

    private var micSymbol: String {
        switch permissions.micStatus {
        case .granted: return "checkmark.circle.fill"
        case .denied: return "xmark.octagon.fill"
        case .notDetermined: return "questionmark.circle"
        }
    }

    private var micStatusText: String {
        switch permissions.micStatus {
        case .granted: return "Granted"
        case .denied: return "Denied"
        case .notDetermined: return "Not requested"
        }
    }

    // MARK: - Actions

    private func saveAPIKey() {
        KeychainService.saveAPIKey(apiKeyField)
        apiKeyDirty = false
        savedConfirmation = true
        testState = .idle
    }

    private func testAPIKey() {
        let key = apiKeyField.trimmingCharacters(in: .whitespacesAndNewlines)
        testState = .testing
        Task {
            let error = await gemini.validateAPIKey(key, model: settings.model)
            await MainActor.run {
                if let error {
                    testState = .failure(error)
                } else {
                    testState = .success
                    // Persist a key that has been verified to work.
                    KeychainService.saveAPIKey(key)
                    apiKeyDirty = false
                    savedConfirmation = true
                }
            }
        }
    }
}
