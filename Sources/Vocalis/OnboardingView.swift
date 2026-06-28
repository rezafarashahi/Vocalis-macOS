import SwiftUI

/// First-launch guide that walks the user through the API key and permissions.
struct OnboardingView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var settings: SettingsStore
    @ObservedObject var permissions: PermissionsManager

    @Environment(\.dismissWindow) private var dismissWindow

    @State private var apiKeyField = ""
    @State private var apiKeySaved = false

    init(appState: AppState) {
        self.appState = appState
        self.settings = appState.settings
        self.permissions = appState.permissions
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header

            stepCard(
                number: 1,
                title: "Add your Gemini API key",
                done: apiKeySaved || KeychainService.hasAPIKey
            ) {
                VStack(alignment: .leading, spacing: 8) {
                    SecureField("Gemini API key", text: $apiKeyField)
                        .textFieldStyle(.roundedBorder)
                    HStack {
                        Button("Save") {
                            KeychainService.saveAPIKey(apiKeyField)
                            apiKeySaved = !apiKeyField.trimmingCharacters(in: .whitespaces).isEmpty
                        }
                        .disabled(apiKeyField.trimmingCharacters(in: .whitespaces).isEmpty)
                        Link("Get a key", destination: URL(string: "https://aistudio.google.com/apikey")!)
                            .font(.caption)
                    }
                }
            }

            stepCard(
                number: 2,
                title: "Allow microphone access",
                done: permissions.micStatus == .granted
            ) {
                HStack {
                    Text(micStatusText).foregroundStyle(.secondary)
                    Spacer()
                    if permissions.micStatus == .denied {
                        Button("Open Settings") { permissions.openMicrophoneSettings() }
                    } else if permissions.micStatus != .granted {
                        Button("Request") {
                            Task { await permissions.requestMicrophone() }
                        }
                    }
                }
            }

            stepCard(
                number: 3,
                title: "Allow accessibility (optional, for auto-paste)",
                done: permissions.accessibilityGranted
            ) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Without this, transcripts are still copied — press ⌘V to paste.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        Spacer()
                        if !permissions.accessibilityGranted {
                            Button("Grant") { _ = permissions.checkAccessibility(prompt: true) }
                        }
                    }
                }
            }

            shortcutRow

            Spacer()

            HStack {
                Spacer()
                Button("Start Using Vocalis") {
                    settings.hasCompletedOnboarding = true
                    permissions.refresh()
                    dismissWindow(id: "onboarding")
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 460, height: 600)
        .onAppear {
            if let existing = KeychainService.loadAPIKey() { apiKeyField = existing }
            permissions.refresh()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("Vocalis", systemImage: "waveform.badge.mic")
                .font(.largeTitle.bold())
            Text("Press a shortcut, speak, and your cleaned-up words are pasted right where you're typing.")
                .foregroundStyle(.secondary)
        }
    }

    private var shortcutRow: some View {
        HStack {
            Text("Recording shortcut")
            Spacer()
            ShortcutRecorder(shortcut: $settings.shortcut) { newShortcut in
                appState.updateShortcut(newShortcut)
            }
            .frame(width: 200, height: 26)
        }
        .padding(.horizontal, 4)
    }

    private func stepCard<Content: View>(
        number: Int,
        title: String,
        done: Bool,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: done ? "checkmark.circle.fill" : "\(number).circle")
                    .foregroundStyle(done ? .green : .secondary)
                Text(title).font(.headline)
            }
            content()
        }
        .padding(12)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
    }

    private var micStatusText: String {
        switch permissions.micStatus {
        case .granted: return "Microphone access granted"
        case .denied: return "Microphone access denied"
        case .notDetermined: return "Microphone access not requested yet"
        }
    }
}
