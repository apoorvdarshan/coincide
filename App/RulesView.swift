import CoincideCore
import SwiftUI

struct RulesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        PageScroll(title: "Rules", subtitle: "What counts as unwanted, and what happens to it.") {
            Group_(title: "When mail is unwanted") {
                HStack(spacing: 12) {
                    ChoiceCard(title: "Move it to Junk", detail: "It leaves your Inbox on every device.", symbol: "xmark.bin.fill",
                               isSelected: model.settings.mode == .moveToJunk) { model.settings.mode = .moveToJunk }
                    ChoiceCard(title: "Watch only", detail: "It gets an orange flag and nothing moves.", symbol: "flag.fill",
                               isSelected: model.settings.mode == .watchOnly) { model.settings.mode = .watchOnly }
                }
            }

            Group_(title: "What to catch") {
                Card(padding: 0) {
                    VStack(spacing: 0) {
                        caughtRow("Spam", "Bulk junk, pills, gambling, fake giveaways.", "xmark.bin.fill")
                        RowDivider(inset: 60)
                        caughtRow("Scams", "Fake invoices, job offers, blackmail, crypto schemes.", "exclamationmark.octagon.fill")
                        RowDivider(inset: 60)
                        caughtRow("Phishing", "Fake sign-in, delivery and payment notices.", "exclamationmark.shield.fill")
                        RowDivider(inset: 60)
                        HStack(spacing: 12) {
                            IconBadge(symbol: "megaphone.fill", color: .accentColor, size: 30)
                            SettingRowBody(title: "Cold pitches", detail: "Sales, SEO, guest-post and outreach mail from strangers.")
                            Spacer()
                            Toggle("Cold pitches", isOn: $model.settings.catchColdPitches)
                                .labelsHidden()
                                .toggleStyle(.switch)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                    }
                }
                Text("No model is perfect, so look in Junk now and then.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }

            Group_(title: "Your own rules", subtitle: "Plain sentences that tell the model what you count as unwanted. Switch a rule off to pause it.") {
                CustomRulesEditor(rules: $model.settings.customRules)
            }

            Group_(title: "Learning from your corrections",
                   subtitle: "Emails you corrected are shown to the model as examples, so it judges similar mail your way.") {
                CorrectionsEditor()
            }

            Group_(title: "Senders", subtitle: "These skip the model. An address wins over its domain.") {
                HStack(alignment: .top, spacing: 12) {
                    SenderListEditor(title: "Never Spam", symbol: "checkmark.circle.fill", color: .green, entries: $model.settings.neverSpam)
                    SenderListEditor(title: "Always Spam", symbol: "xmark.circle.fill", color: .red, entries: $model.settings.alwaysSpam)
                }
                if !model.settings.allowedFromJunk.isEmpty {
                    AllowedFromJunkList(entries: $model.settings.allowedFromJunk)
                }
            }

            Group_(title: "What the model sees") {
                Card(padding: 0) {
                    VStack(spacing: 0) {
                        SettingRow(title: "Send the message text",
                                   detail: "The sender, subject and a few headers are always sent. Without the text the model misses more.",
                                   isOn: $model.settings.sendBody)
                        if model.settings.sendBody {
                            RowDivider()
                            HStack {
                                Text("Up to \(model.settings.maxBodyCharacters) characters")
                                Spacer()
                                Stepper("Text length", value: $model.settings.maxBodyCharacters, in: 500...20000, step: 500)
                                    .labelsHidden()
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                        }
                    }
                }
            }
        }
    }

    private func caughtRow(_ title: LocalizedStringKey, _ detail: LocalizedStringKey, _ symbol: String) -> some View {
        HStack(spacing: 12) {
            IconBadge(symbol: symbol, color: .red, size: 30)
            SettingRowBody(title: title, detail: detail)
            Spacer()
            Text("Always").font(.callout).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }
}

struct SettingRowBody: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(detail).font(.callout).foregroundStyle(.secondary)
        }
    }
}

