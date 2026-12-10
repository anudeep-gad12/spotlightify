import Foundation

/// One result from LRCLIB's search endpoint.
struct LRCLibRecord: Decodable, Equatable, Sendable {
    let trackName: String?
    let artistName: String?
    /// Seconds.
    let duration: Double?
    let instrumental: Bool?
    let plainLyrics: String?
    let syncedLyrics: String?

    var hasSyncedLyrics: Bool {
        !(syncedLyrics ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var hasAnyLyrics: Bool {
        hasSyncedLyrics
            || !(plainLyrics ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || instrumental == true
    }

    var lyrics: Lyrics? {
        Lyrics.make(synced: syncedLyrics, plain: plainLyrics, instrumental: instrumental == true)
    }
}

/// Fetches lyrics from LRCLIB (lrclib.net), a free, open lyrics database with time-synced lines.
/// Spotify's Web API doesn't expose lyrics.
actor LyricsClient {
    private static let searchURL = URL(string: "https://lrclib.net/api/search")!
    /// How far a result's length may differ from the playing track and still count as the same recording.
    private static let durationToleranceMs = 3_000

    private let session: URLSession
    private let decoder = JSONDecoder()
    /// Caches misses too, so a track without lyrics isn't looked up on every open.
    private var cache = ResponseCache<String, Lyrics?>(capacity: 60, timeToLive: 6 * 60 * 60)

    init(session: URLSession = .shared) {
        self.session = session
    }

    /// Lyrics for the request, or nil when LRCLIB has nothing that matches.
    func lyrics(for request: LyricsRequest) async throws -> Lyrics? {
        if let cached = cache.value(for: request.id) {
            return cached
        }

        var result: Lyrics?
        for title in Self.titleCandidates(for: request.title) {
            let records = try await search(title: title, artist: request.artist)
            if let match = Self.bestMatch(in: records, durationMs: request.durationMs) {
                result = match.lyrics
                break
            }
        }

        cache.insert(result, for: request.id)
        return result
    }

    private func search(title: String, artist: String) async throws -> [LRCLibRecord] {
        var components = URLComponents(url: Self.searchURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]

        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 10
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try decoder.decode([LRCLibRecord].self, from: data)
    }

    private static var userAgent: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
        return "Spotlightify/\(version)"
    }

    /// Picks the result whose length matches the playing track, preferring time-synced lyrics.
    nonisolated static func bestMatch(in records: [LRCLibRecord], durationMs: Int?) -> LRCLibRecord? {
        let candidates = records.filter { record in
            guard record.hasAnyLyrics else { return false }
            guard let durationMs else { return true }
            guard let seconds = record.duration else { return false }
            return abs(Int(seconds * 1_000) - durationMs) <= durationToleranceMs
        }
        return candidates.first(where: \.hasSyncedLyrics) ?? candidates.first
    }

    /// The title as Spotify shows it, then without suffixes like " - Remastered 2011" or "(feat. X)",
    /// which lyrics databases often leave out.
    nonisolated static func titleCandidates(for title: String) -> [String] {
        var cleaned = title
        if let range = cleaned.range(of: #"\s+-\s+.*$"#, options: .regularExpression) {
            cleaned.removeSubrange(range)
        }
        cleaned = cleaned.replacingOccurrences(
            of: #"\s*[\(\[](feat\.?|ft\.?|with)\s[^\)\]]*[\)\]]"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        cleaned = cleaned.trimmingCharacters(in: .whitespaces)

        return cleaned.isEmpty || cleaned == title ? [title] : [title, cleaned]
    }
}
