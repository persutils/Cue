import Foundation

struct Library: Codable {
    var version = 1
    var preferences = Preferences()
    var shows: [Show] = []
    var movies: [Movie] = []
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
