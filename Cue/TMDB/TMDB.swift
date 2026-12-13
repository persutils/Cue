import Foundation

enum TMDB {
    enum Kind: String, CaseIterable, Identifiable {
        case tv, movie
        var id: Self { self }
    }

    struct SearchResult: Decodable, Identifiable {
        let id: Int
        let title: String?
        let name: String?
        let releaseDate: String?
        let firstAirDate: String?
        let posterPath: String?
        let overview: String?

        var displayTitle: String { title ?? name ?? "Untitled" }
        var year: String? { (releaseDate ?? firstAirDate).flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil } }
        var posterURL: URL? {
            guard let posterPath, posterPath.hasPrefix("/") else { return nil }
            return URL(string: "https://image.tmdb.org/t/p/w92" + posterPath)
        }
    }

    struct TVDetails: Decodable {
        struct Season: Decodable, Identifiable {
            let seasonNumber: Int
            let name: String
            let episodeCount: Int?
            var id: Int { seasonNumber }
        }
        struct EpisodeRef: Decodable { let seasonNumber: Int }
        struct ExternalIDs: Decodable { let imdbId: String? }

        let seasons: [Season]
        let lastEpisodeToAir: EpisodeRef?
        let nextEpisodeToAir: EpisodeRef?
        let externalIds: ExternalIDs?

        var imdbID: String? { TMDB.validIMDbID(externalIds?.imdbId) }
        var currentSeason: Int { lastEpisodeToAir?.seasonNumber ?? nextEpisodeToAir?.seasonNumber ?? 1 }
    }

    struct MovieDetails: Decodable {
        let imdbId: String?
        let releaseDates: ReleaseDates?
        var imdbID: String? { TMDB.validIMDbID(imdbId) }
    }

    enum Failure: LocalizedError {
        case noKey, invalidKey, status(Int)

        var errorDescription: String? {
            switch self {
            case .noKey: "Add your TMDB key in Settings."
            case .invalidKey: "TMDB rejected the key. Check it in Settings."
            case .status(let code): "TMDB returned error \(code)."
            }
        }
    }

    private struct Page<T: Decodable>: Decodable { let results: [T] }

    static func search(_ text: String, kind: Kind) async throws -> [SearchResult] {
        var query = ["query": text, "include_adult": "false"]
        if kind == .movie { query["region"] = "AU" }
        let page: Page<SearchResult> = try await get("search/\(kind.rawValue)", query)
        return page.results
    }

    static func tvDetails(_ id: Int) async throws -> TVDetails {
        try await get("tv/\(id)", ["append_to_response": "external_ids"])
    }

    static func movieDetails(_ id: Int, withReleaseDates: Bool = false) async throws -> MovieDetails {
        try await get("movie/\(id)", withReleaseDates ? ["append_to_response": "release_dates"] : [:])
    }

    // The ID ends up in torrent-site URLs later, so only accept the documented shape.
    private static func validIMDbID(_ id: String?) -> String? {
        guard let id, id.wholeMatch(of: /tt\d{1,12}/) != nil else { return nil }
        return id
    }

    // Ephemeral: a v3 key travels in the URL, which a disk cache would keep.
    private static let session = Source.makeSession()

    static let decoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }()

    // TMDB has almost no en-AU text, so en-AU would fall back to original-language titles.
    static func get<T: Decodable>(_ path: String, _ query: [String: String] = [:]) async throws -> T {
        guard let key = Keychain.tmdbKey(), !key.isEmpty else { throw Failure.noKey }
        var items = [URLQueryItem(name: "language", value: "en-US")]
        items += query.map { URLQueryItem(name: $0.key, value: $0.value) }
        // v4 read access tokens are JWTs and go in a header; v3 keys go in the query.
        let isToken = key.contains(".")
        if !isToken { items.append(URLQueryItem(name: "api_key", value: key)) }
        var request = URLRequest(url: URL(string: "https://api.themoviedb.org/3")!.appending(path: path).appending(queryItems: items))
        if isToken { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: return try decoder.decode(T.self, from: data)
        case 401: throw Failure.invalidKey
        case let code: throw Failure.status(code)
        }
    }
}
