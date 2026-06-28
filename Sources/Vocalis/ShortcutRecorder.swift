import SwiftUI
import AppKit

/// A SwiftUI control that lets the user record a global shortcut.
struct ShortcutRecorder: NSViewRepresentable {
    @Binding var shortcut: GlobalShortcut
    var onChange: (GlobalShortcut) -> Void

    func makeNSView(context: Context) -> RecorderControl {
        let control = RecorderControl()
        control.shortcut = shortcut
        control.onChange = { newValue in
            shortcut = newValue
            onChange(newValue)
        }
        return control
    }

    func updateNSView(_ nsView: RecorderControl, context: Context) {
        nsView.shortcut = shortcut
        nsView.needsDisplay = true
    }
}

/// AppKit view that displays the current shortcut and captures a new one.
final class RecorderControl: NSView {
    var shortcut: GlobalShortcut = .default {
        didSet { needsDisplay = true }
    }
    var onChange: ((GlobalShortcut) -> Void)?

    private var isRecording = false {
        didSet { needsDisplay = true }
    }

    override var acceptsFirstResponder: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: 160, height: 26) }

    // Allow a single click to both focus the (possibly inactive) window and
    // begin recording — important because this is a menu-bar/accessory app.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let radius: CGFloat = 6
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: radius, yRadius: radius)

        (isRecording ? NSColor.controlAccentColor.withAlphaComponent(0.15)
                     : NSColor.controlBackgroundColor).setFill()
        path.fill()

        (isRecording ? NSColor.controlAccentColor : NSColor.separatorColor).setStroke()
        path.lineWidth = 1
        path.stroke()

        let text: String
        let color: NSColor
        if isRecording {
            text = "Type shortcut…  (esc to cancel)"
            color = .secondaryLabelColor
        } else {
            text = shortcut.displayString
            color = .labelColor
        }

        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: color,
            .paragraphStyle: style
        ]
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let size = attributed.size()
        let rect = NSRect(
            x: bounds.minX,
            y: bounds.midY - size.height / 2,
            width: bounds.width,
            height: size.height
        )
        attributed.draw(in: rect)
    }

    override func mouseDown(with event: NSEvent) {
        guard !isRecording else { return }
        // Bring the app/window to the front so keyDown events are routed here.
        // Accessory (menu-bar) apps don't auto-activate their windows.
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        isRecording = true
        window?.makeFirstResponder(self)
    }

    override func becomeFirstResponder() -> Bool {
        isRecording = true
        needsDisplay = true
        return super.becomeFirstResponder()
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            super.keyDown(with: event)
            return
        }

        // Escape cancels recording.
        if event.keyCode == 53 && event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty {
            isRecording = false
            window?.makeFirstResponder(nil)
            return
        }

        if let newShortcut = GlobalShortcut.from(event: event) {
            shortcut = newShortcut
            onChange?(newShortcut)
            isRecording = false
            window?.makeFirstResponder(nil)
        } else {
            // No modifier held; ignore and keep waiting.
            NSSound.beep()
        }
    }

    override func resignFirstResponder() -> Bool {
        isRecording = false
        return super.resignFirstResponder()
    }
}
