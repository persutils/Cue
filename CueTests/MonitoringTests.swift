import Foundation
import Testing
@testable import Cue

struct MonitoringTests {
    private struct Sample: Decodable {
        struct Episode: Decodable {
            let season: Int
            let episode: Int
            let airDate: Date?
        }
        struct Case: Decodable {
            let show: Show
            let expected: [String]
        }
        let episodes: [Episode]
        let cases: [Case]
        let movies: [Movie]
    }

    private let sample: Sample = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try! decoder.decode(Sample.self, from: Data(json.utf8))
    }()

    @Test func showMonitoringRules() {
        for item in sample.cases {
            let monitored = sample.episodes
                .filter { item.show.monitors(season: $0.season, episode: $0.episode, airDate: $0.airDate) }
                .map { Show.episodeKey(season: $0.season, episode: $0.episode) }
            #expect(monitored == item.expected, "\(item.show.monitoring)")
        }
    }

    @Test func moviesAreMonitoredUntilDone() {
        #expect(sample.movies.map(\.isMonitored) == [true, false])
    }
}

private let json = """
{
  "episodes": [
    {"season": 0, "episode": 1, "airDate": "2024-01-01T00:00:00Z"},
    {"season": 1, "episode": 1, "airDate": "2024-01-08T00:00:00Z"},
    {"season": 1, "episode": 2, "airDate": "2024-01-15T00:00:00Z"},
    {"season": 2, "episode": 1, "airDate": "2025-01-06T00:00:00Z"},
    {"season": 2, "episode": 2, "airDate": "2025-01-13T00:00:00Z"},
    {"season": 3, "episode": 1}
  ],
  "cases": [
    {
      "show": {"tmdbID": 1, "title": "Sample", "monitoring": {"all": {}}, "doneEpisodes": ["S01E02"]},
      "expected": ["S01E01", "S02E01", "S02E02", "S03E01"]
    },
    {
      "show": {"tmdbID": 1, "title": "Sample", "monitoring": {"futureOnly": {"from": "2025-01-13T00:00:00Z"}}, "doneEpisodes": []},
      "expected": ["S02E02", "S03E01"]
    },
    {
      "show": {"tmdbID": 1, "title": "Sample", "monitoring": {"currentSeasonOnward": {"season": 2}}, "doneEpisodes": ["S02E01"]},
      "expected": ["S02E02", "S03E01"]
    },
    {
      "show": {"tmdbID": 1, "title": "Sample", "monitoring": {"specificSeasons": {"seasons": [1, 3]}}, "doneEpisodes": []},
      "expected": ["S01E01", "S01E02", "S03E01"]
    },
    {
      "show": {"tmdbID": 1, "title": "Sample", "monitoring": {"paused": {}}, "doneEpisodes": []},
      "expected": []
    }
  ],
  "movies": [
    {"tmdbID": 2, "title": "Sample Movie", "done": false},
    {"tmdbID": 3, "title": "Another Movie", "done": true}
  ]
}
"""
