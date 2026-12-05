import SwiftUI

@main
struct CoincideApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("Coincide", id: "main") {
            RootView()
                .environment(model)
                .frame(minWidth: 860, minHeight: 580)
                .tint(Color("AccentColor"))
        }
        .defaultSize(width: 980, height: 680)
    }
}

enum Page: String, CaseIterable, Identifiable {
    case overview, activity, model, rules, test, about

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .overview: "Overview"
        case .activity: "Activity"
        case .model: "Model"
        case .rules: "Rules"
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
                    ForEach([Page.model, .rules, .test]) { page in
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
