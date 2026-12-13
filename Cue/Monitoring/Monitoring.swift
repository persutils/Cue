import Foundation

extension Show {
    static func episodeKey(season: Int, episode: Int) -> String {
        String(format: "S%02dE%02d", season, episode)
    }

    /// `airDate` is nil when TMDB has no date yet; such episodes count as future ones.
    func monitors(season: Int, episode: Int, airDate: Date?) -> Bool {
        // Season 0 holds specials, which EZTV rarely carries.
        guard season > 0, !doneEpisodes.contains(Self.episodeKey(season: season, episode: episode)) else { return false }
        switch monitoring {
        case .all: return true
        case .futureOnly(let from): return airDate.map { $0 >= from } ?? true
        case .currentSeasonOnward(let first): return season >= first
        case .specificSeasons(let seasons): return seasons.contains(season)
        case .paused: return false
        }
    }
}

extension Movie {
    var isMonitored: Bool { !done }
}
