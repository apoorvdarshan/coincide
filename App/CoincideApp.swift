import SwiftUI

@main
struct CoincideApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("Coincide", id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 720, minHeight: 520)
        }
        .windowResizability(.contentMinSize)
    }
}

struct ContentView: View {
    var body: some View {
        TabView {
            Tab("Setup", systemImage: "gearshape") { SetupView() }
            Tab("Rules", systemImage: "list.bullet.rectangle") { RulesView() }
            Tab("History", systemImage: "clock") { HistoryView() }
            Tab("Test", systemImage: "checkmark.seal") { TestView() }
        }
        .padding(.top, 8)
    }
}
