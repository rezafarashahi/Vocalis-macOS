import SwiftUI

/// The contents of the menu-bar dropdown (rendered with `.menu` style).
struct MenuBarView: View {
    @ObservedObject var appState: AppState
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        // Status header
        Text(appState.statusDescription)

        if let error = appState.lastError, appState.status == .idle {
            Text(error.shortMessage)
                .font(.caption)
        }

        Divider()

        // Start / Stop
        Button(recordButtonTitle) {
            appState.toggleRecording()
        }
        .keyboardShortcut("r")
        .disabled(appState.status == .transcribing)

        // Mode selector
        Menu("Mode: \(appState.currentMode.displayName)") {
            ForEach(PromptMode.allCases) { mode in
                Button {
                    appState.setMode(mode)
                } label: {
                    if mode == appState.currentMode {
                        Label(mode.displayName, systemImage: "checkmark")
                    } else {
                        Text(mode.displayName)
                    }
                }
            }
        }

        Divider()

        // Last transcript preview + copy
        if let transcript = appState.lastTranscript, !transcript.isEmpty {
            Text("Last: \(preview(transcript))")
            Button("Copy Last Transcript") {
                appState.copyLastTranscript()
            }
            .keyboardShortcut("c")
        } else {
            Text("No transcript yet")
        }

        Divider()

        Button("Settings…") {
            openSettings()
            NSApp.activate(ignoringOtherApps: true)
        }
        .keyboardShortcut(",")

        Button("History…") {
            openWindow(id: "history")
            NSApp.activate(ignoringOtherApps: true)
        }
        .disabled(!appState.settings.saveHistory && appState.history.items.isEmpty)

        Divider()

        Button("Quit Vocalis") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }

    private var recordButtonTitle: String {
        switch appState.status {
        case .idle: return "Start Recording"
        case .recording: return "Stop & Transcribe"
        case .transcribing: return "Transcribing…"
        }
    }

    private func preview(_ text: String) -> String {
        let singleLine = text.replacingOccurrences(of: "\n", with: " ")
        if singleLine.count <= 50 {
            return singleLine
        }
        return String(singleLine.prefix(50)) + "…"
    }
}
