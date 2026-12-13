import Foundation

enum EZTV {
    struct Page: Decodable {
        struct Torrent: Decodable {
            let title: String?
            let filename: String?
            let magnetUrl: String?
            let episodeUrl: String?
            let seeds: Int?
            let sizeBytes: LenientInt?

            enum CodingKeys: String, CodingKey {
                case title, filename, seeds
                case magnetUrl = "magnet_url"
                case episodeUrl = "episode_url"
                case sizeBytes = "size_bytes"
            }
        }
        let torrentsCount: Int?
        let torrents: [Torrent]?

        enum CodingKeys: String, CodingKey {
            case torrents
            case torrentsCount = "torrents_count"
        }
    }

    private static let site = "EZTV"
    private static let pageSize = 100
    // A long-running show can have thousands of releases; stop well before that hammers the site.
    private static let maxPages = 20

    struct Releases: Equatable {
        /// Best single-episode release per key ("S01E02"), within the episode size cap.
        var episodes: [String: Candidate] = [:]
        /// Season packs, unpicked: their cap is the episode cap times the season's episode count, which only TMDB knows.
        var seasons: [Int: [Candidate]] = [:]
    }

    /// The caller applies the monitoring rules, and falls back to a pack only for episodes with no single release.
    static func releases(imdbID: String, base: URL?, episodeCapBytes: Int64) async throws -> Releases {
        guard let digits = Source.imdbDigits(imdbID) else { return Releases() }
        var torrents: [Page.Torrent] = []
        for number in 1...maxPages {
            let page: Page = try await Source.get(site, base: base, path: "get-torrents", query: [
                URLQueryItem(name: "imdb_id", value: digits),
                URLQueryItem(name: "limit", value: String(pageSize)),
                URLQueryItem(name: "page", value: String(number)),
            ])
            let batch = page.torrents ?? []
            torrents += batch
            if batch.count < pageSize || torrents.count >= page.torrentsCount ?? .max { break }
        }
        return releases(torrents, episodeCapBytes: episodeCapBytes)
    }

    static func releases(_ torrents: [Page.Torrent], episodeCapBytes: Int64) -> Releases {
        var byEpisode: [String: [Candidate]] = [:]
        var result = Releases()
        for torrent in torrents {
            guard let name = torrent.title ?? torrent.filename,
                  let magnet = Magnet.validated(torrent.magnetUrl) else { continue }
            let candidate = Candidate(
                name: name,
                quality: ReleaseName.quality(name),
                english: ReleaseName.isEnglish(name),
                sizeBytes: torrent.sizeBytes?.value ?? 0,
                seeders: torrent.seeds ?? 0,
                magnet: magnet,
                page: Source.page(torrent.episodeUrl)
            )
            if let episode = ReleaseName.episode(name) {
                byEpisode[Show.episodeKey(season: episode.season, episode: episode.episode), default: []].append(candidate)
            } else if let season = ReleaseName.season(name) {
                result.seasons[season, default: []].append(candidate)
            }
        }
        result.episodes = byEpisode.compactMapValues { TorrentPicker.best($0, capBytes: episodeCapBytes) }
        return result
    }
}
