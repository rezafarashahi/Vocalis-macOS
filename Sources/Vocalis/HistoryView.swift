import SwiftUI

/// A window listing recent transcriptions with copy/delete actions.
struct HistoryView: View {
    @ObservedObject var history: HistoryStore
    @ObservedObject var settings: SettingsStore

    @State private var selection: TranscriptItem.ID?

    init(appState: AppState) {
        self.history = appState.history
        self.settings = appState.settings
    }

    var body: some View {
        VStack(spacing: 0) {
            if history.items.isEmpty {
                emptyState
            } else {
                list
            }
            footer
        }
        .frame(minWidth: 460, minHeight: 420)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)
            Text("No transcripts yet")
                .font(.headline)
            if !settings.saveHistory {
                Text("History saving is turned off in Settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var list: some View {
        List(selection: $selection) {
            ForEach(history.items) { item in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Label(item.mode.displayName, systemImage: item.mode.symbolName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(item.date, format: .dateTime.month().day().hour().minute())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text(item.text)
                        .lineLimit(4)
                        .textSelection(.enabled)
                }
                .padding(.vertical, 4)
                .contextMenu {
                    Button("Copy") { ClipboardInserter.copy(item.text) }
                    Button("Delete", role: .destructive) { history.delete(item) }
                }
                .tag(item.id)
            }
        }
        .listStyle(.inset)
    }

    private var footer: some View {
        HStack {
            Button {
                if let id = selection, let item = history.items.first(where: { $0.id == id }) {
                    ClipboardInserter.copy(item.text)
                }
            } label: {
                Label("Copy Selected", systemImage: "doc.on.doc")
            }
            .disabled(selection == nil)

            Spacer()

            Button(role: .destructive) {
                history.clear()
                selection = nil
            } label: {
                Label("Delete History", systemImage: "trash")
            }
            .disabled(history.items.isEmpty)
        }
        .padding()
    }
}
