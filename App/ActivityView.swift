import CoincideCore
import SwiftUI

struct ActivityView: View {
    @Environment(AppModel.self) private var model
    @State private var filter: Filter = .all
    @State private var search = ""
    @State private var selection: HistoryEntry.ID?
    @State private var confirmClear = false

    enum Filter: String, CaseIterable, Identifiable {
        case all, caught, kept, problems

        var id: String { rawValue }

        var title: LocalizedStringKey {
            switch self {
            case .all: "All"
            case .caught: "Caught"
            case .kept: "Kept"
            case .problems: "Not Checked"
            }
        }
    }

    private var shown: [HistoryEntry] {
        model.entries.filter { entry in
            switch filter {
            case .all: break
            case .caught: guard entry.isCaught else { return false }
            case .kept: guard entry.action == .kept else { return false }
            case .problems: guard entry.action == .failed else { return false }
            }
            guard !search.isEmpty else { return true }
            return entry.sender.localizedCaseInsensitiveContains(search)
                || entry.subject.localizedCaseInsensitiveContains(search)
                || entry.reason.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .lastTextBaseline) {
                PageHeader(title: "Activity", subtitle: "Every message Coincide checked, and why.")
                Spacer()
            }
            .padding(.horizontal, 36)
            .padding(.top, 22)
            .padding(.bottom, 14)
            if model.entries.isEmpty {
                ContentUnavailableView("No mail checked yet", systemImage: "tray",
                                       description: Text("Decisions appear here once Coincide is on in Mail and new mail arrives."))
            } else if shown.isEmpty {
                ContentUnavailableView.search
            } else {
                List(shown, selection: $selection) { entry in
                    ActivityRow(entry: entry)
                        .padding(.vertical, 4)
                        .contextMenu { senderActions(entry) }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
            }
            if let entry = shown.first(where: { $0.id == selection }) {
                RowDivider(inset: 0)
                detail(entry)
            }
        }
        .background(Theme.paper)
        .searchable(text: $search, prompt: "Sender, subject or reason")
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Show", selection: $filter) {
                    ForEach(Filter.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            ToolbarItem {
                Button("Clear History", systemImage: "trash") { confirmClear = true }
                    .disabled(model.entries.isEmpty)
            }
        }
        .confirmationDialog("Clear all history?", isPresented: $confirmClear) {
            Button("Clear History", role: .destructive) { model.clearHistory() }
        } message: {
            Text("This removes the list of decisions. It does not move any mail.")
        }
    }

    private func detail(_ entry: HistoryEntry) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                IconBadge(symbol: entry.symbol, color: entry.color, size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.title).font(.headline)
                    Text("\(entry.senderAddress) · \(entry.date.formatted(date: .abbreviated, time: .shortened))")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                Spacer()
                Menu("Sender") { senderActions(entry) }
                    .fixedSize()
            }
            Text(entry.subject.isEmpty ? "(no subject)" : entry.subject)
                .fontWeight(.medium)
                .textSelection(.enabled)
            Text(entry.reason).textSelection(.enabled)
            Text("Judged by \(entry.source) in \(entry.seconds, format: .number.precision(.fractionLength(1))) s")
                .font(.callout)
                .foregroundStyle(.tertiary)
            if entry.action == .failed { retryBar(entry) }
            correctionBar(entry)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
    }

    private func retryBar(_ entry: HistoryEntry) -> some View {
        HStack(spacing: 10) {
            Button("Try Again", systemImage: "arrow.clockwise") { Task { await model.tryAgain(entry) } }
                .buttonStyle(.bordered)
                .disabled(model.retrying.contains(entry.id))
            if model.retrying.contains(entry.id) {
                ProgressView().controlSize(.small)
                Text("Checking…").foregroundStyle(.secondary)
            } else if let note = model.retryNotes[entry.id] {
                Text(note).foregroundStyle(.secondary)
            }
        }
        .font(.callout)
    }

    /// Lets the person say a decision was wrong, so the model sees it as an example next time.
    @ViewBuilder
    private func correctionBar(_ entry: HistoryEntry) -> some View {
        HStack(spacing: 10) {
            if let correction = model.correction(for: entry) {
                Label(correction.wanted ? "You said this should be kept" : "You said this is spam",
                      systemImage: correction.wanted ? "hand.thumbsup.fill" : "hand.thumbsdown.fill")
                    .foregroundStyle(correction.wanted ? .green : .red)
                if correction.origin == .mail {
                    Text("(you moved it in Mail)").foregroundStyle(.secondary)
                }
                Button("Undo") { model.removeCorrection(correction.id) }
            } else {
                Text("Wrong?").foregroundStyle(.secondary)
                correctionButtons(entry)
                    .buttonStyle(.bordered)
            }
            Spacer()
        }
        .font(.callout)
        if model.correction(for: entry) == nil {
            Text("Coincide learns from this for next time. It does not move this message, so move it in Mail yourself if needed.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }

    @ViewBuilder
    private func correctionButtons(_ entry: HistoryEntry) -> some View {
        if entry.action != .kept {
            Button("Should Be Kept", systemImage: "hand.thumbsup") { model.correct(entry, wanted: true) }
        }
        if !entry.isCaught {
            Button("Should Be Spam", systemImage: "hand.thumbsdown") { model.correct(entry, wanted: false) }
        }
    }

    @ViewBuilder
    private func senderActions(_ entry: HistoryEntry) -> some View {
        if entry.action == .failed {
            Button("Try Again", systemImage: "arrow.clockwise") { Task { await model.tryAgain(entry) } }
                .disabled(model.retrying.contains(entry.id))
            Divider()
        }
        if model.correction(for: entry) == nil {
            correctionButtons(entry)
            Divider()
        }
        Button("Never Mark \(entry.senderAddress) as Spam") { model.add(entry.sender, to: .never) }
        Button("Always Mark \(entry.senderAddress) as Spam") { model.add(entry.sender, to: .always) }
    }
}
