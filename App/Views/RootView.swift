import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: RuleStore
    @Environment(\.scenePhase) private var scenePhase

    private var hasError: Binding<Bool> {
        Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })
    }

    var body: some View {
        TabView {
            RuleListView()
                .tabItem { Label("Números", systemImage: "phone.down") }
            StatusView()
                .tabItem { Label("Status", systemImage: "checkmark.shield") }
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
