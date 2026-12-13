import Foundation
import Testing
@testable import Cue

struct MatchingTests {
    private let gb = TorrentPicker.bytes(gigabytes: 1)

    @Test func readsReleaseNames() {
        let cases: [(String, Quality?, Bool, String?)] = [
            ("Show.Name.S02E05.1080p.WEB.h264-GROUP", .hd1080H264, true, "S02E05"),
            ("Show Name S02E05 1080p HEVC x265-GROUP", .hd1080H265, true, "S02E05"),
            ("Show.Name.S02E05.720p.WEB-DL.AVC-GROUP", .hd720H264, true, "S02E05"),
            ("Show.Name.S02E05.720p.x265-GROUP", nil, true, "S02E05"),
            ("Show.Name.S02E05.2160p.WEB.H.264-GROUP", nil, true, "S02E05"),
            ("Show.Name.S02E05.1080p.WEB-GROUP", nil, true, "S02E05"),
            ("Show.Name.S02E05.FRENCH.1080p.WEB.H264-GROUP", .hd1080H264, false, "S02E05"),
            ("Show.Name.S02E05E06.1080p.WEB.H264-GROUP", .hd1080H264, true, nil),
            ("Show.Name.S02E05-E06.1080p.WEB.H264-GROUP", .hd1080H264, true, nil),
            ("Show.Name.S02.1080p.WEB.H264-GROUP", .hd1080H264, true, nil),
            ("Show.Name.2024.S01E01.1080p.WEB.x264-GROUP", .hd1080H264, true, "S01E01"),
        ]
        for (name, quality, english, episode) in cases {
            #expect(ReleaseName.quality(name) == quality, "\(name)")
            #expect(ReleaseName.isEnglish(name) == english, "\(name)")
            #expect(ReleaseName.episode(name).map { Show.episodeKey(season: $0.season, episode: $0.episode) } == episode, "\(name)")
        }
        #expect(ReleaseName.season("Show.Name.S02.1080p.WEB.H264-GROUP") == 2)
        #expect(ReleaseName.season("Show Name Season 3 Complete 720p x264") == 3)
        #expect(ReleaseName.season("Show.Name.S01-S03.1080p.WEB.H264-GROUP") == nil)
        #expect(ReleaseName.season("Show.Name.S02E05E06.1080p.WEB.H264-GROUP") == nil)
    }

    @Test func picksBestEpisodeReleases() throws {
        let page = try JSONDecoder().decode(EZTV.Page.self, from: Data(eztvJSON.utf8))
        let releases = EZTV.releases(page.torrents ?? [], episodeCapBytes: TorrentPicker.bytes(gigabytes: 1.5))
        let best = releases.episodes
        #expect(best.mapValues(\.name) == [
            // Best tier wins over more seeders.
            "S01E01": "Show.Name.S01E01.1080p.WEB.H264-A",
            // Within a tier, most seeders wins; oversize and foreign releases are skipped.
            "S01E02": "Show.Name.S01E02.1080p.WEB.H264-C",
            // Falls back to 1080p H.265 when no 1080p H.264 fits.
            "S01E03": "Show.Name.S01E03.1080p.WEB.x265-F",
        ])
        #expect(best["S01E01"]?.magnet.absoluteString.hasPrefix("magnet:?xt=urn:btih:") == true)
        // Packs are kept per season for the caller, whose cap scales with the season's episode count.
        let packs = releases.seasons[1] ?? []
        #expect(packs.map(\.name) == ["Show.Name.S01.1080p.WEB.H264-PACK", "Show Name Season 1 720p WEB x264-PACK2"])
        #expect(TorrentPicker.best(packs, capBytes: 4 * TorrentPicker.bytes(gigabytes: 1.5))?.name == "Show.Name.S01.1080p.WEB.H264-PACK")
        #expect(TorrentPicker.best(packs, capBytes: 2 * TorrentPicker.bytes(gigabytes: 1.5))?.name == "Show Name Season 1 720p WEB x264-PACK2")
    }

    @Test func picksBestMovieRelease() throws {
        let decode = { (json: String) throws in try JSONDecoder().decode(YTS.Response.self, from: Data(json.utf8)) }
        let movie = try decode(ytsJSON(language: "en"))
        #expect(YTS.best(movie, capBytes: 3 * gb)?.quality == .hd1080H264)
        #expect(YTS.best(movie, capBytes: 2 * gb)?.quality == .hd1080H265)
        #expect(YTS.best(movie, capBytes: 1 * gb)?.quality == .hd720H264)
        #expect(YTS.best(movie, capBytes: gb / 2) == nil)
        #expect(YTS.best(try decode(ytsJSON(language: "fr")), capBytes: 3 * gb) == nil)
        #expect(YTS.best(try decode(#"{"status":"ok","data":{"movie_count":0}}"#), capBytes: 3 * gb) == nil)

        let magnet = try #require(YTS.best(movie, capBytes: 3 * gb)?.magnet)
        let items = URLComponents(url: magnet, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(items.first?.value == "urn:btih:" + String(repeating: "A", count: 40))
        #expect(items.contains { $0.name == "tr" })
    }

    @Test func rejectsUnsafeInput() {
        #expect(Source.validBase("https://example.org/api/v2") != nil)
        #expect(Source.validBase("http://example.org/api") == nil)
        #expect(Source.validBase("example.org") == nil)
        #expect(Source.validBase("https://example.org/api?x=1") == nil)
        #expect(Source.imdbDigits("tt0944947") == "0944947")
        #expect(Source.imdbDigits("0944947&x=1") == nil)
        #expect(Magnet.validated("magnet:?xt=urn:btih:\(String(repeating: "b", count: 40))") != nil)
        #expect(Magnet.validated("https://example.org/file.torrent") == nil)
        #expect(Magnet.validated("magnet:?xt=urn:btih:nothex") == nil)
    }
}

