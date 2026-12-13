import SwiftUI

@main
struct CueApp: App {
    @State private var store: Store
    @State private var checker: Checker
    @State private var updater: Updater

    init() {
        let store = Store()
        let checker = Checker(store: store)
        let updater = Updater(store: store)
        _store = State(initialValue: store)
        _checker = State(initialValue: checker)
        _updater = State(initialValue: updater)
        // Launch at login is just a launch, so this one call covers both.
        checker.check()
        updater.checkIfEnabled()
    }

    private var isHealthy: Bool {
        store.problem == nil && checker.warnings.isEmpty && updater.status != .failed
    }

    var body: some Scene {
        MenuBarExtra("Cue", systemImage: isHealthy ? "play.tv" : "exclamationmark.triangle") {
            MenuContent(store: store, checker: checker, updater: updater)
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
