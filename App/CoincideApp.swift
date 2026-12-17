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
/// and it leaves the Dock when the window closes unless the person asks it to stay.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var launchedAtLogin = false

    /// The Dock icon shows while the window is open. With the window closed it shows only if the person asked for that.
    static func applyDockSetting(closing: NSWindow? = nil) {
        let open = NSApp.windows.contains { isMain($0) && $0.isVisible && $0 !== closing }
        let wanted: NSApplication.ActivationPolicy = open || UserDefaults.standard.bool(forKey: "showInDock") ? .regular : .accessory
        guard NSApp.activationPolicy() != wanted else { return }
        NSApp.setActivationPolicy(wanted)
        // Changing the policy can send the window behind other apps.
        if open { NSApp.activate() }
    }

    @objc private func windowChanged(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, Self.isMain(window) else { return }
        let closing = notification.name == NSWindow.willCloseNotification ? window : nil
        DispatchQueue.main.async {
            Self.applyDockSetting(closing: closing)
            // An update that was waiting for the window to close goes in now.
            if closing != nil, Updater.shared.isReady, Updater.shared.automatic {
                Updater.shared.restart(inBackground: true)
            }
        }
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        launchedAtLogin = event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        // After an update installed in the background, the app comes back without a window too.
        if CommandLine.arguments.contains("--background") { launchedAtLogin = true }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.applyDockSetting()
        Appearance.applySaved()
        Updater.shared.start()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(windowChanged), name: NSWindow.willCloseNotification, object: nil)
        center.addObserver(self, selector: #selector(windowChanged), name: NSWindow.didBecomeKeyNotification, object: nil)
        if launchedAtLogin {
            DispatchQueue.main.async {
                for window in NSApp.windows where Self.isMain(window) { window.close() }
            }
        } else {
            NSApp.activate()
            ensureWindow(attemptsLeft: 4)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { MailRestart.askIfNeeded() }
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
    case overview, activity, scan, subscriptions, model, rules, general, test, support, about

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .overview: "Overview"
        case .activity: "Activity"
        case .scan: "Scan Mail"
        case .subscriptions: "Subscriptions"
        case .model: "Model"
        case .rules: "Rules"
        case .general: "General"
        case .test: "Test"
        case .support: "Support"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "shield.lefthalf.filled"
        case .activity: "clock.arrow.circlepath"
        case .scan: "tray.full"
        case .subscriptions: "newspaper"
        case .model: "cpu"
        case .rules: "slider.horizontal.3"
        case .general: "gearshape"
        case .test: "flask"
        case .support: "heart"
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
                    ForEach([Page.overview, .activity, .scan, .subscriptions]) { page in
                        sidebarRow(page)
                    }
                }
                Section("Settings") {
                    ForEach([Page.model, .rules, .general]) { page in
                        sidebarRow(page)
                    }
                }
                Section {
                    sidebarRow(.test)
                }
                Section {
                    sidebarRow(.support)
                    sidebarRow(.about)
                }
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 250)
            .safeAreaInset(edge: .top) { SidebarBrand() }
            .safeAreaInset(edge: .bottom) { SidebarStatus() }
        } detail: {
            Group {
                switch model.page {
                case .overview: OverviewView()
                case .activity: ActivityView()
                case .scan: ScanView(scan: model.scan)
                case .subscriptions: SubscriptionsView(lists: model.lists)
                case .model: ModelView()
                case .rules: RulesView()
                case .general: GeneralView()
                case .test: TestView()
                case .support: SupportView()
                case .about: AboutView()
                }
            }
            .navigationTitle("")
            .toolbarBackground(.hidden, for: .windowToolbar)
            .background(Theme.paper)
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

/// The app's mark and name at the top of the sidebar.
struct SidebarBrand: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 30, height: 30)
            Text("Coincide").font(Theme.title(19))
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.top, 2)
        .padding(.bottom, 8)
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
