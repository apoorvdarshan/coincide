import SwiftUI

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var symbol: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }

    /// Applies the saved choice to every window. System follows macOS.
    static func applySaved() {
        let saved = Appearance(rawValue: UserDefaults.standard.string(forKey: "appearance") ?? "") ?? .system
        switch saved {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}

struct GeneralView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("appearance") private var appearance = Appearance.system.rawValue
    @AppStorage("showInMenuBar") private var showInMenuBar = false
    @AppStorage("showInDock") private var showInDock = false

    var body: some View {
        @Bindable var model = model
        PageScroll {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("Appearance")
                HStack(spacing: 10) {
                    ForEach(Appearance.allCases) { option in
                        ChoiceCard(title: option.title, symbol: option.symbol, isSelected: appearance == option.rawValue) {
                            appearance = option.rawValue
                            Appearance.applySaved()
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("Running", subtitle: "Mail filters whether or not this app is open.")
                Card(padding: 0) {
                    VStack(spacing: 0) {
                        SettingRow(title: "Open at login", detail: "Starts in the background, with no window.", isOn: $model.openAtLogin)
                        Divider().padding(.leading, 16)
                        SettingRow(title: "Show in the menu bar", detail: "A small seal with the status and a quick pause.", isOn: $showInMenuBar)
                        Divider().padding(.leading, 16)
                        SettingRow(title: "Show in the Dock", detail: "Off keeps Coincide out of the Dock and the app switcher.", isOn: $showInDock)
                            .onChange(of: showInDock) { AppDelegate.applyDockSetting() }
                    }
                }
                Text("Closing the window keeps Coincide running. To bring it back, open Coincide again from Applications or Spotlight, or use the menu bar icon.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if let error = model.loginItemError {
                    Label("Could not change the login item: \(error)", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }
        }
    }
}

struct SettingRow: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    @Binding var isOn: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A selectable card with a symbol and a title.
struct ChoiceCard: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    let symbol: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: symbol)
                        .font(.title3)
                        .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    Spacer()
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                }
                Text(title).fontWeight(.medium)
                if let detail {
                    Text(detail).font(.callout).foregroundStyle(.secondary)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .selectable(isSelected, radius: 12)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension View {
    /// The shared look of a card that can be picked: tinted and outlined when chosen.
    func selectable(_ isSelected: Bool, radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self
            .background(isSelected ? AnyShapeStyle(.tint.opacity(0.12)) : AnyShapeStyle(.background.secondary), in: shape)
            .overlay(shape.strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator.opacity(0.5)), lineWidth: isSelected ? 1.5 : 1))
            .contentShape(shape)
    }
}