/// The learn-from-Mail switch and the list of corrections, each removable.
struct CorrectionsEditor: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Card(padding: 0) {
            VStack(spacing: 0) {
                SettingRow(title: "Learn from what I do in Mail",
                           detail: "Move a message from Junk to your Inbox, and Coincide keeps mail from that address from then on. Move one into Junk, and it learns that mail like it is unwanted. Mail asks once for permission. If Mail's own junk filter is on, its moves count too.",
                           isOn: $model.settings.learnFromMail)
                if model.settings.learnFromMail {
                    HStack(spacing: 8) {
                        if let problem = model.mailLearningProblem {
                            Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        } else if let last = model.lastMailCheck {
                            Text("Last looked \(last.formatted(date: .omitted, time: .shortened)).").foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(model.isCheckingMail ? "Looking…" : "Look Now") {
                            model.refresh()
                            Task { await model.checkMailMoves() }
                        }
                        .disabled(model.isCheckingMail)
                    }
                    .font(.callout)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 12)
                }
                RowDivider()
                if model.settings.corrections.isEmpty {
                    Text("No corrections yet. Choose Should Be Spam or Should Be Kept on a message in Activity.")
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                }
                ForEach(model.settings.corrections.reversed()) { correction in
                    HStack(spacing: 12) {
                        Image(systemName: correction.wanted ? "hand.thumbsup.fill" : "hand.thumbsdown.fill")
                            .foregroundStyle(correction.wanted ? .green : .red)
                            .frame(width: 18)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(correction.subject.isEmpty ? "(no subject)" : correction.subject).lineLimit(1)
                            Text("\(correction.wanted ? "Should be kept" : "Spam") · \(SenderRules.bareAddress(correction.sender))\(correction.origin == .mail ? " · from Mail" : "")")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Button("Remove correction", systemImage: "minus.circle.fill") {
                            model.removeCorrection(correction.id)
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                }
            }
        }
        .onChange(of: model.settings.learnFromMail) { _, isOn in
            if isOn { Task { await model.checkMailMoves() } }
        }
    }
}

/// The person's own rules as a list: each has an on/off switch and can be edited or removed, and new ones are added below.
struct CustomRulesEditor: View {
    @Binding var rules: [CustomRule]
    @State private var draft = ""

    var body: some View {
        Card(padding: 0) {
            VStack(spacing: 0) {
                ForEach($rules) { $rule in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        TextField("Rule", text: $rule.text, axis: .vertical)
                            .labelsHidden()
                            .textFieldStyle(.plain)
                            .foregroundStyle(rule.enabled ? .primary : .secondary)
                        Toggle("Use this rule", isOn: $rule.enabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                        Button("Remove rule", systemImage: "minus.circle.fill") {
                            rules.removeAll { $0.id == rule.id }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    RowDivider()
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    TextField("New rule", text: $draft,
                              prompt: Text("Recruiter outreach is unwanted."), axis: .vertical)
                        .labelsHidden()
                        .textFieldStyle(.plain)
                        .lineLimit(1...6)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Theme.inset, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .onSubmit(add)
                    Button("Add rule", systemImage: "plus.circle.fill", action: add)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .font(.title2)
                        .foregroundStyle(.tint)
                        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(12)
            }
        }
    }

    private func add() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        rules.append(CustomRule(text: text))
        draft = ""
    }
}

/// Addresses the person rescued from Junk in Mail, each removable.
struct AllowedFromJunkList: View {
    @Binding var entries: [String]

    var body: some View {
        Card(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Label("Moved out of Junk", systemImage: "tray.and.arrow.up.fill")
                    .font(.headline)
                    .foregroundStyle(.green)
                Text("You moved mail from these addresses out of Junk, so it is kept when the message proves it is really from them. Otherwise the model decides.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                ForEach(entries.reversed(), id: \.self) { entry in
                    HStack {
                        Text(entry).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button("Remove \(entry)", systemImage: "minus.circle.fill") {
                            entries.removeAll { $0 == entry }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .foregroundStyle(.tertiary)
                    }
                }
            }
        }
    }
}

/// A list of addresses and domains with a field to add one and a button to remove each.
struct SenderListEditor: View {
    let title: LocalizedStringKey
    let symbol: String
    let color: Color
    @Binding var entries: [String]
    @State private var draft = ""

    var body: some View {
        Card(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Label(title, systemImage: symbol)
                    .font(.headline)
                    .foregroundStyle(color)
                if entries.isEmpty {
                    Text("No senders yet.").font(.callout).foregroundStyle(.tertiary)
                }
                ForEach(entries, id: \.self) { entry in
                    HStack {
                        Text(entry).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button("Remove \(entry)", systemImage: "minus.circle.fill") {
                            entries.removeAll { $0 == entry }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .foregroundStyle(.tertiary)
                    }
                }
                HStack(spacing: 8) {
                    TextField("Address or domain", text: $draft, prompt: Text(verbatim: "Address or domain"))
                        .labelsHidden()
                        .textFieldStyle(.plain)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Theme.inset, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .onSubmit(add)
                    Button("Add", systemImage: "plus.circle.fill", action: add)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .font(.title2)
                        .foregroundStyle(.tint)
                        .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func add() {
        let entry = draft.trimmingCharacters(in: .whitespaces).lowercased()
        guard !entry.isEmpty else { return }
        if !entries.contains(entry) { entries.append(entry) }
        draft = ""
    }
}
