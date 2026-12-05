import CoincideCore
import SwiftUI

struct RulesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        PageScroll {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("When mail is spam or phishing")
                HStack(spacing: 10) {
                    ModeCard(title: "Move it to Junk", detail: "It leaves your Inbox on every device.", symbol: "xmark.bin.fill",
                             isSelected: model.settings.mode == .moveToJunk) { model.settings.mode = .moveToJunk }
                    ModeCard(title: "Watch only", detail: "It gets an orange flag and nothing moves.", symbol: "flag.fill",
                             isSelected: model.settings.mode == .watchOnly) { model.settings.mode = .watchOnly }
                }
                Text("No model is perfect, so look in Junk now and then.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("Your own rules", subtitle: "Plain sentences that tell the model what you count as spam.")
                Card(padding: 10) {
                    TextEditor(text: $model.settings.customInstructions)
                        .font(.body)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 80)
                        .overlay(alignment: .topLeading) {
                            if model.settings.customInstructions.isEmpty {
                                Text("Recruiter outreach is spam. Anything from my bank is legitimate.")
                                    .foregroundStyle(.tertiary)
                                    .padding(.leading, 5)
                                    .allowsHitTesting(false)
                            }
                        }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("Senders", subtitle: "These skip the model. An address wins over its domain.")
                HStack(alignment: .top, spacing: 12) {
                    SenderListEditor(title: "Never Spam", symbol: "checkmark.circle.fill", color: .green, entries: $model.settings.neverSpam)
                    SenderListEditor(title: "Always Spam", symbol: "xmark.circle.fill", color: .red, entries: $model.settings.alwaysSpam)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("What the model sees")
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle("Send the message text", isOn: $model.settings.sendBody)
                        if model.settings.sendBody {
                            Stepper("Up to \(model.settings.maxBodyCharacters) characters", value: $model.settings.maxBodyCharacters, in: 500...20000, step: 500)
                        }
                        Text("The sender, recipients, subject and a few headers are always sent. With the text off, the model judges on those alone and misses more.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

struct ModeCard: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let symbol: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: symbol)
                        .font(.title3)
                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    Spacer()
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                }
                Text(title).fontWeight(.medium)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? AnyShapeStyle(Color.accentColor.opacity(0.12)) : AnyShapeStyle(.background.secondary),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator.opacity(0.5)), lineWidth: isSelected ? 1.5 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
        Card(padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Label(title, systemImage: symbol)
                    .fontWeight(.medium)
                    .foregroundStyle(color)
                if entries.isEmpty {
                    Text("No senders yet.").font(.callout).foregroundStyle(.tertiary)
                }
                ForEach(entries, id: \.self) { entry in
                    HStack {
                        Text(entry).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button("Remove \(entry)", systemImage: "minus.circle") {
                            entries.removeAll { $0 == entry }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                    }
                }
                HStack {
                    TextField("Address or domain", text: $draft, prompt: Text(verbatim: "Address or domain"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(add)
                    Button("Add", action: add)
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
