import AppKit
import Observation

/// Runs release checks on launch, wake and Check Now; there is deliberately no timer.
@MainActor @Observable
final class Checker {
    private(set) var findings: [Finding] = []
    private(set) var upcoming: [Upcoming] = []
    private(set) var warnings: [String] = []
    private(set) var isChecking = false

    private let store: Store
    @ObservationIgnored private let notifier = Notifier()

    private struct Report {
        var findings: [Finding] = []
        var upcoming: [Upcoming] = []
        var upgrades: [Finding] = []
        var checkedShows: Set<Int> = []
        var warnings: [String] = []

        mutating func warn(_ text: String) {
            if !warnings.contains(text) { warnings.append(text) }
        }
    }

    init(store: Store) {
        self.store = store
        notifier.checker = self
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { self.check() }
        }
    }

    func check() {
        guard !isChecking else { return }
        isChecking = true
        Task {
            await run()
            isChecking = false
        }
    }

    func download(_ finding: Finding) {
        download(id: finding.id, magnet: finding.release.magnet, quality: finding.release.quality)
    }

    func download(id: String, magnet: URL, quality: Quality?) {
        guard NSWorkspace.shared.open(magnet) else {
            addWarning("No app opens magnet links. Set Transmission to open them.")
            return
        }
        if quality == .hd720H264 { store.update { $0.upgrades.insert(id) } }
    }

    func markDone(_ id: String, episodes: [String]) {
        let parts = id.split(separator: ":")
        guard parts.count >= 2, let tmdbID = Int(parts[1]) else { return }
        store.update { library in
            if parts[0] == "movie", let index = library.movies.firstIndex(where: { $0.tmdbID == tmdbID }) {
                library.movies[index].done = true
            } else if parts[0] == "tv", let index = library.shows.firstIndex(where: { $0.tmdbID == tmdbID }) {
                library.shows[index].doneEpisodes.formUnion(episodes)
            }
            library.notified.remove(id)
        }
        findings.removeAll { $0.id == id }
        notifier.remove(id)
    }

    private func addWarning(_ text: String) {
        if !warnings.contains(text) { warnings.append(text) }
    }

    private func run() async {
        // Without a readable Cue.json nothing can be saved; the store already shows why.
        guard store.problem == nil else { return }
        let library = store.library
        var report = Report()
        if !(await notifier.authorize()) {
            report.warn("Notifications are off for Cue. Turn them on in System Settings.")
        }
        do {
            for show in library.shows {
                try await guarded(show.title, &report) { try await check(show, library: library, into: &$0) }
            }
            for movie in library.movies {
                try await guarded(movie.title, &report) { try await check(movie, library: library, into: &$0) }
            }
        } catch {
            report.warn(Self.reason(error))
        }
        finish(report)
    }

    /// Torrent-site problems and per-title TMDB errors are reported and the check goes on;
    /// any other TMDB failure (key, network) would hit every title, so it stops the check.
    private func guarded(_ title: String, _ report: inout Report, _ body: (inout Report) async throws -> Void) async throws {
        do {
            try await body(&report)
        } catch let failure as SourceFailure {
            report.warn(failure.localizedDescription)
        } catch TMDB.Failure.status(let code) {
            report.warn("\(title): TMDB returned error \(code).")
        }
    }

    private func check(_ show: Show, library: Library, into report: inout Report) async throws {
        let prefix = "tv:\(show.tmdbID):"
        let upgrades = library.upgrades.filter { $0.hasPrefix(prefix) }
        guard show.monitoring != .paused || !upgrades.isEmpty else { return }
        let details = try await TMDB.tvDetails(show.tmdbID)
        let counts = Dictionary(details.seasons.map { ($0.seasonNumber, $0.episodeCount ?? 0) }) { first, _ in first }
        // Episode 0 is never marked done and a missing date passes every rule, so this asks whether any episode could be monitored.
        let seasons = details.seasons.map(\.seasonNumber).filter { season in
            show.monitors(season: season, episode: 0, airDate: nil)
                && show.doneEpisodes.filter { $0.hasPrefix(String(format: "S%02dE", season)) }.count < counts[season, default: 0]
        }
        let episodes = seasons.isEmpty ? [] : try await TMDB.episodes(showID: show.tmdbID, seasons: seasons)
        let now = Date.now
        let (aired, next) = Evaluation.schedule(show, episodes: episodes, now: now)
        if let next { report.upcoming.append(next) }
        guard !aired.isEmpty || !upgrades.isEmpty else {
            report.checkedShows.insert(show.tmdbID)
            return
        }
        guard let imdbID = imdbID(show.imdbID, details.imdbID, show: show.tmdbID) else {
            report.warn("TMDB has no IMDb ID for \(show.title), so Cue can't search for it.")
            return
        }
        let preferences = library.preferences
        let cap = TorrentPicker.bytes(gigabytes: preferences.episodeSizeCapGB)
        let releases = try await EZTV.releases(imdbID: imdbID, base: preferences.eztvURL, episodeCapBytes: cap)
        let result = Evaluation.match(show, aired: aired, releases: releases, episodeCounts: counts,
                                      capBytes: cap, warningDays: preferences.episodeWarningDays, now: now)
        report.findings += result.findings
        report.upcoming += result.waiting
        report.checkedShows.insert(show.tmdbID)
        if !result.overdue.isEmpty {
            report.warn("Nothing found for \(show.title) \(result.overdue.joined(separator: ", ")) \(preferences.episodeWarningDays) days after airing.")
        }
        for id in upgrades.sorted() {
            let release = Evaluation.release(for: id, releases: releases, episodeCounts: counts, capBytes: cap)
            if let release, Evaluation.isFullHD(release) {
                let part = String(id.dropFirst(prefix.count))
                report.upgrades.append(Finding(id: id, title: "\(show.title) \(part)", release: release))
            }
        }
    }

    private func check(_ movie: Movie, library: Library, into report: inout Report) async throws {
        let id = "movie:\(movie.tmdbID)"
        let upgrading = library.upgrades.contains(id)
        guard movie.isMonitored || upgrading else { return }
        let details = try await TMDB.movieDetails(movie.tmdbID, withReleaseDates: true)
        guard let imdbID = imdbID(movie.imdbID, details.imdbID, movie: movie.tmdbID) else {
            report.warn("TMDB has no IMDb ID for \(movie.title), so Cue can't search for it.")
            return
        }
        let preferences = library.preferences
        let release = try await YTS.best(imdbID: imdbID, base: preferences.ytsURL,
                                         capBytes: TorrentPicker.bytes(gigabytes: preferences.movieSizeCapGB))
        if upgrading, let release, Evaluation.isFullHD(release) {
            report.upgrades.append(Finding(id: id, title: movie.title, release: release))
        }
        guard movie.isMonitored else { return }
        switch Evaluation.movie(movie, expected: details.digitalRelease, release: release,
                                warningDays: preferences.movieWarningDays, now: .now) {
        case .found(let finding): report.findings.append(finding)
        case .waiting(let upcoming): report.upcoming.append(upcoming)
        case .overdue: report.warn("Nothing found for \(movie.title) \(preferences.movieWarningDays) days after its digital release.")
        }
    }

    /// Titles added before TMDB knew their IMDb ID pick it up on a later check.
    private func imdbID(_ stored: String?, _ fetched: String?, show: Int? = nil, movie: Int? = nil) -> String? {
        guard stored == nil, let fetched else { return stored }
        store.update { library in
            if let show, let index = library.shows.firstIndex(where: { $0.tmdbID == show }) { library.shows[index].imdbID = fetched }
            if let movie, let index = library.movies.firstIndex(where: { $0.tmdbID == movie }) { library.movies[index].imdbID = fetched }
        }
        return fetched
    }

    private func finish(_ report: Report) {
        let current = store.library
        let fresh = report.findings.filter { !current.notified.contains($0.id) }
        // A new show's backlog could be dozens of episodes, so only releases after its first check notify.
        fresh.filter { !Self.isBacklog($0.id, firstChecks: report.checkedShows.subtracting(current.checkedShows)) }
            .forEach { notifier.post($0) }
        report.upgrades.forEach { notifier.post($0, upgrade: true) }
        let shows = Set(current.shows.map { "tv:\($0.tmdbID)" })
        let movies = Set(current.movies.map { "movie:\($0.tmdbID)" })
        // Forget deleted titles, so the file doesn't grow and a re-added title notifies again.
        let exists = { (id: String) in shows.contains { id.hasPrefix($0 + ":") } || movies.contains(id) }
        let upgraded = Set(report.upgrades.map(\.id))
        store.update { library in
            library.notified = library.notified.union(fresh.map(\.id)).filter(exists)
            library.upgrades = library.upgrades.subtracting(upgraded).filter(exists)
            library.checkedShows = library.checkedShows.union(report.checkedShows).filter { id in current.shows.contains { $0.tmdbID == id } }
        }
        findings = report.findings
        upcoming = report.upcoming.sorted { ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture) }
        warnings = report.warnings
    }

    private static func isBacklog(_ id: String, firstChecks: Set<Int>) -> Bool {
        let parts = id.split(separator: ":")
        return parts.count > 1 && parts[0] == "tv" && Int(parts[1]).map(firstChecks.contains) == true
    }

    private static func reason(_ error: Error) -> String {
        switch error {
        case let failure as TMDB.Failure: failure.localizedDescription
        case is DecodingError: "TMDB sent a response Cue can't read."
        default: "TMDB can't be reached."
        }
    }
}
