import SwiftUI

@main
struct CoincideApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()
    @AppStorage("showInMenuBar") private var showInMenuBar = false

    var body: some Scene {
        Window("Coincide", id: "main") {
            RootView()
                .environment(model)
                .frame(minWidth: 860, minHeight: 580)
                .tint(Color("AccentColor"))
        }
        .defaultSize(width: 980, height: 680)

        MenuBarExtra("Coincide", systemImage: "seal.fill", isInserted: $showInMenuBar) {
            MenuBarContent()
                .environment(model)
        }
    }
}

/// Keeps Coincide running quietly: no window when macOS opens it at login, it stays alive when its window is closed,
/// and it stays out of the Dock unless the person asks for a Dock icon.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var launchedAtLogin = false

    static func applyDockSetting() {
        let wanted: NSApplication.ActivationPolicy = UserDefaults.standard.bool(forKey: "showInDock") ? .regular : .accessory
        guard NSApp.activationPolicy() != wanted else { return }
        NSApp.setActivationPolicy(wanted)
        // Changing the policy can send the window behind other apps.
        if NSApp.windows.contains(where: { isMain($0) && $0.isVisible }) { NSApp.activate() }
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        launchedAtLogin = event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.applyDockSetting()
        Appearance.applySaved()
        if launchedAtLogin {
            DispatchQueue.main.async {
                for window in NSApp.windows where Self.isMain(window) { window.close() }
            }
        } else {
            NSApp.activate()
            ensureWindow(attemptsLeft: 4)
        }
    }

    /// An app that stays out of the Dock sometimes launches without its window. Opening the app again,
    /// as a second double-click would, makes SwiftUI show it.
    private func ensureWindow(attemptsLeft: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            guard attemptsLeft > 0, !NSApp.windows.contains(where: { Self.isMain($0) && $0.isVisible }) else { return }
            NSWorkspace.shared.open(Bundle.main.bundleURL)
            self.ensureWindow(attemptsLeft: attemptsLeft - 1)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Opening the app again while it runs in the background brings the window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        DispatchQueue.main.async { NSApp.activate() }
        return true
    }

    static func isMain(_ window: NSWindow) -> Bool {
        window.identifier?.rawValue == "main"
    }
}

/// The menu shown from the menu bar icon.
struct MenuBarContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        @Bindable var model = model
        Text(model.state.shortTitle)
        Text("Last 7 days: \(model.caughtCount) caught, \(model.keptCount) kept")
        Divider()
        Toggle("Filter New Mail", isOn: $model.settings.enabled)
        Divider()
        Button("Open Coincide") {
            openWindow(id: "main")
            NSApp.activate()
        }
        Button("Quit Coincide") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

enum Page: String, CaseIterable, Identifiable {
    case overview, activity, model, rules, general, test, about

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .overview: "Overview"
        case .activity: "Activity"
        case .model: "Model"
        case .rules: "Rules"
        case .general: "General"
        case .test: "Test"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "shield.lefthalf.filled"
        case .activity: "clock.arrow.circlepath"
        case .model: "cpu"
        case .rules: "slider.horizontal.3"
        case .general: "gearshape"
        case .test: "flask"
        case .about: "info.circle"
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(selection: $model.page) {
                Section {
                    ForEach([Page.overview, .activity]) { page in
                        sidebarRow(page)
                    }
                }
                Section("Settings") {
                    ForEach([Page.model, .rules, .general, .test]) { page in
                        sidebarRow(page)
                    }
                }
                Section {
                    sidebarRow(.about)
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 240)
            .safeAreaInset(edge: .bottom) { SidebarStatus() }
        } detail: {
            Group {
                switch model.page {
                case .overview: OverviewView()
                case .activity: ActivityView()
                case .model: ModelView()
                case .rules: RulesView()
                case .general: GeneralView()
                case .test: TestView()
                case .about: AboutView()
                }
            }
            .navigationTitle(model.page.title)
        }
        .task {
            // Keeps Activity and the extension status current while the window is open.
            while !Task.isCancelled {
                model.refresh()
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }

    private func sidebarRow(_ page: Page) -> some View {
        Label(page.title, systemImage: page.symbol)
            .badge(page == .activity ? model.problemCount : 0)
            .tag(page)
    }
}

/// The small status line at the bottom of the sidebar.
struct SidebarStatus: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(model.state.color)
                .frame(width: 8, height: 8)
            Text(model.state.shortTitle)
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
