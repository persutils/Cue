import SwiftUI

@main
struct CueApp: App {
    var body: some Scene {
        MenuBarExtra("Cue", systemImage: "play.tv") {
            Button("Quit Cue") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}
