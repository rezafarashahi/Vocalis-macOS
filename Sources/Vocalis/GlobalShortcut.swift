import Foundation
import Carbon.HIToolbox
import AppKit

/// A global keyboard shortcut described with Carbon key/modifier codes so it can
/// be registered system-wide via `RegisterEventHotKey`.
struct GlobalShortcut: Codable, Equatable {
    var keyCode: UInt32
    var carbonModifiers: UInt32
    /// Human-readable key label captured when the shortcut was recorded.
    var displayKey: String

    /// Default shortcut: ⌃⌥D (Control-Option-D).
    ///
    /// Note: we deliberately avoid ⌥⌘Space, which macOS reserves for the Finder
    /// search window — `RegisterEventHotKey` can't capture system shortcuts.
    static let `default` = GlobalShortcut(
        keyCode: UInt32(kVK_ANSI_D),
        carbonModifiers: UInt32(controlKey | optionKey),
        displayKey: "D"
    )

    /// Default shortcut for cycling prompt modes: ⌃⌥M (Control-Option-M).
    static let modeDefault = GlobalShortcut(
        keyCode: UInt32(kVK_ANSI_M),
        carbonModifiers: UInt32(controlKey | optionKey),
        displayKey: "M"
    )

    /// The previous (broken) default ⌥⌘Space, kept only so existing installs can
    /// be migrated off it automatically.
    static let legacyConflicting = GlobalShortcut(
        keyCode: UInt32(kVK_Space),
        carbonModifiers: UInt32(optionKey | cmdKey),
        displayKey: "Space"
    )

    /// e.g. "⌥⌘Space"
    var displayString: String {
        var result = ""
        if carbonModifiers & UInt32(controlKey) != 0 { result += "⌃" }
        if carbonModifiers & UInt32(optionKey) != 0 { result += "⌥" }
        if carbonModifiers & UInt32(shiftKey) != 0 { result += "⇧" }
        if carbonModifiers & UInt32(cmdKey) != 0 { result += "⌘" }
        result += displayKey
        return result
    }

    /// Builds a shortcut from a key-down event. Returns `nil` if no modifier is
    /// held (global shortcuts require at least one modifier).
    static func from(event: NSEvent) -> GlobalShortcut? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var carbon: UInt32 = 0
        if flags.contains(.control) { carbon |= UInt32(controlKey) }
        if flags.contains(.option) { carbon |= UInt32(optionKey) }
        if flags.contains(.shift) { carbon |= UInt32(shiftKey) }
        if flags.contains(.command) { carbon |= UInt32(cmdKey) }
        guard carbon != 0 else { return nil }

        return GlobalShortcut(
            keyCode: UInt32(event.keyCode),
            carbonModifiers: carbon,
            displayKey: displayKey(for: event)
        )
    }

    private static let specialKeys: [UInt16: String] = [
        UInt16(kVK_Space): "Space",
        UInt16(kVK_Return): "↩",
        UInt16(kVK_Tab): "⇥",
        UInt16(kVK_Delete): "⌫",
        UInt16(kVK_Escape): "⎋",
        UInt16(kVK_LeftArrow): "←",
        UInt16(kVK_RightArrow): "→",
        UInt16(kVK_DownArrow): "↓",
        UInt16(kVK_UpArrow): "↑",
        UInt16(kVK_F1): "F1", UInt16(kVK_F2): "F2", UInt16(kVK_F3): "F3",
        UInt16(kVK_F4): "F4", UInt16(kVK_F5): "F5", UInt16(kVK_F6): "F6",
        UInt16(kVK_F7): "F7", UInt16(kVK_F8): "F8", UInt16(kVK_F9): "F9",
        UInt16(kVK_F10): "F10", UInt16(kVK_F11): "F11", UInt16(kVK_F12): "F12"
    ]

    private static func displayKey(for event: NSEvent) -> String {
        if let special = specialKeys[event.keyCode] {
            return special
        }
        if let chars = event.charactersIgnoringModifiers, !chars.isEmpty {
            return chars.uppercased()
        }
        return "Key \(event.keyCode)"
    }
}
