import Foundation
import Carbon.HIToolbox
import AppKit

/// Registers system-wide hotkeys using Carbon's `RegisterEventHotKey` and
/// invokes handlers when they are pressed. Works even when the app isn't focused.
final class HotkeyManager {
    private var toggleRef: EventHotKeyRef?
    private var cycleRef: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    
    private var onToggle: (() -> Void)?
    private var onCycleMode: (() -> Void)?

    // 'SWSP' four-char signature: ID 1 for toggle, ID 2 for mode cycle.
    private let toggleHotKeyID = EventHotKeyID(signature: 0x53575350, id: 1)
    private let cycleHotKeyID = EventHotKeyID(signature: 0x53575350, id: 2)

    /// Installs the event handler and registers the given shortcuts.
    /// - Returns: tuple indicating whether each shortcut registered successfully.
    @discardableResult
    func register(
        toggleShortcut: GlobalShortcut, onToggle: @escaping () -> Void,
        cycleShortcut: GlobalShortcut, onCycleMode: @escaping () -> Void
    ) -> (toggleRegistered: Bool, cycleRegistered: Bool) {
        self.onToggle = onToggle
        self.onCycleMode = onCycleMode
        installHandlerIfNeeded()
        let tReg = applyToggle(toggleShortcut)
        let cReg = applyCycle(cycleShortcut)
        return (tReg, cReg)
    }

    /// Re-registers with a new toggle shortcut.
    /// - Returns: whether the shortcut was successfully registered.
    @discardableResult
    func updateToggle(_ shortcut: GlobalShortcut) -> Bool {
        return applyToggle(shortcut)
    }

    /// Re-registers with a new mode cycle shortcut.
    /// - Returns: whether the shortcut was successfully registered.
    @discardableResult
    func updateCycle(_ shortcut: GlobalShortcut) -> Bool {
        return applyCycle(shortcut)
    }

    private func installHandlerIfNeeded() {
        guard eventHandler == nil else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: OSType(kEventHotKeyPressed)
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let userData, let event else { return noErr }
                let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()

                var firedID = EventHotKeyID()
                GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &firedID
                )

                if firedID.id == manager.toggleHotKeyID.id {
                    DispatchQueue.main.async {
                        manager.onToggle?()
                    }
                } else if firedID.id == manager.cycleHotKeyID.id {
                    DispatchQueue.main.async {
                        manager.onCycleMode?()
                    }
                }
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            &eventHandler
        )
    }

    private func applyToggle(_ shortcut: GlobalShortcut) -> Bool {
        if let existing = toggleRef {
            UnregisterEventHotKey(existing)
            toggleRef = nil
        }
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.carbonModifiers,
            toggleHotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr, let ref {
            toggleRef = ref
            return true
        }
        return false
    }

    private func applyCycle(_ shortcut: GlobalShortcut) -> Bool {
        if let existing = cycleRef {
            UnregisterEventHotKey(existing)
            cycleRef = nil
        }
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.carbonModifiers,
            cycleHotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr, let ref {
            cycleRef = ref
            return true
        }
        return false
    }
}
