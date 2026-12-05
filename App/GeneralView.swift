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

    private var updater: Updater { Updater.shared }

    private var updateStatus: String {
        switch updater.state {
        case .idle: "Not checked yet."
        case .checking: "Checking for updates…"
        case .upToDate: "Coincide is up to date."
        case .downloading(let version): "Downloading version \(version)…"
        case .ready(let version): "Version \(version) is ready to install."
        case .failed(let why): "Could not update: \(why)"
        }
    }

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

            Group_(title: "Updates") {
                Card(padding: 0) {
                    VStack(spacing: 0) {
                        SettingRow(title: "Install updates automatically",
                                   detail: "New versions are checked against Apple's and GitHub's signatures, then installed when the window is closed.",
                                   isOn: Binding(get: { updater.automatic }, set: { updater.automatic = $0; if $0 { Task { await updater.check(install: true) } } }))
                        RowDivider()
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Version \(updater.currentVersion)")
                                Text(updateStatus).font(.callout).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if updater.state == .checking { ProgressView().controlSize(.small) }
                            if case .downloading = updater.state { ProgressView().controlSize(.small) }
                            if updater.isReady {
                                Button("Restart to Update") { updater.restart(inBackground: false) }
                                    .buttonStyle(.borderedProminent)
                            } else {
                                Button("Check Now") { Task { await updater.check(install: true) } }
                                    .disabled(updater.state == .checking)
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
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
