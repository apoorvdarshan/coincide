import CoincideCore
import SwiftUI

struct ModelView: View {
    @Environment(AppModel.self) private var model
    @State private var showKey = false

    var body: some View {
        PageScroll(title: "Model", subtitle: "Choose what reads each message and decides.") {
            presetGroup("On this Mac", note: "Mail never leaves your Mac or your network.",
                        presets: ProviderPreset.all.filter(\.isLocal))
            presetGroup("With your own key", note: "Mail is sent to the service you choose.",
                        presets: ProviderPreset.all.filter { !$0.isLocal && $0.cliTool == nil })
            presetGroup("Command-line tools", note: "Uses a tool you already installed and signed in to.",
                        presets: ProviderPreset.all.filter { $0.cliTool != nil })
            fallback
            if let error = model.saveError {
                Label("Settings could not be saved: \(error)", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
            }
        }
    }

    // MARK: Choices

    private func presetGroup(_ title: LocalizedStringKey, note: LocalizedStringKey, presets: [ProviderPreset]) -> some View {
        Group_(title: title, subtitle: note) {
            Card(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(presets.enumerated()), id: \.element.id) { index, preset in
                        if index > 0 { RowDivider(inset: 66) }
                        row(preset)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func row(_ preset: ProviderPreset) -> some View {
        let isSelected = preset == model.preset
        let missing = preset.cliTool.map { model.toolsChecked && !model.installedTools.contains($0) } ?? false
        Button {
            withAnimation(.snappy(duration: 0.25)) { model.choose(preset) }
        } label: {
            HStack(spacing: 12) {
                LogoTile(preset: preset)
                VStack(alignment: .leading, spacing: 2) {
                    Text(preset.shortName).font(.headline)
                    Text(missing ? "Not installed on this Mac." : preset.tagline)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
            .opacity(missing ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .disabled(missing)
        .accessibilityAddTraits(isSelected ? .isSelected : [])

        if isSelected {
            VStack(alignment: .leading, spacing: 14) {
                configuration
            }
            .padding(.leading, 66)
            .padding(.trailing, 18)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .transition(.opacity)
        }
    }

    // MARK: Settings for the chosen one

    @ViewBuilder
    private var configuration: some View {
        @Bindable var model = model
        switch model.settings.provider {
        case .appleIntelligence:
            if let problem = model.appleIntelligenceProblem {
                note("Not available: \(problem).", symbol: "exclamationmark.triangle.fill", color: .orange)
            } else {
                note("Ready. Mail is judged on this Mac and no email leaves it.", symbol: "checkmark.circle.fill", color: .green)
            }
            Text("It reads about the first 3,000 characters of a message and declines some kinds of mail. Those stay in your Inbox and show as Not Checked.")
                .font(.callout)
                .foregroundStyle(.secondary)
        case .cli:
            let tool = model.settings.cliTool
            if model.installedTools.contains(tool) {
                note("\(tool.name) is installed. Coincide runs it for each new message.", symbol: "checkmark.circle.fill", color: .green)
            }
            InsetField(label: "Model (optional)") {
                TextField("Model", text: $model.settings.model, prompt: Text("Leave empty for the tool's default"))
            }
            Text("Slower than the other choices, often several seconds a message, and it needs Coincide running, which Open at Login takes care of. The tool runs with its own file and command tools off or read-only, because email text is untrusted.")
                .font(.callout)
                .foregroundStyle(.secondary)
        case .openAICompatible, .anthropic:
            if model.preset.id == "custom" {
                InsetField(label: "Server address") {
                    TextField("Server address", text: $model.settings.baseURL, prompt: Text(verbatim: "https://example.com/v1"))
                }
            }
            InsetField(label: model.preset.needsKey ? "API key" : "API key (optional)") {
                HStack {
                    if showKey {
                        TextField("API key", text: $model.apiKey, prompt: Text("Paste your key"))
                    } else {
                        SecureField("API key", text: $model.apiKey, prompt: Text("Paste your key"))
                    }
                    Button(showKey ? "Hide" : "Show", systemImage: showKey ? "eye.slash" : "eye") { showKey.toggle() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                }
            }
            if let keyError = model.keyError {
                note("The key could not be saved: \(keyError)", symbol: "exclamationmark.triangle.fill", color: .red)
            }
            InsetField(label: "Model") {
                HStack {
                    TextField("Model", text: $model.settings.model, prompt: Text("Model name"))
                    if !model.models.isEmpty {
                        Menu("Choose") {
                            ForEach(model.models, id: \.self) { name in
                                Button(name) { model.settings.model = name }
                            }
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                }
            }
            HStack(spacing: 10) {
                Button(model.models.isEmpty ? "Connect" : "Reconnect") { Task { await model.checkConnection() } }
                    .disabled(model.isChecking)
                if model.isChecking { ProgressView().controlSize(.small) }
                connectionNote(model.connection, idle: "Connect loads the list of models. No email is sent.")
            }
            Text(model.preset.isLocal
                 ? "Mail goes to the model server on your Mac or local network."
                 : "Each new message's sender, subject and headers go to this service, and its text unless you turn that off under Rules. The key is stored on this Mac.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private func note(_ text: LocalizedStringKey, symbol: String, color: Color) -> some View {
        Label(text, systemImage: symbol).foregroundStyle(color)
    }

    @ViewBuilder
    private func connectionNote(_ result: AppModel.ConnectionResult?, idle: LocalizedStringKey?) -> some View {
        switch result {
        case .ok(let text):
            Label(text, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed(let text):
            Label(text, systemImage: "xmark.circle.fill").foregroundStyle(.red).lineLimit(3)
        case nil:
            if let idle { Text(idle).font(.callout).foregroundStyle(.secondary) }
        }
    }

    // MARK: Fallback

    private var fallback: some View {
        @Bindable var model = model
        return Group_(title: "Fallback", subtitle: "Asked when the model above fails, is over its limit or takes too long.") {
            Card(padding: 0) {
                VStack(spacing: 0) {
                    SettingRow(title: "Use a fallback model", isOn: $model.settings.fallbackEnabled.animation(.snappy(duration: 0.25)))
                    if model.settings.fallbackEnabled {
                        RowDivider()
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(spacing: 12) {
                                LogoTile(preset: model.fallbackPreset)
                                Picker("Fallback model", selection: Binding(get: { model.fallbackPreset }, set: { model.chooseFallback($0) })) {
                                    ForEach(ProviderPreset.all) { Text($0.shortName).tag($0) }
                                }
                                .labelsHidden()
                                .fixedSize()
                                Spacer()
                            }
                            if model.settings.fallbackProvider == .cli {
                                InsetField(label: "Model (optional)") {
                                    TextField("Model", text: $model.settings.fallbackModel, prompt: Text("Leave empty for the tool's default"))
                                }
                            } else if model.settings.fallbackProvider != .appleIntelligence {
                                if model.fallbackPreset.id == "custom" {
                                    InsetField(label: "Server address") {
                                        TextField("Server address", text: $model.settings.fallbackBaseURL, prompt: Text(verbatim: "https://example.com/v1"))
                                    }
                                }
                                InsetField(label: model.fallbackPreset.needsKey ? "API key" : "API key (optional)") {
                                    SecureField("API key", text: $model.fallbackKey, prompt: Text("Paste your key"))
                                }
                                InsetField(label: "Model") {
                                    HStack {
                                        TextField("Model", text: $model.settings.fallbackModel, prompt: Text("Model name"))
                                        if !model.fallbackModels.isEmpty {
                                            Menu("Choose") {
                                                ForEach(model.fallbackModels, id: \.self) { name in
                                                    Button(name) { model.settings.fallbackModel = name }
                                                }
                                            }
                                            .menuStyle(.borderlessButton)
                                            .fixedSize()
                                        }
                                    }
                                }
                                HStack(spacing: 10) {
                                    Button("Connect") { Task { await model.checkFallback() } }
                                        .disabled(model.isCheckingFallback)
                                    if model.isCheckingFallback { ProgressView().controlSize(.small) }
                                    connectionNote(model.fallbackConnection, idle: nil)
                                }
                            }
                            if let problem = model.fallbackProblem {
                                note("Not ready yet: \(problem).", symbol: "exclamationmark.triangle.fill", color: .orange)
                            } else if model.fallbackPreset == model.preset && model.settings.fallbackModel == model.settings.model {
                                note("This is the same model as above, so it will fail the same way.", symbol: "exclamationmark.triangle.fill", color: .orange)
                            }
                        }
                        .padding(18)
                    }
                }
            }
        }
    }
}
