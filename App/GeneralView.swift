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
        PageScroll(title: "General", subtitle: "How Coincide looks and runs.") {
            Group_(title: "Appearance") {
                HStack(spacing: 12) {
                    ForEach(Appearance.allCases) { option in
                        ChoiceCard(title: option.title, symbol: option.symbol, isSelected: appearance == option.rawValue) {
                            appearance = option.rawValue
                            Appearance.applySaved()
                        }
                    }
                }
            }

            Group_(title: "Running", subtitle: "Mail filters whether or not this app is open.") {
                Card(padding: 0) {
                    VStack(spacing: 0) {
                        SettingRow(title: "Open at login", detail: "Starts in the background, with no window.", isOn: $model.openAtLogin)
                        RowDivider()
                        SettingRow(title: "Show in the menu bar", detail: "A small seal with the status and a quick pause.", isOn: $showInMenuBar)
                        RowDivider()
                        SettingRow(title: "Keep in the Dock when the window is closed", detail: "Off removes the Dock icon as soon as you close the window.", isOn: $showInDock)
                            .onChange(of: showInDock) { AppDelegate.applyDockSetting() }
                    }
                }
                Text("Closing the window keeps Coincide running. To bring it back, open Coincide again from Applications or Spotlight, or use the menu bar icon.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
                if let error = model.loginItemError {
                    Label("Could not change the login item: \(error)", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }
        }
    }
}
