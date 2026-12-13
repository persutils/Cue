import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    let store: Store
    @State private var choosingFolder = false

    var body: some View {
        Form {
            LabeledContent("Data folder") {
                Text(store.folder?.path(percentEncoded: false) ?? "None")
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            Button("Choose Data Folder…") { choosingFolder = true }
        }
        .formStyle(.grouped)
        .frame(width: 450)
        .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { store.chooseFolder(url) }
        }
    }
}
