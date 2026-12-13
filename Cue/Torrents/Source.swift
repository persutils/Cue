import Foundation

/// Torrent sites are user-chosen mirrors, so every failure names the site and says what to fix.
enum SourceFailure: LocalizedError, Equatable {
    case noURL(String)
    case unreachable(String)
    case status(String, Int)
    case badResponse(String)

    var errorDescription: String? {
        switch self {
        case .noURL(let site): "Set the \(site) URL in Settings."
        case .unreachable(let site): "\(site) can't be reached. Check its URL in Settings."
        case .status(let site, let code): "\(site) returned error \(code)."
        case .badResponse(let site): "\(site) sent a response Cue can't read. Check its URL in Settings."
        }
    }
}

enum Source {
    /// Only https URLs with a host are allowed, since the user may paste anything.
    static func validBase(_ text: String) -> URL? {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https", url.host() != nil,
              url.query() == nil, url.fragment() == nil else { return nil }
        return url
    }

    private static let session = makeSession()

    // Checks run right after wake, often before the network is back, so wait for it rather than fail.
    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = true
        configuration.timeoutIntervalForResource = 60
        return URLSession(configuration: configuration)
    }

    static func get<T: Decodable>(_ site: String, base: URL?, path: String, query: [URLQueryItem]) async throws -> T {
        guard let base else { throw SourceFailure.noURL(site) }
        var request = URLRequest(url: base.appending(path: path).appending(queryItems: query))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let result: (Data, URLResponse)
        do {
            result = try await session.data(for: request)
        } catch {
            throw SourceFailure.unreachable(site)
        }
        let (data, response) = result
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw SourceFailure.status(site, code) }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw SourceFailure.badResponse(site)
        }
    }

    /// Info pages come from the site's JSON, so only https links are opened.
    static func page(_ text: String?) -> URL? {
        guard let text, let url = URL(string: text), url.scheme?.lowercased() == "https", url.host() != nil else { return nil }
        return url
    }

    // IMDb IDs come from TMDB; reject anything else before it goes into a site URL.
    static func imdbDigits(_ imdbID: String) -> String? {
        imdbID.wholeMatch(of: /tt(\d{1,12})/).map { String($0.1) }
    }
}

/// Some sites send numbers as strings; accept either.
struct LenientInt: Decodable {
    let value: Int64

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Int64.self) {
            value = number
        } else if let number = Int64(try container.decode(String.self)) {
            value = number
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a number")
        }
    }
}
