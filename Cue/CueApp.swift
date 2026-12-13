import SwiftUI

@main
struct CueApp: App {
    @State private var store = Store()

    var body: some Scene {
        MenuBarExtra("Cue", systemImage: store.problem == nil ? "play.tv" : "exclamationmark.triangle") {
            if let problem = store.problem {
                ProblemButton(problem: problem)
                Divider()
            }
            Button("Quit Cue") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        Settings {
            SettingsView(store: store)
        }
    }
}

private struct ProblemButton: View {
    let problem: String
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button(problem) {
            // A menubar-only app isn't frontmost, so the Settings window would open behind other apps.
            NSApp.activate()
            openSettings()
        }
    }
}
