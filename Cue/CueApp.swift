import SwiftUI

@main
struct CueApp: App {
    @State private var store: Store
    @State private var checker: Checker

    init() {
        let store = Store()
        let checker = Checker(store: store)
        _store = State(initialValue: store)
        _checker = State(initialValue: checker)
        // Launch at login is just a launch, so this one call covers both.
        checker.check()
    }

    var body: some Scene {
        MenuBarExtra("Cue", systemImage: store.problem == nil && checker.warnings.isEmpty ? "play.tv" : "exclamationmark.triangle") {
            MenuContent(store: store, checker: checker)
        }
        Window("Cue", id: "main") {
            MainWindow(store: store)
        }
        .defaultLaunchBehavior(.suppressed)
        Settings {
            SettingsView(store: store)
        }
    }
}
