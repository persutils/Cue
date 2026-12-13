import Foundation

/// A release ready to download. IDs look like "tv:1399:S01E02", "tv:1399:S02" (season pack) or "movie:603".
struct Finding: Identifiable, Equatable {
    var id: String
    var title: String
    /// Episode keys that Mark Done marks; empty for movies.
    var episodes: [String] = []
    var release: Candidate
}

struct Upcoming: Identifiable, Equatable {
    var id: String
    var title: String
    /// Nil when TMDB has no date yet.
    var date: Date?
}

/// The check rules, kept free of networking so they can be tested with fixed samples.
enum Evaluation {
    struct Aired: Equatable {
        var key: String
        var season: Int
        var date: Date
    }

    struct ShowResult: Equatable {
        var findings: [Finding] = []
        /// Aired but not found yet, still inside the warning period.
        var waiting: [Upcoming] = []
        var overdue: [String] = []
    }

    enum MovieResult: Equatable {
        case found(Finding)
        case waiting(Upcoming)
        case overdue
    }

    /// Monitored episodes that have aired and aren't done, and the next monitored episode still to air.
    static func schedule(_ show: Show, episodes: [TMDB.Episode], now: Date) -> (aired: [Aired], next: Upcoming?) {
        var aired: [Aired] = []
        var next: (key: String, date: Date?)?
        let sorted = episodes.sorted { ($0.seasonNumber, $0.episodeNumber) < ($1.seasonNumber, $1.episodeNumber) }
        for episode in sorted {
            let date = TMDB.day(episode.airDate)
            guard show.monitors(season: episode.seasonNumber, episode: episode.episodeNumber, airDate: date) else { continue }
            let key = Show.episodeKey(season: episode.seasonNumber, episode: episode.episodeNumber)
            if let date, date <= now {
                aired.append(Aired(key: key, season: episode.seasonNumber, date: date))
            } else if next == nil {
                next = (key, date)
            }
        }
        let upcoming = next.map { Upcoming(id: "tv:\(show.tmdbID):\($0.key)", title: "\(show.title) \($0.key)", date: $0.date) }
        return (aired, upcoming)
    }

    /// Single-episode releases first; a season pack only covers aired episodes that have none.
    static func match(_ show: Show, aired: [Aired], releases: EZTV.Releases, episodeCounts: [Int: Int],
                      capBytes: Int64, warningDays: Int, now: Date) -> ShowResult {
        var result = ShowResult()
        var missing: [Int: [Aired]] = [:]
        for episode in aired {
            if let release = releases.episodes[episode.key] {
                result.findings.append(Finding(id: "tv:\(show.tmdbID):\(episode.key)", title: "\(show.title) \(episode.key)",
                                               episodes: [episode.key], release: release))
            } else {
                missing[episode.season, default: []].append(episode)
            }
        }
        for season in missing.keys.sorted() {
            let episodes = missing[season]!
            if let pack = pack(season, releases: releases, episodeCounts: episodeCounts, capBytes: capBytes) {
                result.findings.append(Finding(id: "tv:\(show.tmdbID):S\(String(format: "%02d", season))",
                                               title: "\(show.title) Season \(season)",
                                               episodes: episodes.map(\.key), release: pack))
                continue
            }
            for episode in episodes {
                if isOverdue(episode.date, days: warningDays, now: now) {
                    result.overdue.append(episode.key)
                } else {
                    result.waiting.append(Upcoming(id: "tv:\(show.tmdbID):\(episode.key)", title: "\(show.title) \(episode.key)",
                                                   date: episode.date))
                }
            }
        }
        return result
    }

    static func movie(_ movie: Movie, expected: Date?, release: Candidate?, warningDays: Int, now: Date) -> MovieResult {
        let id = "movie:\(movie.tmdbID)"
        if let release { return .found(Finding(id: id, title: movie.title, release: release)) }
        if let expected, isOverdue(expected, days: warningDays, now: now) { return .overdue }
        return .waiting(Upcoming(id: id, title: movie.title, date: expected))
    }

    /// The current best release for an episode or pack finding ID, so a 720p download can be followed by a 1080p notice.
    static func release(for id: String, releases: EZTV.Releases, episodeCounts: [Int: Int], capBytes: Int64) -> Candidate? {
        guard let part = id.split(separator: ":").last.map(String.init) else { return nil }
        if let release = releases.episodes[part] { return release }
        guard let season = ReleaseName.season(part) else { return nil }
        return pack(season, releases: releases, episodeCounts: episodeCounts, capBytes: capBytes)
    }

    static func isFullHD(_ release: Candidate?) -> Bool {
        release?.quality.map { $0 < .hd720H264 } ?? false
    }

    private static func pack(_ season: Int, releases: EZTV.Releases, episodeCounts: [Int: Int], capBytes: Int64) -> Candidate? {
        guard let count = episodeCounts[season], count > 0 else { return nil }
        return TorrentPicker.best(releases.seasons[season] ?? [], capBytes: capBytes * Int64(count))
    }

    private static func isOverdue(_ date: Date, days: Int, now: Date) -> Bool {
        Calendar.current.date(byAdding: .day, value: days, to: date).map { $0 <= now } ?? false
    }
}
