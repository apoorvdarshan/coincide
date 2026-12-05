import CoincideCore
import SwiftUI

struct HistoryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            if model.entries.isEmpty {
                ContentUnavailableView("No mail checked yet", systemImage: "tray",
                                       description: Text("Decisions appear here once the extension is on in Mail and new mail arrives."))
            } else {
                Table(model.entries) {
                    TableColumn("Date") { Text($0.date, format: .dateTime.month().day().hour().minute()) }
                        .width(min: 90, ideal: 110)
                    TableColumn("From") { Text($0.sender).lineLimit(1) }
                        .width(min: 110, ideal: 160)
                    TableColumn("Subject") { Text($0.subject).lineLimit(1) }
                        .width(min: 120, ideal: 190)
                    TableColumn("Result") { entry in
                        Label(Self.title(entry), systemImage: Self.symbol(entry))
                            .foregroundStyle(Self.color(entry))
                    }
                    .width(min: 100, ideal: 120)
                    TableColumn("Why") { Text($0.reason).lineLimit(2).help($0.reason) }
                    TableColumn("By") { Text($0.source).lineLimit(1) }
                        .width(min: 70, ideal: 110)
                }
            }
            Divider()
            HStack {
                Text("Kept on this Mac only. The newest \(model.entries.count) are shown.")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Refresh") { model.reloadHistory() }
                Button("Clear", role: .destructive) { model.clearHistory() }
                    .disabled(model.entries.isEmpty)
            }
            .padding(10)
        }
        .onAppear { model.reloadHistory() }
    }

    static func title(_ entry: HistoryEntry) -> String {
        switch entry.action {
        case .kept: return "Kept"
        case .movedToJunk: return entry.verdict == .phishing ? "Phishing, moved" : "Spam, moved"
        case .flagged: return entry.verdict == .phishing ? "Phishing, flagged" : "Spam, flagged"
        case .skipped: return "Skipped"
        case .failed: return "Not checked"
        }
    }

    static func symbol(_ entry: HistoryEntry) -> String {
        switch entry.action {
        case .kept: return "checkmark.circle"
        case .movedToJunk: return "xmark.bin"
        case .flagged: return "flag"
        case .skipped: return "pause.circle"
        case .failed: return "exclamationmark.triangle"
        }
    }

    static func color(_ entry: HistoryEntry) -> Color {
        switch entry.action {
        case .kept: return .green
        case .movedToJunk: return .red
        case .flagged: return .orange
        case .skipped: return .secondary
        case .failed: return .yellow
        }
    }
}
