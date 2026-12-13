import Foundation
import Observation

@MainActor @Observable
final class Store {
    private(set) var library = Library()
    private(set) var folder: URL?
    private(set) var problem: String?
    // False when Cue.json exists but couldn't be read, so a save can't replace data we failed to load.
    private var canSave = false

    private static let bookmarkKey = "dataFolderBookmark"
    private static let fileName = "Cue.json"

    private static let encoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    init() {
        restoreFolder()
    }

    func update(_ change: (inout Library) -> Void) {
        guard canSave else { return }
        change(&library)
        save()
    }

    /// Uses the folder's Cue.json if it has one; otherwise writes the current library there.
    func chooseFolder(_ url: URL) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        do {
            try storeBookmark(for: url)
        } catch {
            problem = "Can't remember the data folder: \(error.localizedDescription)"
            return
        }
        restoreFolder()
    }

    private func restoreFolder() {
        guard let bookmark = UserDefaults.standard.data(forKey: Self.bookmarkKey) else {
            problem = "Choose a data folder in Settings."
            return
        }
        do {
            var stale = false
            let url = try URL(resolvingBookmarkData: bookmark, options: .withSecurityScope, bookmarkDataIsStale: &stale)
            folder?.stopAccessingSecurityScopedResource()
            folder = nil
            canSave = false
            guard url.startAccessingSecurityScopedResource() else {
                problem = "Cue no longer has access to the data folder. Choose it again in Settings."
                return
            }
            folder = url
            if stale { try? storeBookmark(for: url) }
            load()
        } catch {
            problem = "Can't open the data folder: \(error.localizedDescription) Choose it again in Settings."
        }
    }

    private func storeBookmark(for url: URL) throws {
        let bookmark = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        UserDefaults.standard.set(bookmark, forKey: Self.bookmarkKey)
    }

    private func load() {
        guard let file = folder?.appending(path: Self.fileName) else { return }
        do {
            library = try Self.decoder.decode(Library.self, from: Data(contentsOf: file))
            canSave = true
            problem = nil
        } catch CocoaError.fileReadNoSuchFile {
            canSave = true
            save()
        } catch {
            problem = "Can't read \(Self.fileName): \(error.localizedDescription) Cue won't change it until this is fixed."
        }
    }

    private func save() {
        guard canSave, let file = folder?.appending(path: Self.fileName) else { return }
        do {
            try Self.encoder.encode(library).write(to: file, options: .atomic)
            problem = nil
        } catch {
            problem = "Can't save \(Self.fileName): \(error.localizedDescription)"
        }
    }
}
