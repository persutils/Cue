import SwiftUI

@main
struct CueApp: App {
    @State private var store = Store()

    var body: some Scene {
        MenuBarExtra("Cue", systemImage: store.problem == nil ? "play.tv" : "exclamationmark.triangle") {
            if let problem = store.problem {
                SettingsButton(title: problem)
                Divider()
            }
            OpenWindowButton()
            SettingsButton(title: "Settings…")
                .keyboardShortcut(",")
            Divider()
            Button("Quit Cue") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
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

// A menubar-only app isn't frontmost, so its windows would open behind other apps without activating first.

private struct SettingsButton: View {
    let title: String
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button(title) {
            NSApp.activate()
            openSettings()
        }
    }
}

private struct OpenWindowButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Open Window") {
            NSApp.activate()
            openWindow(id: "main")
        }
    }
}
