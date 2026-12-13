import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    let store: Store
    @State private var choosingFolder = false
    @State private var key = ""
    @State private var keySaved = Keychain.tmdbKey() != nil
    @State private var keyError: String?

    var body: some View {
        Form {
            Section {
                LabeledContent("Data folder") {
                    Text(store.folder?.path(percentEncoded: false) ?? "None")
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
                Button("Choose Data Folder…") { choosingFolder = true }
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
        .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { store.chooseFolder(url) }
        }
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
