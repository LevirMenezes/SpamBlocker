import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: RuleStore
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("hasSeenHelp") private var hasSeenHelp = false
    @State private var tab = Tab.numbers

    enum Tab: Hashable { case numbers, patterns, status, help }

    private var hasError: Binding<Bool> {
        Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })
    }

    var body: some View {
        TabView(selection: $tab) {
            RuleListView()
                .tabItem { Label("Números", systemImage: "phone.down") }
                .tag(Tab.numbers)
            PatternsView()
                .tabItem { Label("Padrões", systemImage: "chart.bar") }
                // The analysis runs on every change; the badge says when it found something.
                .badge(store.suggestions.count)
                .tag(Tab.patterns)
            StatusView()
                .tabItem { Label("Status", systemImage: "checkmark.shield") }
                .tag(Tab.status)
            HelpView()
                .tabItem { Label("Ajuda", systemImage: "questionmark.circle") }
                .tag(Tab.help)
        }
        .onAppear {
            // First launch: start with the guide.
            if !hasSeenHelp {
                tab = .help
                hasSeenHelp = true
            }
        }
        .alert("Atenção", isPresented: hasError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.errorMessage ?? "")
        }
        .onChange(of: scenePhase) { phase in
            // The person may have just turned the extension on in Settings.
            if phase == .active { Task { await store.refreshStatus() } }
        }
    }
}
