import Foundation
import Combine

/// A single saved transcription.
struct TranscriptItem: Identifiable, Codable, Equatable {
    let id: UUID
    let date: Date
    let text: String
    let mode: PromptMode

    init(id: UUID = UUID(), date: Date = Date(), text: String, mode: PromptMode) {
        self.id = id
        self.date = date
        self.text = text
        self.mode = mode
    }
}

/// Stores recent transcriptions locally as JSON in Application Support.
/// History is only written when the user enables it in Settings.
@MainActor
final class HistoryStore: ObservableObject {
    @Published private(set) var items: [TranscriptItem] = []

    private let maxItems = 200
    private let fileURL: URL

    init() {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first!
            .appendingPathComponent("Vocalis", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        self.fileURL = base.appendingPathComponent("history.json")
        load()
    }

    func add(text: String, mode: PromptMode) {
        let item = TranscriptItem(text: text, mode: mode)
        items.insert(item, at: 0)
        if items.count > maxItems {
            items = Array(items.prefix(maxItems))
        }
        save()
    }

    func delete(_ item: TranscriptItem) {
        items.removeAll { $0.id == item.id }
        save()
    }

    func clear() {
        items.removeAll()
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([TranscriptItem].self, from: data) {
            items = decoded
        }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        guard let data = try? encoder.encode(items) else { return }
        try? data.write(to: fileURL, options: [.atomic])
    }
}
