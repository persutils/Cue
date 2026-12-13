import Foundation

/// Air and release dates, which only the release checks need.
extension TMDB {
    struct Episode: Decodable, Equatable {
        let seasonNumber: Int
        let episodeNumber: Int
        let airDate: String?
    }

    /// A show response with `season/N` objects appended; their keys aren't known until runtime.
    struct SeasonBatch: Decodable {
        let episodes: [Episode]

        private struct Key: CodingKey {
            var stringValue: String
            var intValue: Int? { nil }
            init(stringValue: String) { self.stringValue = stringValue }
            init?(intValue: Int) { nil }
        }
        private struct Season: Decodable { let episodes: [Episode]? }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: Key.self)
            episodes = try container.allKeys
                .filter { $0.stringValue.hasPrefix("season/") }
                .flatMap { try container.decode(Season.self, forKey: $0).episodes ?? [] }
        }
    }

    struct ReleaseDates: Decodable {
        struct Country: Decodable {
            let iso31661: String
            let releaseDates: [Entry]
        }
        struct Entry: Decodable {
            let type: Int
            let releaseDate: String?
        }
        let results: [Country]
    }

    /// TMDB allows 20 appended objects per request.
    static func episodes(showID: Int, seasons: [Int]) async throws -> [Episode] {
        var episodes: [Episode] = []
        for start in stride(from: 0, to: seasons.count, by: 20) {
            let batch = seasons[start..<min(start + 20, seasons.count)]
            let response: SeasonBatch = try await get("tv/\(showID)", [
                "append_to_response": batch.map { "season/\($0)" }.joined(separator: ","),
            ])
            episodes += response.episodes
        }
        return episodes
    }

    /// TMDB dates are calendar days ("2026-12-13"); count them from local midnight.
    static func day(_ text: String?) -> Date? {
        guard let text, text.count >= 10 else { return nil }
        return try? Date(String(text.prefix(10)), strategy: Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
    }
}

extension TMDB.MovieDetails {
    /// The spec's "expected" date: the earliest Australian digital release (TMDB type 4).
    var digitalRelease: Date? {
        releaseDates?.results
            .first { $0.iso31661 == "AU" }?
            .releaseDates.filter { $0.type == 4 }
            .compactMap { TMDB.day($0.releaseDate) }
            .min()
    }
}
