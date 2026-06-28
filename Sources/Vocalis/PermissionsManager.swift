import Foundation
import AVFoundation
import ApplicationServices
import AppKit

/// Tracks and requests the two permissions the app may need:
/// microphone (always) and accessibility (only for auto-paste).
@MainActor
final class PermissionsManager: ObservableObject {
    enum MicStatus {
        case granted, denied, notDetermined
    }

    @Published var micStatus: MicStatus = .notDetermined
    @Published var accessibilityGranted: Bool = false

    init() {
        refresh()
    }

    /// Re-reads the current permission states without prompting.
    func refresh() {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: micStatus = .granted
        case .denied, .restricted: micStatus = .denied
        case .notDetermined: micStatus = .notDetermined
        @unknown default: micStatus = .notDetermined
        }
        accessibilityGranted = AXIsProcessTrusted()
    }

    /// Prompts for microphone access if it hasn't been decided yet.
    /// Returns whether access is granted.
    @discardableResult
    func requestMicrophone() async -> Bool {
        let current = AVCaptureDevice.authorizationStatus(for: .audio)
        if current == .authorized {
            micStatus = .granted
            return true
        }
        if current == .denied || current == .restricted {
            micStatus = .denied
            return false
        }
        let granted = await AVCaptureDevice.requestAccess(for: .audio)
        micStatus = granted ? .granted : .denied
        return granted
    }

    /// Returns whether the app is trusted for Accessibility (needed for auto-paste).
    /// When `prompt` is true, macOS shows the system prompt and opens the pane.
    @discardableResult
    func checkAccessibility(prompt: Bool) -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)
        accessibilityGranted = trusted
        return trusted
    }

    /// Opens the relevant System Settings pane so the user can grant access.
    func openMicrophoneSettings() {
        openSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
    }

    func openAccessibilitySettings() {
        openSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    private func openSettings(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        NSWorkspace.shared.open(url)
    }
}
