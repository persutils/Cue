import Foundation

struct Library: Codable {
    var version = 1
    var preferences = Preferences()
    var shows: [Show] = []
    var movies: [Movie] = []
    /// Finding IDs already notified, so a relaunch doesn't notify them again.
    var notified: Set<String> = []
    /// Finding IDs downloaded at 720p; each gets one notice when 1080p appears.
    var upgrades: Set<String> = []
    /// Shows checked at least once; a show's first check lists its backlog without notifying.
    var checkedShows: Set<Int> = []
}

// Synthesized decoding requires every key, which would make Cue.json files from older versions unreadable.
extension Library {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        preferences = try container.decodeIfPresent(Preferences.self, forKey: .preferences) ?? Preferences()
        shows = try container.decodeIfPresent([Show].self, forKey: .shows) ?? []
        movies = try container.decodeIfPresent([Movie].self, forKey: .movies) ?? []
        notified = try container.decodeIfPresent(Set<String>.self, forKey: .notified) ?? []
        upgrades = try container.decodeIfPresent(Set<String>.self, forKey: .upgrades) ?? []
        checkedShows = try container.decodeIfPresent(Set<Int>.self, forKey: .checkedShows) ?? []
    }
}

struct Preferences: Codable {
    var eztvURL: URL?
    var ytsURL: URL?
    var episodeSizeCapGB = 1.5
    var movieSizeCapGB = 3.0
    var episodeWarningDays = 3
    var movieWarningDays = 14
    var checksForUpdates = false
}

struct Show: Codable, Identifiable {
    var tmdbID: Int
    var imdbID: String?
    var title: String
    var monitoring: Monitoring
    /// Keys like "S01E02".
    var doneEpisodes: Set<String> = []

    var id: Int { tmdbID }
}

// Cutoffs are stored when the option is picked so the monitored range doesn't move as new seasons air.
enum Monitoring: Codable, Hashable {
    case all
    case futureOnly(from: Date)
    case currentSeasonOnward(season: Int)
    case specificSeasons(seasons: [Int])
    case paused
}

struct Movie: Codable, Identifiable {
    var tmdbID: Int
    var imdbID: String?
    var title: String
    var done = false

    var id: Int { tmdbID }
}
