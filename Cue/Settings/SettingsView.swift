import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    let store: Store
    @State private var choosingFolder = false
    @State private var key = ""
    @State private var keySaved = Keychain.tmdbKey() != nil
    @State private var keyError: String?
    @State private var eztv = ""
    @State private var yts = ""
    @State private var urlError: String?
    @State private var launchesAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: Binding(get: { launchesAtLogin }, set: { setLaunchesAtLogin($0) }))
                Toggle("Check for updates automatically", isOn: preference(\.checksForUpdates))
            } footer: {
                if let loginError {
                    Text(loginError).foregroundStyle(.red)
                }
            }
            Section {
                LabeledContent("Data folder") {
                    Text(store.folder?.path(percentEncoded: false) ?? "None")
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
                Button("Choose Data Folder…") { choosingFolder = true }
            }
            Section {
                TextField("EZTV API URL", text: $eztv, prompt: Text("https://…"))
                    .onChange(of: eztv) { saveURL(eztv, \.eztvURL, showingError: false) }
                    .onSubmit { saveURL(eztv, \.eztvURL, showingError: true) }
                TextField("YTS API URL", text: $yts, prompt: Text("https://…"))
                    .onChange(of: yts) { saveURL(yts, \.ytsURL, showingError: false) }
                    .onSubmit { saveURL(yts, \.ytsURL, showingError: true) }
            } footer: {
                if let urlError {
                    Text(urlError).foregroundStyle(.red)
                }
            }
            Section {
                Stepper(value: preference(\.episodeSizeCapGB), in: 0.5...20, step: 0.5) {
                    LabeledContent("Largest episode", value: "\(preferences.episodeSizeCapGB.formatted()) GB")
                }
                Stepper(value: preference(\.movieSizeCapGB), in: 0.5...50, step: 0.5) {
                    LabeledContent("Largest movie", value: "\(preferences.movieSizeCapGB.formatted()) GB")
                }
            }
            Section {
                Stepper(value: preference(\.episodeWarningDays), in: 1...30) {
                    LabeledContent("Warn about episodes after", value: "\(preferences.episodeWarningDays) days")
                }
                Stepper(value: preference(\.movieWarningDays), in: 1...90) {
                    LabeledContent("Warn about movies after", value: "\(preferences.movieWarningDays) days")
                }
            } footer: {
                Text("Days after airing or digital release with no release found.")
            }
            Section {
                SecureField("TMDB API key", text: $key, prompt: Text(keySaved ? "Saved in Keychain" : "Paste your key"))
                    .onSubmit(saveKey)
                Button("Save Key", action: saveKey)
                    .disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } footer: {
                if let keyError {
                    Text(keyError).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 450)
        .onAppear {
            eztv = preferences.eztvURL?.absoluteString ?? ""
            yts = preferences.ytsURL?.absoluteString ?? ""
        }
        .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { store.chooseFolder(url) }
        }
    }

    private var preferences: Preferences { store.library.preferences }

    private func preference<Value>(_ keyPath: WritableKeyPath<Preferences, Value>) -> Binding<Value> {
        Binding(get: { preferences[keyPath: keyPath] }, set: { value in store.update { $0.preferences[keyPath: keyPath] = value } })
    }

    // Saves as the user types so closing Settings keeps the URL; the error only shows on Return to avoid flagging half-typed text.
    private func saveURL(_ text: String, _ keyPath: WritableKeyPath<Preferences, URL?>, showingError: Bool) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            store.update { $0.preferences[keyPath: keyPath] = nil }
            urlError = nil
        } else if let url = Source.validBase(trimmed) {
            store.update { $0.preferences[keyPath: keyPath] = url }
            urlError = nil
        } else if showingError {
            urlError = "Enter an https address, such as the site's API base URL."
        }
    }

    private func setLaunchesAtLogin(_ on: Bool) {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = SMAppService.mainApp.status == .requiresApproval
                ? "Allow Cue in System Settings > General > Login Items." : nil
        } catch {
            loginError = "Couldn't change this: \(error.localizedDescription)"
        }
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }

    private func saveKey() {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        // v3 keys are hex and v4 tokens are JWTs; anything else is a paste mistake and would end up in a URL.
        guard trimmed.wholeMatch(of: /[A-Za-z0-9._-]+/) != nil else {
            keyError = "That doesn't look like a TMDB key."
            return
        }
        do {
            try Keychain.setTMDBKey(trimmed)
            key = ""
            keySaved = true
            keyError = nil
        } catch {
            keyError = "Couldn't save the key: \(error.localizedDescription)"
        }
    }
}
