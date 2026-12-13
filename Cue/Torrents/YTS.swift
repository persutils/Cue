import Foundation

enum YTS {
    struct Response: Decodable {
        struct Payload: Decodable { let movie: Movie? }
        struct Movie: Decodable {
            let titleLong: String?
            let url: String?
            let language: String?
            let torrents: [Torrent]?

            enum CodingKeys: String, CodingKey {
                case language, torrents, url
                case titleLong = "title_long"
            }
        }
        struct Torrent: Decodable {
            let hash: String?
            let quality: String?
            let videoCodec: String?
            let seeds: Int?
            let sizeBytes: LenientInt?

            enum CodingKeys: String, CodingKey {
                case hash, quality, seeds
                case videoCodec = "video_codec"
                case sizeBytes = "size_bytes"
            }
        }
        let data: Payload?
    }

    private static let site = "YTS"

    // YTS only gives info hashes; these public trackers help Transmission find peers before DHT does.
    private static let trackers = [
        "udp://tracker.opentrackr.org:1337/announce",
        "udp://open.demonii.com:1337/announce",
        "udp://open.stealth.si:80/announce",
        "udp://tracker.torrent.eu.org:451/announce",
        "udp://exodus.desync.com:6969/announce",
    ]

    static func best(imdbID: String, base: URL?, capBytes: Int64) async throws -> Candidate? {
        guard Source.imdbDigits(imdbID) != nil else { return nil }
        let response: Response = try await Source.get(site, base: base, path: "movie_details.json", query: [
            URLQueryItem(name: "imdb_id", value: imdbID),
        ])
        return best(response, capBytes: capBytes)
    }

    static func best(_ response: Response, capBytes: Int64) -> Candidate? {
        guard let movie = response.data?.movie else { return nil }
        let name = movie.titleLong ?? "Movie"
        let english = movie.language.map { $0.lowercased().hasPrefix("en") } ?? true
        let candidates = (movie.torrents ?? []).compactMap { torrent -> Candidate? in
            guard let hash = torrent.hash, let quality = torrent.quality,
                  let magnet = Magnet.from(hash: hash, name: name, trackers: trackers) else { return nil }
            let label = "\(quality) \(torrent.videoCodec ?? "")"
            // YTS released only x264 before it started labelling codecs, so an unlabelled 1080p/720p is H.264.
            let codec = ReleaseName.codec(label) ?? .h264
            return Candidate(
                name: "\(name) \(label)",
                quality: Quality(resolution: ReleaseName.resolution(quality), codec: codec),
                english: english,
                sizeBytes: torrent.sizeBytes?.value ?? 0,
                seeders: torrent.seeds ?? 0,
                magnet: magnet,
                page: Source.page(movie.url)
            )
        }
        return TorrentPicker.best(candidates, capBytes: capBytes)
    }
}
