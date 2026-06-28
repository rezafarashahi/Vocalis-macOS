import AppKit

/// Implements "push-to-talk": hold the **Right Option** key to record, release
/// to stop & transcribe.
///
/// Uses global + local `NSEvent` monitors for `.flagsChanged` (to detect the
/// Right Option key) and `.keyDown` (to cancel if the user is actually typing).
/// Global key/modifier monitoring requires Accessibility / Input Monitoring
/// permission; without it, push-to-talk only works while the app is focused.
@MainActor
final class PushToTalkMonitor {
    var onStart: (() -> Void)?
    var onStop: (() -> Void)?
    var onCancel: (() -> Void)?
    var onDoubleTapOption: (() -> Void)?

    /// Hold threshold before a recording actually begins. Prevents accidental
    /// triggers from quickly tapping Right Option while typing Option-characters.
    private let holdThreshold: TimeInterval = 0.25

    // Device-dependent modifier bits (from IOKit/AppKit).
    private let rightOptionBit: UInt = 0x40
    private let leftOptionBit: UInt = 0x20

    private var monitors: [Any] = []
    private var rightOptionHeld = false
    private var isRecording = false
    private var pendingStart: DispatchWorkItem?

    // Double-press Option configuration & state
    private var lastOptionPressTime: TimeInterval = 0
    private let doubleTapThreshold: TimeInterval = 0.35
    private var optionWasDown = false

    var isRunning: Bool { !monitors.isEmpty }

    func start() {
        guard monitors.isEmpty else { return }

        if let m = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged, handler: { [weak self] event in
            self?.handleFlags(event)
        }) { monitors.append(m) }

        if let m = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged, handler: { [weak self] event in
            self?.handleFlags(event)
            return event
        }) { monitors.append(m) }

        if let m = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { [weak self] _ in
            self?.handleOtherKey()
        }) { monitors.append(m) }

        if let m = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            self?.handleOtherKey()
            return event
        }) { monitors.append(m) }
    }

    func stop() {
        for monitor in monitors {
            NSEvent.removeMonitor(monitor)
        }
        monitors.removeAll()
        cancelPendingStart()
        if isRecording {
            isRecording = false
            onCancel?()
        }
        rightOptionHeld = false
    }

    private func handleFlags(_ event: NSEvent) {
        let raw = event.modifierFlags.rawValue
        let deviceIndependent = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let otherModifiers: NSEvent.ModifierFlags = [.command, .control, .shift, .capsLock, .function]

        let rightOptionPhysical = (raw & rightOptionBit) != 0
        let leftOptionPhysical = (raw & leftOptionBit) != 0
        
        // Push-to-talk holds Right Option held *alone* (no other modifiers, not left option).
        let onlyRightOption = rightOptionPhysical
            && !leftOptionPhysical
            && deviceIndependent.isDisjoint(with: otherModifiers)
            && deviceIndependent.contains(.option)

        if rightOptionPhysical && !rightOptionHeld {
            rightOptionHeld = true
            if onlyRightOption {
                scheduleStart()
            }
        } else if !rightOptionPhysical && rightOptionHeld {
            rightOptionHeld = false
            handleRelease()
        }

        // --- Double-tap Option detection ---
        let optionDown = deviceIndependent.contains(.option)
        let otherPressed = !deviceIndependent.subtracting(.option).isEmpty

        if optionDown && !optionWasDown && !otherPressed {
            // Option key transitioned from UP to DOWN (pressed alone)
            let now = NSDate.timeIntervalSinceReferenceDate
            if now - lastOptionPressTime < doubleTapThreshold {
                // Double tap detected! Reset so a third tap doesn't trigger a second double-tap immediately
                lastOptionPressTime = 0
                onDoubleTapOption?()
            } else {
                lastOptionPressTime = now
            }
        }
        optionWasDown = optionDown
    }

    private func scheduleStart() {
        cancelPendingStart()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.rightOptionHeld else { return }
            self.isRecording = true
            self.onStart?()
        }
        pendingStart = work
        DispatchQueue.main.asyncAfter(deadline: .now() + holdThreshold, execute: work)
    }

    private func handleRelease() {
        cancelPendingStart()
        if isRecording {
            isRecording = false
            onStop?()
        }
    }

    private func handleOtherKey() {
        // The user pressed another key — they're typing, not dictating.
        cancelPendingStart()
        lastOptionPressTime = 0 // Reset option double-tap tracker
        if isRecording {
            isRecording = false
            onCancel?()
        }
    }

    private func cancelPendingStart() {
        pendingStart?.cancel()
        pendingStart = nil
    }
}
