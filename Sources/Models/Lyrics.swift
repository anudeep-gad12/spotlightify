import Foundation

struct LyricLine: Equatable, Identifiable, Sendable {
    let id: Int
    /// Where the line starts, or nil for unsynced lyrics.
    let timeMs: Int?
    let text: String
}

struct Lyrics: Equatable, Sendable {
    let lines: [LyricLine]
    let isInstrumental: Bool

    var isSynced: Bool {
        lines.first?.timeMs != nil
    }

    /// The last line that has started by `positionMs`, or nil before the first line.
    func activeLineIndex(at positionMs: Int) -> Int? {
        guard isSynced else { return nil }
        // Lines are sorted by time, so binary search for the last start at or before the position.
        var low = 0
        var high = lines.count - 1
        var found: Int?
        while low <= high {
            let mid = (low + high) / 2
            if let time = lines[mid].timeMs, time <= positionMs {
                found = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return found
    }

    // Highlight slightly early so the change reads as on time.
    private static let leadMs = 250

    func highlightedLine(at positionMs: Int) -> Int? {
        activeLineIndex(at: positionMs + Self.leadMs)
    }

    func nextHighlightChange(after positionMs: Int) -> Int? {
        let next = (highlightedLine(at: positionMs) ?? -1) + 1
        guard lines.indices.contains(next), let start = lines[next].timeMs else { return nil }
        return start - Self.leadMs
    }

    /// Builds lyrics from LRCLIB fields, preferring time-synced LRC over plain text.
    static func make(synced: String?, plain: String?, instrumental: Bool) -> Lyrics? {
        if instrumental {
            return Lyrics(lines: [], isInstrumental: true)
        }
        if let synced {
            let lines = parseLRC(synced)
            if !lines.isEmpty {
                return Lyrics(lines: lines, isInstrumental: false)
            }
        }
        if let plain {
            let lines = plain
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            // Drop leading and trailing blank lines but keep stanza breaks.
            guard let first = lines.firstIndex(where: { !$0.isEmpty }),
                  let last = lines.lastIndex(where: { !$0.isEmpty })
            else { return nil }
            let trimmed = lines[first...last].enumerated().map { LyricLine(id: $0.offset, timeMs: nil, text: $0.element) }
            return Lyrics(lines: trimmed, isInstrumental: false)
        }
        return nil
    }

    /// Parses LRC text such as `[01:02.34] line` (a line may carry several timestamps).
    /// Metadata tags like `[ar:Artist]` are skipped.
    static func parseLRC(_ text: String) -> [LyricLine] {
        var timed: [(timeMs: Int, text: String)] = []

        for rawLine in text.components(separatedBy: .newlines) {
            var rest = Substring(rawLine.trimmingCharacters(in: .whitespaces))
            var times: [Int] = []

            while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<close]
                guard let time = parseTimestamp(tag) else { break }
                times.append(time)
                rest = rest[rest.index(after: close)...]
            }

            guard !times.isEmpty else { continue }
            let lyric = rest.trimmingCharacters(in: .whitespaces)
            for time in times {
                timed.append((time, lyric))
            }
        }

        // A stable sort keeps lines that share a timestamp in written order.
        let sorted = timed.enumerated()
            .sorted { ($0.element.timeMs, $0.offset) < ($1.element.timeMs, $1.offset) }
            .map(\.element)

        // A trailing blank line only marks the end of the song.
        let lines = sorted.last?.text.isEmpty == true ? Array(sorted.dropLast()) : sorted
        return lines.enumerated().map { LyricLine(id: $0.offset, timeMs: $0.element.timeMs, text: $0.element.text) }
    }

    /// `mm:ss`, `mm:ss.xx` or `mm:ss.xxx`.
    private static func parseTimestamp(_ tag: Substring) -> Int? {
        let parts = tag.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let minutes = Int(parts[0]),
              let seconds = Double(parts[1]),
              minutes >= 0, seconds >= 0, seconds < 60
        else { return nil }
        return minutes * 60_000 + Int((seconds * 1_000).rounded())
    }
}

/// What to look up lyrics for, taken from the track that's playing.
struct LyricsRequest: Equatable, Sendable {
    /// Stable per track, so reruns of the same lookup are skipped.
    let id: String
    let title: String
    let artist: String
    let durationMs: Int?

    init?(summary: NowPlayingSummary) {
        let title = summary.title.trimmingCharacters(in: .whitespaces)
        // Lyrics databases index by the lead artist.
        let artist = summary.artistLine
            .components(separatedBy: ", ")
            .first?
            .trimmingCharacters(in: .whitespaces) ?? ""
        guard !title.isEmpty, !artist.isEmpty else { return nil }

        self.id = summary.trackURI ?? "\(title)|\(artist)"
        self.title = title
        self.artist = artist
        self.durationMs = summary.durationMs
    }

    init(id: String, title: String, artist: String, durationMs: Int?) {
        self.id = id
        self.title = title
        self.artist = artist
        self.durationMs = durationMs
    }
}
