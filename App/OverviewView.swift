import AppKit
import CoincideCore
import SwiftUI

struct OverviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        PageScroll {
            hero
            if case .waitingForMail = model.state { turnOnCard }
            if case .needsModel = model.state { needsModelCard }
            stats
            recent
        }
    }

    private var hero: some View {
        @Bindable var model = model
        return Card(padding: 20) {
            HStack(spacing: 16) {
                Image(systemName: heroSymbol)
                    .font(.system(size: 34, weight: .medium))
                    .foregroundStyle(model.state.color.gradient)
                    .frame(width: 56, height: 56)
                    .background(model.state.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(heroTitle).font(.title2.weight(.semibold))
                    Text(heroSubtitle).foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        StatusChip(text: model.isLinkedToMail ? "Linked to Mail" : "Not linked to Mail",
                                   symbol: model.isLinkedToMail ? "link" : "link.badge.plus",
                                   color: model.isLinkedToMail ? .green : .orange)
                        StatusChip(text: LocalizedStringKey(model.modelName), symbol: "cpu", color: .secondary)
                        if model.settings.fallbackEnabled {
                            StatusChip(text: "Fallback on", symbol: "arrow.triangle.branch", color: .secondary)
                        }
                    }
                    .padding(.top, 2)
                }
                Spacer()
                Toggle("Filter new mail", isOn: $model.settings.enabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.large)
            }
        }
    }

    private var heroSymbol: String {
        switch model.state {
        case .active: "checkmark.shield.fill"
        case .paused: "pause.circle.fill"
        case .waitingForMail: "envelope.badge.shield.half.filled.fill"
        case .needsModel: "exclamationmark.shield.fill"
        }
    }

    private var heroTitle: LocalizedStringKey {
        switch model.state {
        case .active: "Coincide is filtering your mail"
        case .paused: "Filtering is paused"
        case .waitingForMail: "One step left"
        case .needsModel: "Finish setting up"
        }
    }

    private var heroSubtitle: String {
        let action = model.settings.mode == .moveToJunk ? "Spam and phishing go to Junk" : "Watch Only: spam is flagged, nothing moves"
        switch model.state {
        case .active, .paused: return "\(action)."
        case .waitingForMail: return "Turn Coincide on in Mail to start."
        case .needsModel(let problem): return "To use \(model.preset.name), \(problem)."
        }
    }

    private var turnOnCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle("Turn Coincide on in Mail", subtitle: "Mail has to be told to use the extension. This is done once.")
                VStack(alignment: .leading, spacing: 8) {
                    step(1, "Open Mail, then choose Mail > Settings.")
                    step(2, "Click Extensions and select Coincide.")
                    step(3, "Come back here. This card goes away once Mail has it on.")
                }
                Button("Open Mail") {
                    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.mail") {
                        NSWorkspace.shared.openApplication(at: url, configuration: .init())
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)")
                .font(.caption.weight(.bold))
                .frame(width: 20, height: 20)
                .background(.tint.opacity(0.18), in: Circle())
            Text(text)
        }
    }

    private var needsModelCard: some View {
        Card {
            HStack {
                SectionTitle("The model isn't ready", subtitle: "Until it is, new mail stays in your Inbox unchecked.")
                Spacer()
                Button("Set Up Model") { model.page = .model }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private var stats: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Last 7 days")
            HStack(spacing: 12) {
                StatTile(value: model.checkedCount, label: "Checked", symbol: "envelope.open", color: .accentColor)
                StatTile(value: model.caughtCount, label: "Caught", symbol: "xmark.bin", color: .red)
                StatTile(value: model.keptCount, label: "Kept", symbol: "checkmark.circle", color: .green)
                StatTile(value: model.problemCount, label: "Not checked", symbol: "exclamationmark.triangle", color: .yellow)
            }
        }
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionTitle("Recent")
                Spacer()
                if !model.entries.isEmpty {
                    Button("Show All") { model.page = .activity }
                        .buttonStyle(.link)
                }
            }
            Card(padding: 0) {
                if model.entries.isEmpty {
                    Text("Decisions appear here as mail arrives.")
                        .foregroundStyle(.secondary)
                        .padding(16)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(model.entries.prefix(5).enumerated()), id: \.element.id) { index, entry in
                            if index > 0 { Divider().padding(.leading, 56) }
                            ActivityRow(entry: entry)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                        }
                    }
                }
            }
        }
    }
}

struct StatTile: View {
    let value: Int
    let label: LocalizedStringKey
    let symbol: String
    let color: Color

    var body: some View {
        Card(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(color)
                Text(value, format: .number)
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .contentTransition(.numericText())
                Text(label)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct ActivityRow: View {
    let entry: HistoryEntry

    var body: some View {
        HStack(spacing: 12) {
            IconBadge(symbol: entry.symbol, color: entry.color)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.senderName).fontWeight(.medium).lineLimit(1)
                    Spacer()
                    Text(entry.date, format: .relative(presentation: .named))
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                }
                Text(entry.subject.isEmpty ? "(no subject)" : entry.subject).lineLimit(1)
                Text(entry.reason)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

/// A small rounded label with a symbol, used for status.
struct StatusChip: View {
    let text: LocalizedStringKey
    let symbol: String
    let color: Color

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption.weight(.medium))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.13), in: Capsule())
    }
}
