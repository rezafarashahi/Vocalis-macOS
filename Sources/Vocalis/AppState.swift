import Foundation
import AppKit
import Combine

/// The recording lifecycle state used to drive the menu-bar icon and to guard
/// against re-entrancy (e.g. the hotkey being pressed repeatedly).
enum RecordingStatus: Equatable {
    case idle
    case recording
    case transcribing
}

/// Transient outcome shown briefly in the menu bar after a run completes.
enum LastOutcome: Equatable {
    case none
    case success
    case error
}

/// Central app coordinator. Owns the services and orchestrates the
/// record → transcribe → paste flow. All UI observes this object.
@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    // Services / stores
    let settings = SettingsStore()
    let history = HistoryStore()
    let permissions = PermissionsManager()
    let recorder = AudioRecorder()
    private let gemini = GeminiClient()
    private let hotkeys = HotkeyManager()
    private let indicator = RecordingIndicatorController()
    private let pushToTalk = PushToTalkMonitor()

    // Published UI state
    @Published private(set) var status: RecordingStatus = .idle
    @Published private(set) var lastOutcome: LastOutcome = .none
    @Published private(set) var pasteState: PasteState = .none
    @Published var lastTranscript: String?
    @Published var lastError: AppError?
    @Published var currentMode: PromptMode

    /// Whether the current global shortcut registered successfully. If false,
    /// the chosen combination is likely already in use by the system/another app.
    @Published private(set) var shortcutRegistered: Bool = true
    @Published private(set) var modeShortcutRegistered: Bool = true
    @Published var showModeNotification: Bool = false

    private var outcomeResetTask: Task<Void, Never>?
    private var modeNotificationTask: Task<Void, Never>?
    private var windowOpener: ((String) -> Void)?
    private var didAttemptOnboarding = false

    // Push-to-talk session tracking.
    private var isPushToTalkSession = false
    private var pushToTalkStopPending = false
    private var didPromptAccessibility = false

    private init() {
        currentMode = settings.defaultMode
        let (tReg, mReg) = hotkeys.register(
            toggleShortcut: settings.shortcut,
            onToggle: { [weak self] in self?.toggleRecording() },
            cycleShortcut: settings.modeShortcut,
            onCycleMode: { [weak self] in self?.cycleMode() }
        )
        shortcutRegistered = tReg
        modeShortcutRegistered = mReg

        pushToTalk.onStart = { [weak self] in self?.beginPushToTalk() }
        pushToTalk.onStop = { [weak self] in self?.endPushToTalk() }
        pushToTalk.onCancel = { [weak self] in self?.cancelActiveRecording() }
        pushToTalk.onDoubleTapOption = { [weak self] in
            guard let self else { return }
            if self.settings.doubleTapOptionEnabled {
                self.toggleRecording()
            }
        }
        if settings.pushToTalkEnabled || settings.doubleTapOptionEnabled {
            pushToTalk.start()
        }
    }

    var hasAPIKey: Bool { KeychainService.hasAPIKey }

    /// Unifies starting/stopping the global keyboard monitor based on user preferences.
    private func updateMonitorState() {
        if settings.pushToTalkEnabled || settings.doubleTapOptionEnabled {
            pushToTalk.start()
        } else {
            pushToTalk.stop()
        }
    }

    /// Enables/disables hold-Right-Option push-to-talk.
    func setPushToTalk(enabled: Bool) {
        settings.pushToTalkEnabled = enabled
        updateMonitorState()
    }

    /// Enables/disables double-press Option key to toggle recording.
    func setDoubleTapOption(enabled: Bool) {
        settings.doubleTapOptionEnabled = enabled
        updateMonitorState()
    }

    /// Persists a newly recorded shortcut and re-registers the global hotkey.
    func updateShortcut(_ shortcut: GlobalShortcut) {
        settings.shortcut = shortcut
        shortcutRegistered = hotkeys.updateToggle(shortcut)
    }

    /// Persists a newly recorded mode shortcut and re-registers the global hotkey.
    func updateModeShortcut(_ shortcut: GlobalShortcut) {
        settings.modeShortcut = shortcut
        modeShortcutRegistered = hotkeys.updateCycle(shortcut)
    }

    // MARK: - Window opening

    /// Stores the SwiftUI `openWindow` action so non-view code can open windows.
    func registerWindowOpener(_ opener: @escaping (String) -> Void) {
        windowOpener = opener
    }

    /// Opens a registered SwiftUI window by id and brings the app forward.
    func openAppWindow(id: String) {
        windowOpener?(id)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Shows the onboarding window once, on first launch only.
    func showOnboardingIfNeeded() {
        guard !didAttemptOnboarding else { return }
        didAttemptOnboarding = true
        guard !settings.hasCompletedOnboarding else { return }
        openAppWindow(id: "onboarding")
    }

    // MARK: - Public actions

    /// Toggles recording. Safe to call repeatedly — busy states are ignored.
    func toggleRecording() {
        switch status {
        case .idle:
            Task { await startRecording() }
        case .recording:
            Task { await stopAndProcess() }
        case .transcribing:
            // Already working; ignore to prevent double transcription.
            playSound(.error)
        }
    }

    func copyLastTranscript() {
        guard let text = lastTranscript else { return }
        ClipboardInserter.copy(text)
        flashOutcome(.success)
    }

    func setMode(_ mode: PromptMode) {
        currentMode = mode
        
        // Show a brief HUD notification if we are not busy recording/transcribing.
        if status == .idle {
            showModeNotification = true
            indicator.show(appState: self, recorder: recorder)
            indicator.scheduleHide(after: 1.5)
            
            modeNotificationTask?.cancel()
            modeNotificationTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self?.showModeNotification = false
                }
            }
        }
    }

    func cycleMode() {
        guard !isBusy else {
            playSound(.error)
            return
        }
        
        let allCases = PromptMode.allCases
        if let index = allCases.firstIndex(of: currentMode) {
            let nextIndex = (index + 1) % allCases.count
            setMode(allCases[nextIndex])
        }
    }

    // MARK: - Push-to-talk

    private func beginPushToTalk() {
        guard status == .idle else { return }
        isPushToTalkSession = true
        pushToTalkStopPending = false
        Task { await startRecording() }
    }

    private func endPushToTalk() {
        guard isPushToTalkSession else { return }
        switch status {
        case .recording:
            isPushToTalkSession = false
            Task { await stopAndProcess() }
        case .idle:
            // Recording is still starting (async); stop as soon as it begins.
            pushToTalkStopPending = true
        case .transcribing:
            isPushToTalkSession = false
        }
    }

    /// Discards an in-progress recording (e.g. the user started typing during PTT).
    private func cancelActiveRecording() {
        isPushToTalkSession = false
        pushToTalkStopPending = false
        guard status == .recording else { return }
        recorder.cancel()
        status = .idle
        indicator.hideNow()
    }

    // MARK: - Flow

    private func startRecording() async {
        guard status == .idle else { return }
        lastError = nil
        pasteState = .none

        guard hasAPIKey else {
            present(error: .missingAPIKey)
            return
        }

        let granted = await permissions.requestMicrophone()
        guard granted else {
            present(error: .microphonePermissionDenied)
            return
        }

        do {
            _ = try recorder.start()
            status = .recording
            lastOutcome = .none
            indicator.show(appState: self, recorder: recorder)
            playSound(.start)

            // Handle a push-to-talk release that arrived before recording started.
            if pushToTalkStopPending {
                pushToTalkStopPending = false
                isPushToTalkSession = false
                Task { await stopAndProcess() }
            }
        } catch {
            present(error: appError(from: error))
        }
    }

    private func stopAndProcess() async {
        guard status == .recording else { return }

        let url: URL
        do {
            url = try recorder.stop()
        } catch {
            status = .idle
            present(error: appError(from: error))
            return
        }

        status = .transcribing
        playSound(.stop)
        await transcribe(url: url)
    }

    private func transcribe(url: URL) async {
        defer {
            if !settings.debugKeepAudio {
                recorder.cleanUp(url)
            }
            status = .idle
            // Keep the HUD up briefly to show the outcome, then hide it.
            indicator.show(appState: self, recorder: recorder)
            indicator.scheduleHide(after: 1.8)
        }

        guard let apiKey = KeychainService.loadAPIKey(), !apiKey.isEmpty else {
            present(error: .missingAPIKey)
            return
        }

        do {
            let instruction = currentMode.instruction(language: settings.language)
            let text = try await gemini.transcribe(
                audioURL: url,
                instruction: instruction,
                model: settings.model,
                thinkingEnabled: settings.modelThinkingEnabled,
                apiKey: apiKey
            )
            handleSuccess(text)
        } catch {
            present(error: appError(from: error))
        }
    }

    private func handleSuccess(_ text: String) {
        lastTranscript = text
        lastError = nil

        if settings.saveHistory {
            history.add(text: text, mode: currentMode)
        }

        // Always copy first so a manual ⌘V works as a fallback.
        ClipboardInserter.copy(text)
        pasteState = .copiedOnly

        if settings.autoPaste {
            do {
                try ClipboardInserter.pasteText(text, restorePrevious: settings.restoreClipboard)
                pasteState = .pasted
            } catch {
                // Not a hard failure — the text is on the clipboard. Nudge the
                // user to grant Accessibility so auto-paste can work next time.
                pasteState = .copiedOnly
                promptAccessibilityIfNeeded()
            }
        }

        playSound(.success)
        flashOutcome(.success)
    }

    private func promptAccessibilityIfNeeded() {
        permissions.refresh()
        guard !permissions.accessibilityGranted, !didPromptAccessibility else { return }
        didPromptAccessibility = true
        _ = permissions.checkAccessibility(prompt: true)
    }

    // MARK: - Outcome / error helpers

    private func present(error: AppError) {
        isPushToTalkSession = false
        pushToTalkStopPending = false
        lastError = error
        playSound(.error)
        flashOutcome(.error)
        indicator.show(appState: self, recorder: recorder)
        indicator.scheduleHide(after: 2.6)
    }

    private func flashOutcome(_ outcome: LastOutcome) {
        lastOutcome = outcome
        outcomeResetTask?.cancel()
        outcomeResetTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run { self?.lastOutcome = .none }
        }
    }

    private func appError(from error: Error) -> AppError {
        if let appError = error as? AppError { return appError }
        return .unknown(error.localizedDescription)
    }

    // MARK: - Sounds

    private enum Sound {
        case start, stop, success, error
    }

    private func playSound(_ sound: Sound) {
        guard settings.playSounds else { return }
        let name: String
        switch sound {
        case .start: name = "Tink"
        case .stop: name = "Pop"
        case .success: name = "Glass"
        case .error:
            NSSound.beep()
            return
        }
        NSSound(named: NSSound.Name(name))?.play()
    }
}

// MARK: - Menu-bar presentation

extension AppState {
    /// SF Symbol that reflects the current state.
    var menuBarSymbolName: String {
        switch status {
        case .recording:
            return "mic.fill"
        case .transcribing:
            return "ellipsis.circle"
        case .idle:
            switch lastOutcome {
            case .success: return "checkmark.circle"
            case .error: return "exclamationmark.triangle"
            case .none: return "mic"
            }
        }
    }

    /// Short human-readable status for the menu header.
    var statusDescription: String {
        switch status {
        case .recording: return "Recording…"
        case .transcribing: return "Transcribing…"
        case .idle:
            if let error = lastError { return error.shortMessage }
            switch lastOutcome {
            case .success: return "Done"
            default: return "Ready"
            }
        }
    }

    var isBusy: Bool {
        status != .idle
    }
}
