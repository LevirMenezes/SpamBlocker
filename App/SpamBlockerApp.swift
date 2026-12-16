import SwiftUI

@main
struct SpamBlockerApp: App {
    @StateObject private var store = RuleStore()

    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(store)
        }
    }
}
