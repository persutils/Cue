import SwiftUI

struct MenuContent: View {
    let store: Store
    let checker: Checker
    let updater: Updater

    var body: some View {
        if let problem = store.problem {
            SettingsButton(title: problem)
        }
        ForEach(checker.warnings, id: \.self) { warning in
            Label(warning, systemImage: "exclamationmark.triangle")
        }
        if updater.status == .failed {
            Label("Couldn't reach GitHub to check for updates.", systemImage: "exclamationmark.triangle")
        }
        if store.problem != nil || !checker.warnings.isEmpty || updater.status == .failed {
            Divider()
        }
        if !checker.findings.isEmpty {
            Section("Available Now") {
                ForEach(checker.findings) { finding in
                    Menu("\(finding.title) · \(finding.release.summary)") {
                        Button("Download") { checker.download(finding) }
                        Button("Mark Done") { checker.markDone(finding.id, episodes: finding.episodes) }
                        if let page = finding.release.page {
                            Link("Open Page", destination: page)
                        }
                    }
                }
            }
            Divider()
        }
        if !checker.upcoming.isEmpty {
            Section("Upcoming") {
                ForEach(checker.upcoming) { item in
                    Text("\(item.title) · \(item.date?.formatted(date: .abbreviated, time: .omitted) ?? "No date yet")")
                }
            }
            Divider()
        }
        Button(checker.isChecking ? "Checking…" : "Check Now") { checker.check() }
            .disabled(checker.isChecking)
        OpenWindowButton()
        SettingsButton(title: "Settings…")
            .keyboardShortcut(",")
        Divider()
        if updater.status == .available {
            Button("Update Available: Copy Update Command") { updater.copyCommand() }
        } else if updater.status == .noBuild {
            Text("No build available to download")
        }
        Button(updater.isChecking ? "Checking for Updates…" : "Check for Updates…") { updater.check(manual: true) }
            .disabled(updater.isChecking)
        Divider()
        Button("Quit Cue") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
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
