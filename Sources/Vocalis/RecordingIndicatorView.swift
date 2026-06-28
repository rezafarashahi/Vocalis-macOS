import SwiftUI
import AppKit

/// What happened to the transcript after a successful run (drives the HUD text).
enum PasteState: Equatable {
    case none
    case pasted
    case copiedOnly
}

/// A floating, non-activating HUD that appears while recording/transcribing and
/// shows a live audio equalizer so the user can clearly see something's happening.
///
/// It must never steal keyboard focus (otherwise the synthetic ⌘V would paste
/// into the HUD's app instead of the user's target app), hence the non-activating
/// panel that ignores mouse events.
@MainActor
final class RecordingIndicatorController {
    private var panel: NSPanel?
    private var hideWorkItem: DispatchWorkItem?

    private let size = NSSize(width: 260, height: 64)

    func show(appState: AppState, recorder: AudioRecorder) {
        hideWorkItem?.cancel()
        hideWorkItem = nil

        if panel == nil {
            panel = makePanel(appState: appState, recorder: recorder)
        }
        position(panel)
        panel?.orderFrontRegardless()
    }

    /// Keeps the HUD up briefly (to show the outcome) then fades it out.
    func scheduleHide(after seconds: TimeInterval) {
        hideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.hideNow()
        }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    func hideNow() {
        hideWorkItem?.cancel()
        hideWorkItem = nil
        panel?.orderOut(nil)
    }

    private func makePanel(appState: AppState, recorder: AudioRecorder) -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

        let host = NSHostingView(
            rootView: RecordingIndicatorView(appState: appState, recorder: recorder)
        )
        host.frame = NSRect(origin: .zero, size: size)
        panel.contentView = host
        return panel
    }

    private func position(_ panel: NSPanel?) {
        guard let panel, let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        let x = visible.midX - size.width / 2
        let y = visible.minY + 120 // a bit above the Dock / bottom edge
        panel.setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: true)
    }
}

/// The HUD contents. Switches between recording (equalizer), transcribing
/// (spinner), and a brief outcome message.
struct RecordingIndicatorView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var recorder: AudioRecorder

    var body: some View {
        HStack(spacing: 12) {
            content
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.white.opacity(0.12), lineWidth: 1)
        )
        .padding(6)
    }

    @ViewBuilder
    private var content: some View {
        if appState.showModeNotification && appState.status == .idle {
            Image(systemName: appState.currentMode.symbolName)
                .foregroundStyle(Color.accentColor)
                .font(.system(size: 16, weight: .semibold))
            Text("Mode: \(appState.currentMode.displayName)")
                .font(.system(size: 13, weight: .medium))
        } else {
            switch appState.status {
            case .recording:
                Image(systemName: "mic.fill")
                    .foregroundStyle(.red)
                    .font(.system(size: 16, weight: .semibold))
                Equalizer(level: recorder.level)
                Text("Recording")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)

            case .transcribing:
                ProgressView()
                    .controlSize(.small)
                Text("Transcribing…")
                    .font(.system(size: 13, weight: .medium))

            case .idle:
                outcomeContent
            }
        }
    }

    @ViewBuilder
    private var outcomeContent: some View {
        if appState.lastOutcome == .error {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(appState.lastError?.shortMessage ?? "Error")
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)
        } else {
            switch appState.pasteState {
            case .pasted:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text("Pasted").font(.system(size: 13, weight: .medium))
            case .copiedOnly:
                Image(systemName: "doc.on.clipboard.fill").foregroundStyle(.blue)
                Text("Copied — press ⌘V").font(.system(size: 13, weight: .medium))
            case .none:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text("Done").font(.system(size: 13, weight: .medium))
            }
        }
    }
}

/// A small animated equalizer driven by the live mic level. Uses a timeline so
/// the bars keep dancing smoothly between level samples.
private struct Equalizer: View {
    let level: Float
    private let barCount = 5

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 3) {
                ForEach(0..<barCount, id: \.self) { index in
                    Capsule()
                        .fill(.red.gradient)
                        .frame(width: 4, height: barHeight(index: index, time: t))
                }
            }
            .frame(height: 28)
        }
    }

    private func barHeight(index: Int, time: Double) -> CGFloat {
        let minH: CGFloat = 4
        let maxH: CGFloat = 28
        // A floor so bars wiggle a little even in silence.
        let amplitude = max(0.12, CGFloat(level))
        let phase = Double(index) * 0.9
        let wobble = (sin(time * 9 + phase) + 1) / 2            // 0...1
        let value = amplitude * (0.45 + 0.55 * CGFloat(wobble)) // mix level + motion
        return minH + value * (maxH - minH)
    }
}
