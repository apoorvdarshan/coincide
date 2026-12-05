import AppKit
import CoincideCore
import SwiftUI

struct SetupView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section("Mail") {
                Toggle("Filter new mail", isOn: $model.settings.enabled)
                LabeledContent("Turn on the extension") {
                    VStack(alignment: .trailing, spacing: 6) {
                        Text("In Mail, choose Mail > Settings > Extensions and select Coincide.")
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                        Button("Open Mail") {
                            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.mail") {
                                NSWorkspace.shared.openApplication(at: url, configuration: .init())
                            }
                        }
                    }
                }
            }

            Section("Model") {
                Picker("Judge mail with", selection: Binding(get: { model.preset }, set: { model.choose($0) })) {
                    ForEach(ProviderPreset.all) { preset in
                        Text(preset.name).tag(preset)
                    }
                }

                if model.settings.provider == .appleIntelligence {
                    if let problem = model.appleIntelligenceProblem {
                        Label("Not available: \(problem).", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    } else {
                        Text("Mail is judged on this Mac. No email leaves it.")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    TextField("Server address", text: $model.settings.baseURL, prompt: Text("https://example.com/v1"))
                        .disabled(model.preset.id != "custom")
                    SecureField("API key", text: $model.apiKey, prompt: Text(model.preset.needsKey ? "Required" : "Only if your server needs one"))
                        .onSubmit { model.saveKey() }
                    HStack {
                        Button("Save Key") { model.saveKey() }
                        if let status = model.keyStatus { Text(status).foregroundStyle(.secondary) }
                    }
                    HStack {
                        TextField("Model", text: $model.settings.model, prompt: Text("Model name"))
                        if !model.models.isEmpty {
                            Menu("Choose") {
                                ForEach(model.models, id: \.self) { name in
                                    Button(name) { model.settings.model = name }
                                }
                            }
                            .fixedSize()
                        }
                    }
                    Text(model.preset.isLocal
                         ? "Mail is sent to a model server on your Mac or local network."
                         : "Each new email's sender, subject and headers are sent to this service, with its text unless you turn that off under Rules.")
                        .foregroundStyle(.secondary)
                }

                HStack {
                    Button("Check Connection") { Task { await model.checkConnection() } }
                        .disabled(model.isChecking)
                    if model.isChecking { ProgressView().controlSize(.small) }
                    if let status = model.connectionStatus { Text(status).foregroundStyle(.secondary) }
                }
            }

            if let error = model.saveError {
                Label("Settings could not be saved: \(error)", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
            }
        }
        .formStyle(.grouped)
    }
}
