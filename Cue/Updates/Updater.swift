import AppKit
import Observation
import UserNotifications

/// Compares the running build's commit with the newest CI artifact. GitHub is contacted only when
/// automatic checks are on (launch, login, wake) or the user chooses Check for Updates.
@MainActor @Observable
final class Updater {
    enum Status { case current, available, noBuild, failed }

    private(set) var status = Status.current
    private(set) var isChecking = false

    private let store: Store
    @ObservationIgnored private var notifiedCommit: String?

    static let command = #"gh api repos/persutils/Cue/contents/scripts/update.sh -H "Accept: application/vnd.github.raw" | zsh"#
    private static let latest = URL(string: "https://api.github.com/repos/persutils/Cue/actions/artifacts?name=Cue&per_page=1")!
    // Stamped by CI before signing; local builds have none, so any CI build counts as newer.
    private static let commit = Bundle.main.object(forInfoDictionaryKey: "CueCommit") as? String

    private static let session = Source.makeSession()

    private struct Artifacts: Decodable {
        struct Artifact: Decodable {
            struct Run: Decodable { let headSha: String }
            let expired: Bool
            let workflowRun: Run
        }
        let artifacts: [Artifact]
    }

    init(store: Store) {
        self.store = store
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { self.checkIfEnabled() }
        }
    }

    func checkIfEnabled() {
        if store.library.preferences.checksForUpdates { check(manual: false) }
    }

    func check(manual: Bool) {
        guard !isChecking else { return }
        isChecking = true
        Task {
            var newest: String?
            do {
                newest = try await Self.newestCommit()
                status = newest == nil ? .noBuild : newest == Self.commit ? .current : .available
            } catch {
                status = .failed
            }
            isChecking = false
            notify(manual: manual, newest: newest)
        }
    }

    func copyCommand() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Self.command, forType: .string)
    }

    // Automatic checks run on every wake, so each build is announced once per session; manual checks always answer.
    private func notify(manual: Bool, newest: String?) {
        let body: String
        switch status {
        case .available:
            guard manual || newest != notifiedCommit else { return }
            notifiedCommit = newest
            body = "Choose Update Available in the Cue menu to copy the update command, then paste it in Terminal."
        case .current where manual: body = "Cue is up to date."
        case .noBuild where manual: body = "No build is available to download."
        case .failed where manual: body = "Couldn't reach GitHub to check for updates."
        default: return
        }
        let content = UNMutableNotificationContent()
        content.title = status == .available ? "Cue Update Available" : "Check for Updates"
        content.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "update", content: content, trigger: nil))
    }

    private static func newestCommit() async throws -> String? {
        var request = URLRequest(url: latest)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let artifact = try decoder.decode(Artifacts.self, from: data).artifacts.first
        return artifact?.expired == false ? artifact?.workflowRun.headSha : nil
    }
}
