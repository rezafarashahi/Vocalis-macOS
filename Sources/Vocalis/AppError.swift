import Foundation

/// All user-facing errors in the app. Each case provides a clear, actionable
/// message so the UI never has to show a raw system error or crash.
enum AppError: LocalizedError, Equatable {
    case microphonePermissionDenied
    case accessibilityPermissionDenied
    case missingAPIKey
    case invalidAPIKey
    case recordingFailed(String)
    case recordingTooShort
    case noInternet
    case uploadFailed(String)
    case rateLimited
    case quotaExceeded
    case modelError(String)
    case emptyResponse
    case fileTooLarge
    case pasteFailed
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .microphonePermissionDenied:
            return "Microphone access is denied. Enable it in System Settings → Privacy & Security → Microphone."
        case .accessibilityPermissionDenied:
            return "Accessibility access is needed for auto-paste. Enable it in System Settings → Privacy & Security → Accessibility."
        case .missingAPIKey:
            return "No Gemini API key set. Add one in Settings."
        case .invalidAPIKey:
            return "The Gemini API key was rejected. Check the key in Settings."
        case .recordingFailed(let detail):
            return "Recording failed: \(detail)"
        case .recordingTooShort:
            return "Recording was too short. Hold a bit longer and try again."
        case .noInternet:
            return "No internet connection. Check your network and try again."
        case .uploadFailed(let detail):
            return "Upload to Gemini failed: \(detail)"
        case .rateLimited:
            return "Rate limit reached. Wait a moment and try again."
        case .quotaExceeded:
            return "Gemini API quota exceeded for this key."
        case .modelError(let detail):
            return "Gemini returned an error: \(detail)"
        case .emptyResponse:
            return "Gemini returned no text. Try speaking more clearly or for longer."
        case .fileTooLarge:
            return "The recording is too large to send (over 20 MB). Record a shorter clip."
        case .pasteFailed:
            return "Couldn't auto-paste. The text is on your clipboard — press ⌘V to paste."
        case .unknown(let detail):
            return detail
        }
    }

    /// A short label suitable for the menu bar / notifications.
    var shortMessage: String {
        switch self {
        case .microphonePermissionDenied: return "Mic denied"
        case .accessibilityPermissionDenied: return "Accessibility needed"
        case .missingAPIKey: return "No API key"
        case .invalidAPIKey: return "Bad API key"
        case .recordingFailed: return "Recording failed"
        case .recordingTooShort: return "Too short"
        case .noInternet: return "No internet"
        case .uploadFailed: return "Upload failed"
        case .rateLimited: return "Rate limited"
        case .quotaExceeded: return "Quota exceeded"
        case .modelError: return "Model error"
        case .emptyResponse: return "No text"
        case .fileTooLarge: return "File too large"
        case .pasteFailed: return "Paste failed"
        case .unknown: return "Error"
        }
    }
}