private func eztvTorrent(_ title: String, seeds: Int, size: String, hash: Character = "a") -> String {
    let magnet = hash == "-" ? "javascript:alert(1)" : "magnet:?xt=urn:btih:\(String(repeating: hash, count: 40))&dn=x"
    return #"{"title":"\#(title)","filename":"\#(title).mkv","magnet_url":"\#(magnet)","seeds":\#(seeds),"peers":1,"season":"1","episode":"1","size_bytes":"\#(size)"}"#
}

// Sizes are strings, as EZTV sends them.
private let eztvJSON = """
{"imdb_id":"0000001","torrents_count":13,"limit":100,"page":1,"torrents":[
\(eztvTorrent("Show.Name.S01E01.1080p.WEB.H264-A", seeds: 10, size: "1200000000")),
\(eztvTorrent("Show.Name.S01E01.720p.WEB.H264-B", seeds: 500, size: "600000000")),
\(eztvTorrent("Show.Name.S01E02.1080p.WEB.H264-C", seeds: 80, size: "1300000000")),
\(eztvTorrent("Show.Name.S01E02.1080p.WEB.H264-D", seeds: 40, size: "1400000000")),
\(eztvTorrent("Show.Name.S01E02.1080p.WEB.H264-BIG", seeds: 900, size: "2500000000")),
\(eztvTorrent("Show.Name.S01E02.GERMAN.1080p.WEB.H264-G", seeds: 950, size: "1000000000")),
\(eztvTorrent("Show.Name.S01E02.1080p.WEB.H264-BAD", seeds: 999, size: "1000000000", hash: "-")),
\(eztvTorrent("Show.Name.S01E03.1080p.WEB.H264-E", seeds: 70, size: "3000000000")),
\(eztvTorrent("Show.Name.S01E03.1080p.WEB.x265-F", seeds: 20, size: "700000000")),
\(eztvTorrent("Show.Name.S01E04.2160p.WEB.H265-H", seeds: 20, size: "1000000000")),
\(eztvTorrent("Show.Name.S01.1080p.WEB.H264-PACK", seeds: 300, size: "5000000000")),
\(eztvTorrent("Show Name Season 1 720p WEB x264-PACK2", seeds: 10, size: "2500000000")),
\(eztvTorrent("Show.Name.S01-S03.1080p.WEB.H264-MULTI", seeds: 900, size: "1000000000"))
]}
"""

private func ytsJSON(language: String) -> String {
    """
    {"status":"ok","status_message":"Query was successful","data":{"movie":{
      "id":1,"imdb_code":"tt0000002","title_long":"Sample Movie (2024)","language":"\(language)",
      "torrents":[
        {"hash":"\(String(repeating: "A", count: 40))","quality":"1080p","type":"web","video_codec":"x264","seeds":30,"peers":2,"size_bytes":2500000000},
        {"hash":"\(String(repeating: "B", count: 40))","quality":"1080p","type":"web","video_codec":"x265","seeds":90,"peers":2,"size_bytes":1500000000},
        {"hash":"\(String(repeating: "C", count: 40))","quality":"720p","type":"bluray","video_codec":"x264","seeds":200,"peers":2,"size_bytes":900000000},
        {"hash":"\(String(repeating: "D", count: 40))","quality":"2160p","type":"web","video_codec":"x265","seeds":300,"peers":2,"size_bytes":2000000000},
        {"hash":"not-a-hash","quality":"1080p","type":"web","video_codec":"x264","seeds":999,"peers":2,"size_bytes":1000000000}
      ]
    }}}
    """
}
