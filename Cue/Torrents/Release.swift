import Foundation

/// One torrent from any source, in the form the picker understands.
struct Candidate: Equatable {
    var name: String
    var quality: Quality?
    var english: Bool
    var sizeBytes: Int64
    var seeders: Int
    var magnet: URL
    var page: URL? = nil
}

/// Best first; anything else (2160p, 720p H.265, SD, unknown codec) is never picked.
enum Quality: Int, Comparable, Codable {
    case hd1080H264, hd1080H265, hd720H264

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    init?(resolution: Int?, codec: Codec?) {
        switch (resolution, codec) {
        case (1080, .h264): self = .hd1080H264
        case (1080, .h265): self = .hd1080H265
        case (720, .h264): self = .hd720H264
        default: return nil
        }
    }
}

enum Codec { case h264, h265 }

extension Quality {
    var label: String {
        switch self {
        case .hd1080H264: "1080p H.264"
        case .hd1080H265: "1080p H.265"
        case .hd720H264: "720p H.264"
        }
    }
}

/// Reads scene-style release names such as `Show.Name.S02E05.1080p.WEB.h264-GROUP`.
/// The tag lists follow the conventions Sonarr and Radarr recognise.
enum ReleaseName {
    static func resolution(_ name: String) -> Int? {
        guard let match = name.firstMatch(of: /(?i)(?:^|[^a-z0-9])(2160|1080|720|576|480)[pi](?![a-z0-9])/) else { return nil }
        return Int(match.1)
    }

    static func codec(_ name: String) -> Codec? {
        if name.contains(/(?i)(?:^|[^a-z0-9])(x\.?265|h\.?265|hevc)(?![a-z0-9])/) { return .h265 }
        if name.contains(/(?i)(?:^|[^a-z0-9])(x\.?264|h\.?264|avc)(?![a-z0-9])/) { return .h264 }
        return nil
    }

    static func quality(_ name: String) -> Quality? {
        Quality(resolution: resolution(name), codec: codec(name))
    }

    // Foreign-audio and multi-language releases carry one of these as a separate word.
    static func isEnglish(_ name: String) -> Bool {
        !tokens(name).contains { foreignTags.contains($0) }
    }

    /// Nil for season packs, multi-episode files and names without exactly one SxxEyy.
    static func episode(_ name: String) -> (season: Int, episode: Int)? {
        let matches = name.matches(of: /(?i)(?:^|[^a-z0-9])S(\d{1,3})[ ._-]?E(\d{1,4})(?![0-9])/)
        guard matches.count == 1, let match = matches.first,
              name[match.range.upperBound...].prefixMatch(of: /(?i)-?E\d|-\d{1,3}(?![0-9pi])/) == nil,
              let season = Int(match.1), let episode = Int(match.2) else { return nil }
        return (season, episode)
    }

    /// Season number of a single-season pack such as `Show.S02.1080p…` or `Show Season 2 …`.
    static func season(_ name: String) -> Int? {
        guard !name.contains(/(?i)S\d{1,3}[ ._-]?E\d/) else { return nil }
        let matches = name.matches(of: /(?i)(?:^|[^a-z0-9])(?:S|Season[ ._-]?)(\d{1,3})(?![0-9])/)
        guard matches.count == 1 else { return nil }
        return Int(matches[0].1)
    }

    private static func tokens(_ name: String) -> Set<String> {
        Set(name.lowercased().split { !$0.isLetter }.map(String.init))
    }

    private static let foreignTags: Set<String> = [
        "french", "truefrench", "vff", "vfq", "vostfr", "german", "ger", "deutsch", "italian", "ita",
        "spanish", "esp", "castellano", "latino", "portuguese", "dublado", "legendado", "russian", "rus",
        "dutch", "flemish", "swedish", "swesub", "danish", "norwegian", "nordic", "finnish", "polish",
        "pldub", "czech", "hungarian", "greek", "turkish", "arabic", "hebrew", "hindi", "tamil",
        "telugu", "korean", "japanese", "chinese", "mandarin", "cantonese", "thai", "vietnamese",
        "ukrainian", "romanian", "bulgarian", "lithuanian", "multi", "dubbed", "subbed",
    ]
}

enum TorrentPicker {
    /// English, within the size cap, best quality tier, then most seeders.
    static func best(_ candidates: [Candidate], capBytes: Int64) -> Candidate? {
        candidates
            .filter { $0.english && $0.quality != nil && $0.sizeBytes > 0 && $0.sizeBytes <= capBytes }
            .min { ($0.quality!, -$0.seeders) < ($1.quality!, -$1.seeders) }
    }

    static func bytes(gigabytes: Double) -> Int64 {
        Int64(gigabytes * 1_000_000_000)
    }
}

enum Magnet {
    // Hashes come from the source's JSON, so only accept the two forms BitTorrent uses before building a link.
    static func from(hash: String, name: String, trackers: [String]) -> URL? {
        guard hash.wholeMatch(of: /[0-9A-Fa-f]{40}|[A-Za-z2-7]{32}/) != nil else { return nil }
        var components = URLComponents()
        components.scheme = "magnet"
        components.queryItems = [URLQueryItem(name: "xt", value: "urn:btih:\(hash)"), URLQueryItem(name: "dn", value: name)]
            + trackers.map { URLQueryItem(name: "tr", value: $0) }
        return components.url
    }

    /// Accepts a source's ready-made magnet only if it names a valid info hash.
    static func validated(_ text: String?) -> URL? {
        guard let text, let components = URLComponents(string: text), components.scheme == "magnet",
              let xt = components.queryItems?.first(where: { $0.name == "xt" })?.value,
              xt.wholeMatch(of: /urn:btih:([0-9A-Fa-f]{40}|[A-Za-z2-7]{32})/) != nil else { return nil }
        return components.url
    }
}
