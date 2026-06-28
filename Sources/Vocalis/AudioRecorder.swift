import Foundation
import AVFoundation

/// Records microphone audio to a temporary WAV file (16 kHz, mono, 16-bit PCM).
/// WAV is used because it is one of Gemini's directly supported audio formats.
@MainActor
final class AudioRecorder: NSObject, ObservableObject {
    private var recorder: AVAudioRecorder?
    private(set) var currentFileURL: URL?
    private var startTime: Date?

    /// Minimum useful recording length; shorter clips are rejected.
    private let minimumDuration: TimeInterval = 0.4

    /// Audio level (0...1) for simple UI feedback, updated while recording.
    @Published var level: Float = 0

    private var levelTimer: Timer?

    var isRecording: Bool { recorder?.isRecording ?? false }

    /// Starts a new recording. Throws `AppError.recordingFailed` on failure.
    func start() throws -> URL {
        // Clean up any previous session.
        stopLevelTimer()

        let cacheDir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Vocalis", isDirectory: true)
        try FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)

        let url = cacheDir.appendingPathComponent("recording-\(UUID().uuidString).wav")

        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: 16_000.0,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]

        do {
            let newRecorder = try AVAudioRecorder(url: url, settings: settings)
            newRecorder.delegate = self
            newRecorder.isMeteringEnabled = true
            guard newRecorder.record() else {
                throw AppError.recordingFailed("Could not start the microphone.")
            }
            recorder = newRecorder
            currentFileURL = url
            startTime = Date()
            startLevelTimer()
            return url
        } catch let error as AppError {
            throw error
        } catch {
            throw AppError.recordingFailed(error.localizedDescription)
        }
    }

    /// Stops recording and returns the finished file URL.
    /// Throws `AppError.recordingTooShort` if the clip is unusably brief.
    @discardableResult
    func stop() throws -> URL {
        stopLevelTimer()
        level = 0

        guard let recorder, let url = currentFileURL else {
            throw AppError.recordingFailed("No active recording.")
        }
        let duration = startTime.map { Date().timeIntervalSince($0) } ?? 0
        recorder.stop()
        self.recorder = nil
        startTime = nil

        if duration < minimumDuration {
            try? FileManager.default.removeItem(at: url)
            currentFileURL = nil
            throw AppError.recordingTooShort
        }
        return url
    }

    /// Cancels an in-progress recording and discards the file.
    func cancel() {
        stopLevelTimer()
        level = 0
        recorder?.stop()
        recorder = nil
        startTime = nil
        if let url = currentFileURL {
            try? FileManager.default.removeItem(at: url)
        }
        currentFileURL = nil
    }

    /// Removes a temporary recording file from disk.
    func cleanUp(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
        if url == currentFileURL { currentFileURL = nil }
    }

    private func startLevelTimer() {
        levelTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let recorder = self.recorder else { return }
                recorder.updateMeters()
                let power = recorder.averagePower(forChannel: 0)
                // Convert dBFS (-160...0) into a rough 0...1 range.
                let normalized = max(0, min(1, (power + 60) / 60))
                self.level = normalized
            }
        }
    }

    private func stopLevelTimer() {
        levelTimer?.invalidate()
        levelTimer = nil
    }
}

extension AudioRecorder: AVAudioRecorderDelegate {
    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        // PCM recording rarely hits encoding errors; surface defensively.
        Task { @MainActor in
            self.cancel()
        }
    }
}
