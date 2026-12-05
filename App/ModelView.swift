import CoincideCore
import SwiftUI

struct ModelView: View {
    @Environment(AppModel.self) private var model
    @State private var showKey = false

    private let columns = [GridItem(.adaptive(minimum: 200), spacing: 10)]

    var body: some View {
        PageScroll {
            group("On this Mac", subtitle: "Mail never leaves your Mac or your network.", presets: ProviderPreset.all.filter(\.isLocal))
            group("With your own key", subtitle: "Mail is sent to the service you choose.", presets: ProviderPreset.all.filter { !$0.isLocal })
            configuration
            if let error = model.saveError {
                Label("Settings could not be saved: \(error)", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
            }
        }
    }

    private func group(_ title: LocalizedStringKey, subtitle: LocalizedStringKey, presets: [ProviderPreset]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title, subtitle: subtitle)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                ForEach(presets) { preset in
                    PresetCard(preset: preset, isSelected: preset == model.preset) { model.choose(preset) }
                }
            }
        }
    }

    @ViewBuilder
    private var configuration: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(LocalizedStringKey(model.preset.shortName))
            Card {
                VStack(alignment: .leading, spacing: 14) {
                    if model.settings.provider == .appleIntelligence {
                        if let problem = model.appleIntelligenceProblem {
                            Label("Not available: \(problem).", systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                        } else {
                            Label("Ready. Mail is judged on this Mac and no email leaves it.", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        }
                        Text("The on-device model reads about the first 3,000 characters of a message, and it declines some kinds of mail. Those stay in your Inbox and show as Not Checked in Activity.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    } else {
                        if model.preset.id == "custom" {
                            field("Server address") {
                                TextField("Server address", text: $model.settings.baseURL, prompt: Text("https://example.com/v1"))
                                    .labelsHidden()
                                    .textFieldStyle(.roundedBorder)
                            }
                        }
                        field(model.preset.needsKey ? "API key" : "API key (optional)") {
                            HStack {
                                Group {
                                    if showKey {
                                        TextField("API key", text: $model.apiKey)
                                    } else {
                                        SecureField("API key", text: $model.apiKey)
                                    }
                                }
                                .labelsHidden()
                                .textFieldStyle(.roundedBorder)
                                Button(showKey ? "Hide" : "Show", systemImage: showKey ? "eye.slash" : "eye") { showKey.toggle() }
                                    .labelStyle(.iconOnly)
                            }
                        }
                        if let keyError = model.keyError {
                            Label("The key could not be saved: \(keyError)", systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.red)
                        }
                        field("Model") {
                            HStack {
                                TextField("Model", text: $model.settings.model, prompt: Text("Model name"))
                                    .labelsHidden()
                                    .textFieldStyle(.roundedBorder)
                                Menu("Choose") {
                                    ForEach(model.models, id: \.self) { name in
                                        Button(name) { model.settings.model = name }
                                    }
                                }
                                .fixedSize()
                                .disabled(model.models.isEmpty)
                            }
                        }
                        HStack(spacing: 10) {
                            Button(model.models.isEmpty ? "Connect" : "Reconnect") { Task { await model.checkConnection() } }
                                .disabled(model.isChecking)
                            if model.isChecking { ProgressView().controlSize(.small) }
                            switch model.connection {
                            case .ok(let text):
                                Label(text, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                            case .failed(let text):
                                Label(text, systemImage: "xmark.circle.fill").foregroundStyle(.red).lineLimit(3)
                            case nil:
                                Text("Connect loads the list of models. No email is sent.").foregroundStyle(.secondary)
                            }
                        }
                        Text(model.preset.isLocal
                             ? "Mail goes to the model server on your Mac or local network. The key is stored on this Mac."
                             : "Each new message's sender, subject and headers go to this service, and its text unless you turn that off under Rules. The key is stored on this Mac.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func field<Content: View>(_ label: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.callout.weight(.medium))
            content()
        }
    }
}

struct PresetCard: View {
    let preset: ProviderPreset
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: preset.symbol)
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(preset.shortName).fontWeight(.medium).lineLimit(1)
                    Text(preset.tagline).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? AnyShapeStyle(Color.accentColor.opacity(0.12)) : AnyShapeStyle(.background.secondary),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator.opacity(0.5)), lineWidth: isSelected ? 1.5 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
