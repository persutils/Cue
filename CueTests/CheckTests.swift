import Foundation
import Testing
@testable import Cue

struct CheckTests {
    private let cap = TorrentPicker.bytes(gigabytes: 1.5)
    private let now = TMDB.day("2026-03-01")!

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try TMDB.decoder.decode(type, from: Data(json.utf8))
    }

    private func releases() throws -> EZTV.Releases {
        let page = try JSONDecoder().decode(EZTV.Page.self, from: Data(eztvJSON.utf8))
        return EZTV.releases(page.torrents ?? [], episodeCapBytes: cap)
    }

    @Test func splitsAiredFromUpcoming() throws {
        let episodes = try decode(TMDB.SeasonBatch.self, seasonsJSON).episodes
        let show = Show(tmdbID: 7, title: "Show", monitoring: .all, doneEpisodes: ["S01E01"])
        let (aired, next) = Evaluation.schedule(show, episodes: episodes, now: now)
        #expect(aired.map(\.key) == ["S01E02", "S01E03", "S02E01", "S02E02", "S02E03"])
        #expect(next == Upcoming(id: "tv:7:S02E04", title: "Show S02E04", date: TMDB.day("2026-03-08")))

        let paused = Show(tmdbID: 7, title: "Show", monitoring: .paused)
        #expect(Evaluation.schedule(paused, episodes: episodes, now: now).aired.isEmpty)
    }

    @Test func matchesEpisodesThenPacksThenWarns() throws {
        let episodes = try decode(TMDB.SeasonBatch.self, seasonsJSON).episodes
        let show = Show(tmdbID: 7, title: "Show", monitoring: .all, doneEpisodes: ["S01E01"])
        let aired = Evaluation.schedule(show, episodes: episodes, now: now).aired
        let result = Evaluation.match(show, aired: aired, releases: try releases(), episodeCounts: [1: 3, 2: 4],
                                      capBytes: cap, warningDays: 3, now: now)
        // S01E03 has no single release, so the season pack covers it.
        #expect(result.findings.map(\.id) == ["tv:7:S01E02", "tv:7:S02E01", "tv:7:S01"])
        #expect(result.findings.last?.episodes == ["S01E03"])
        // S02E02 aired 4 days ago, S02E03 yesterday.
        #expect(result.overdue == ["S02E02"])
        #expect(result.waiting.map(\.id) == ["tv:7:S02E03"])
    }

    @Test func usesAustralianDigitalReleaseForMovies() throws {
        let details = try decode(TMDB.MovieDetails.self, movieJSON)
        let expected = try #require(details.digitalRelease)
        #expect(expected == TMDB.day("2026-02-10"))

        let movie = Movie(tmdbID: 9, title: "Film")
        #expect(Evaluation.movie(movie, expected: expected, release: nil, warningDays: 14, now: now) == .overdue)
        #expect(Evaluation.movie(movie, expected: expected, release: nil, warningDays: 30, now: now)
                == .waiting(Upcoming(id: "movie:9", title: "Film", date: expected)))
        #expect(Evaluation.movie(movie, expected: nil, release: nil, warningDays: 14, now: now)
                == .waiting(Upcoming(id: "movie:9", title: "Film", date: nil)))
        let release = try #require(try releases().episodes["S01E02"])
        #expect(Evaluation.movie(movie, expected: expected, release: release, warningDays: 14, now: now)
                == .found(Finding(id: "movie:9", title: "Film", release: release)))
    }

    @Test func noticesOnly1080pAfter720p() throws {
        let releases = try releases()
        let counts = [1: 3, 2: 4]
        // S01E02 has a 1080p release; S02E01 only 720p.
        #expect(Evaluation.isFullHD(Evaluation.release(for: "tv:7:S01E02", releases: releases, episodeCounts: counts, capBytes: cap)))
        #expect(!Evaluation.isFullHD(Evaluation.release(for: "tv:7:S02E01", releases: releases, episodeCounts: counts, capBytes: cap)))
        #expect(Evaluation.isFullHD(Evaluation.release(for: "tv:7:S01", releases: releases, episodeCounts: counts, capBytes: cap)))
        #expect(Evaluation.release(for: "tv:7:S02E09", releases: releases, episodeCounts: counts, capBytes: cap) == nil)
    }

    @Test func readsOlderLibraryFiles() throws {
        let library = try JSONDecoder().decode(Library.self, from: Data(#"{"version":1,"shows":[],"movies":[]}"#.utf8))
        #expect(library.notified.isEmpty && library.upgrades.isEmpty && library.preferences.episodeWarningDays == 3)
    }
}

private func torrent(_ title: String, size: String = "1000000000") -> String {
    #"{"title":"\#(title)","magnet_url":"magnet:?xt=urn:btih:\#(String(repeating: "c", count: 40))","episode_url":"https://example.org/ep","seeds":5,"size_bytes":"\#(size)"}"#
}

private let eztvJSON = """
{"torrents_count":4,"torrents":[
\(torrent("Show.S01E02.1080p.WEB.H264-A")),
\(torrent("Show.S02E01.720p.WEB.H264-B")),
\(torrent("Show.S01.1080p.WEB.H264-PACK", size: "4000000000")),
\(torrent("Show.S02.1080p.WEB.H264-PACK", size: "9000000000"))
]}
"""

// Season 2's pack is over 4 × 1.5 GB, so it is never used.
private let seasonsJSON = """
{"id":7,"name":"Show","seasons":[{"season_number":1}],
 "season/1":{"episodes":[
   {"season_number":1,"episode_number":1,"air_date":"2026-01-01"},
   {"season_number":1,"episode_number":2,"air_date":"2026-01-08"},
   {"season_number":1,"episode_number":3,"air_date":"2026-01-15"}]},
 "season/2":{"episodes":[
   {"season_number":2,"episode_number":1,"air_date":"2026-02-22"},
   {"season_number":2,"episode_number":2,"air_date":"2026-02-25"},
   {"season_number":2,"episode_number":3,"air_date":"2026-02-28"},
   {"season_number":2,"episode_number":4,"air_date":"2026-03-08"},
   {"season_number":2,"episode_number":5,"air_date":null}]}}
"""

private let movieJSON = """
{"imdb_id":"tt0000009","release_dates":{"results":[
  {"iso_3166_1":"US","release_dates":[{"type":4,"release_date":"2026-01-20T00:00:00.000Z"}]},
  {"iso_3166_1":"AU","release_dates":[
    {"type":3,"release_date":"2025-12-26T00:00:00.000Z"},
    {"type":4,"release_date":"2026-02-24T00:00:00.000Z"},
    {"type":4,"release_date":"2026-02-10T00:00:00.000Z"}]}]}}
"""
