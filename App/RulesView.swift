import CoincideCore
import SwiftUI

struct RulesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section("When mail is spam or phishing") {
                Picker("Action", selection: $model.settings.mode) {
                    Text("Move it to Junk").tag(FilterMode.moveToJunk)
                    Text("Watch only: flag it orange, move nothing").tag(FilterMode.watchOnly)
                }
                .pickerStyle(.radioGroup)
                Text("No model is perfect, so look in Junk now and then. Watch Only lets you see what would move without moving it.")
                    .foregroundStyle(.secondary)
            }

            Section("What the model sees") {
                Toggle("Send the message text", isOn: $model.settings.sendBody)
                if model.settings.sendBody {
                    Stepper("Up to \(model.settings.maxBodyCharacters) characters", value: $model.settings.maxBodyCharacters, in: 500...20000, step: 500)
                }
                Text("With this off, only the sender, recipients, subject and a few headers are sent.")
                    .foregroundStyle(.secondary)
            }

            Section("Your own rules") {
                TextEditor(text: $model.settings.customInstructions)
                    .frame(minHeight: 70)
                    .font(.body)
                Text("Plain sentences, such as “Recruiter outreach is spam” or “Anything from my bank is legitimate”.")
                    .foregroundStyle(.secondary)
            }

            Section("Senders") {
                SenderListEditor(title: "Never Spam", entries: $model.settings.neverSpam)
                SenderListEditor(title: "Always Spam", entries: $model.settings.alwaysSpam)
                Text("One address or domain per line. These skip the model, and an address wins over its domain.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// Edits a list of addresses and domains as one entry per line.
struct SenderListEditor: View {
    let title: String
    @Binding var entries: [String]
    @State private var text = ""

    var body: some View {
        LabeledContent(title) {
            TextEditor(text: $text)
                .frame(minHeight: 60)
                .font(.body.monospaced())
        }
        .onAppear { text = entries.joined(separator: "\n") }
        .onChange(of: text) { _, new in
            entries = new.split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        }
    }
}
