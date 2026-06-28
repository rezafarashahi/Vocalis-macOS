import AppKit
import ApplicationServices

/// Copies text to the clipboard and (optionally) sends a synthetic ⌘V to the
/// frontmost app. Auto-paste requires Accessibility permission.
@MainActor
enum ClipboardInserter {

    /// Puts `text` on the general pasteboard.
    static func copy(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    /// Reads the current clipboard string, if any (used for restore).
    static func currentString() -> String? {
        NSPasteboard.general.string(forType: .string)
    }

    /// Copies `text` and pastes it into the active app via ⌘V.
    /// - Parameter restorePrevious: when true, the prior clipboard contents are
    ///   restored shortly after pasting.
    /// - Returns: true if the paste keystroke was dispatched. Throws
    ///   `AppError.accessibilityPermissionDenied` if not trusted, and
    ///   `AppError.pasteFailed` if the event couldn't be created.
    @discardableResult
    static func pasteText(_ text: String, restorePrevious: Bool) throws -> Bool {
        guard AXIsProcessTrusted() else {
            // Caller is expected to have already copied the text as a fallback.
            throw AppError.accessibilityPermissionDenied
        }

        let previous = restorePrevious ? currentString() : nil
        copy(text)

        guard sendPasteKeystroke() else {
            throw AppError.pasteFailed
        }

        if let previous, restorePrevious {
            // Restore after the target app has had time to read the pasteboard.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                copy(previous)
            }
        }
        return true
    }

    /// Synthesizes a ⌘V key down/up pair on the HID event tap.
    private static func sendPasteKeystroke() -> Bool {
        let source = CGEventSource(stateID: .combinedSessionState)
        let vKey: CGKeyCode = 0x09 // 'v'

        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: false) else {
            return false
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand

        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return true
    }
}
