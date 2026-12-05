import AppKit
import CoincideCore
import SwiftUI

struct OverviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        PageScroll(title: heroTitle, subtitle: LocalizedStringKey(heroSubtitle)) {
            if model.mailNeedsRestart { restartMailCard }
            status
            if case .waitingForMail = model.state { turnOnCard }
            if case .needsModel = model.state { needsModelCard }
            Group_(title: "Last 7 days") { stats }
            Group_(title: "Recent") { recent }
        }
    }

    private var heroTitle: LocalizedStringKey {
        if model.mailNeedsRestart { return "Mail needs a restart" }
        switch model.state {
        case .active: return "Your mail is being filtered"
        case .paused: return "Filtering is paused"
        case .waitingForMail: return "One step left"
        case .needsModel: return "Finish setting up"
        }
    }

    private var heroSubtitle: String {
        if model.mailNeedsRestart { return "No mail is being checked until Mail is restarted." }
        switch model.state {
        case .active, .paused:
            return model.settings.mode == .moveToJunk ? "Spam, scams and phishing go to Junk." : "Watch Only: unwanted mail is flagged and nothing moves."
        case .waitingForMail: return "Turn Coincide on in Mail to start."
        case .needsModel(let problem): return "To use \(model.preset.shortName), \(problem)."
        }
    }

    private var status: some View {
        @Bindable var model = model
        return Card(padding: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    Image(systemName: model.settings.enabled ? "checkmark.seal.fill" : "pause.circle.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(model.state.color)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Filter new mail").font(.headline)
                        Text(model.settings.enabled ? "On. Every new message in your Inbox is checked." : "Off. New mail is left alone.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("Filter new mail", isOn: $model.settings.enabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.large)
                }
                .padding(18)
                RowDivider()
                HStack(spacing: 8) {
                    StatusChip(text: model.isLinkedToMail ? "Linked to Mail" : "Not linked to Mail",
                               symbol: model.isLinkedToMail ? "link" : "link.badge.plus",
                               color: model.isLinkedToMail ? .green : .orange)
                    Button { model.page = .model } label: {
                        StatusChip(text: LocalizedStringKey(model.modelName), symbol: "cpu", color: .secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Change the model")
                    if model.settings.fallbackEnabled, let fallback = model.settings.fallbackSettings {
                        StatusChip(text: "Fallback: \(ClassifierFactory.sourceName(for: fallback))", symbol: "arrow.triangle.branch", color: .secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            }
        }
    }

    private var restartMailCard: some View {
        Card {
            HStack(spacing: 14) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 26)).foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Restart Mail to finish updating").font(.headline)
                    Text("Coincide was updated while Mail was open. Mail checks no mail until it is restarted.").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Restart Mail") { MailRestart.restartMail { model.refresh() } }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
        }
    }

    private var turnOnCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Turn Coincide on in Mail").font(.headline)
                    Text("Mail has to be told to use the extension. This is done once.").foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 10) {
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
                .controlSize(.large)
            }
        }
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)")
                .font(.caption.weight(.bold))
                .foregroundStyle(.tint)
                .frame(width: 22, height: 22)
                .background(.tint.opacity(0.14), in: Circle())
            Text(text)
        }
    }

    private var needsModelCard: some View {
        Card {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("The model isn't ready").font(.headline)
                    Text("Until it is, new mail stays in your Inbox unchecked.").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Set Up Model") { model.page = .model }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
        }
    }

    private var stats: some View {
        Card(padding: 0) {
            HStack(spacing: 0) {
                Stat(value: model.checkedCount, label: "Checked", color: .primary)
                statDivider
                Stat(value: model.caughtCount, label: "Caught", color: .red)
                statDivider
                Stat(value: model.keptCount, label: "Kept", color: .green)
                statDivider
                Stat(value: model.problemCount, label: "Not checked", color: model.problemCount > 0 ? .orange : .primary)
            }
        }
    }

    private var statDivider: some View {
        Rectangle().fill(Theme.hairline).frame(width: 1).padding(.vertical, 14)
    }

    private var recent: some View {
        Card(padding: 0) {
            if model.entries.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "tray").font(.title).foregroundStyle(.tertiary)
                    Text("Decisions appear here as mail arrives.").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(model.entries.prefix(5).enumerated()), id: \.element.id) { index, entry in
                        if index > 0 { RowDivider(inset: 60) }
                        ActivityRow(entry: entry)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 11)
                    }
                    RowDivider(inset: 0)
                    Button("Show All Activity") { model.page = .activity }
                        .buttonStyle(.plain)
                        .foregroundStyle(.tint)
                        .padding(.vertical, 11)
                }
            }
        }
    }
}

struct Stat: View {
    let value: Int
    let label: LocalizedStringKey
    let color: Color

    var body: some View {
        VStack(spacing: 2) {
            Text(value, format: .number)
                .font(.system(size: 32, weight: .semibold, design: .serif))
                .foregroundStyle(color)
                .contentTransition(.numericText())
            Text(label).font(.callout).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
    }
}

struct ActivityRow: View {
    let entry: HistoryEntry

    var body: some View {
        HStack(spacing: 12) {
            IconBadge(symbol: entry.symbol, color: entry.color, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.senderName).fontWeight(.semibold).lineLimit(1)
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
