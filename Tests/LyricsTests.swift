import XCTest
@testable import Spotlightify

final class LyricsTests: XCTestCase {
    func testParsesLRCAndSkipsMetadata() {
        let lines = Lyrics.parseLRC("""
        [ar:Artist]
        [ti:Song]
        [00:01.50] First line
        [00:04.000]Second line
        [01:02.3] Third line
        """)

        XCTAssertEqual(lines.map(\.timeMs), [1_500, 4_000, 62_300])
        XCTAssertEqual(lines.map(\.text), ["First line", "Second line", "Third line"])
        XCTAssertEqual(lines.map(\.id), [0, 1, 2])
    }

    func testRepeatedTimestampsExpandAndSort() {
        let lines = Lyrics.parseLRC("""
        [00:10.00][00:30.00] Chorus
        [00:20.00] Verse
        """)

        XCTAssertEqual(lines.map(\.text), ["Chorus", "Verse", "Chorus"])
        XCTAssertEqual(lines.map(\.timeMs), [10_000, 20_000, 30_000])
    }

    func testKeepsBlankBreaksButDropsTrailingBlank() {
        let lines = Lyrics.parseLRC("""
        [00:01.00] One
        [00:05.00]
        [00:08.00] Two
        [00:12.00]
        """)

        XCTAssertEqual(lines.map(\.text), ["One", "", "Two"])
    }

    func testHighlightScheduleSkipsDuplicateTimesAndStopsAtLastLine() throws {
        let lyrics = try XCTUnwrap(Lyrics.make(
            synced: "[00:02.00] A\n[00:02.00] B\n[00:12.00] C", plain: nil, instrumental: false
        ))
        XCTAssertNil(lyrics.highlightedLine(at: 1_749))
        XCTAssertEqual(lyrics.nextHighlightChange(after: 0), 1_750)
        XCTAssertEqual(lyrics.highlightedLine(at: 1_750), 1)
        XCTAssertEqual(lyrics.nextHighlightChange(after: 1_750), 11_750)
        XCTAssertNil(lyrics.nextHighlightChange(after: 11_750))
    }

    func testActiveLineFollowsPosition() throws {
        let lyrics = try XCTUnwrap(Lyrics.make(synced: """
        [00:05.00] A
        [00:10.00] B
        [00:15.00] C
        """, plain: nil, instrumental: false))

        XCTAssertTrue(lyrics.isSynced)
        XCTAssertNil(lyrics.activeLineIndex(at: 4_999))
        XCTAssertEqual(lyrics.activeLineIndex(at: 5_000), 0)
        XCTAssertEqual(lyrics.activeLineIndex(at: 12_000), 1)
        XCTAssertEqual(lyrics.activeLineIndex(at: 99_000), 2)
    }

    func testFallsBackToPlainLyrics() throws {
        let lyrics = try XCTUnwrap(Lyrics.make(synced: "  ", plain: "\nLine one\n\nLine two\n", instrumental: false))

        XCTAssertFalse(lyrics.isSynced)
        XCTAssertEqual(lyrics.lines.map(\.text), ["Line one", "", "Line two"])
        XCTAssertNil(lyrics.activeLineIndex(at: 1_000))
    }

    func testInstrumentalHasNoLines() throws {
        let lyrics = try XCTUnwrap(Lyrics.make(synced: nil, plain: nil, instrumental: true))
        XCTAssertTrue(lyrics.isInstrumental)
        XCTAssertTrue(lyrics.lines.isEmpty)
        XCTAssertNil(Lyrics.make(synced: nil, plain: nil, instrumental: false))
    }

    func testTitleCandidatesStripVersionAndFeatures() {
        XCTAssertEqual(LyricsClient.titleCandidates(for: "Song"), ["Song"])
        XCTAssertEqual(LyricsClient.titleCandidates(for: "Song - Remastered 2011"), ["Song - Remastered 2011", "Song"])
        XCTAssertEqual(LyricsClient.titleCandidates(for: "Song (feat. Someone)"), ["Song (feat. Someone)", "Song"])
        XCTAssertEqual(LyricsClient.titleCandidates(for: "Song [with Other]"), ["Song [with Other]", "Song"])
    }

    func testBestMatchUsesDurationAndPrefersSynced() {
        let plainOnly = record(duration: 200, plain: "words", synced: nil)
        let synced = record(duration: 201.5, plain: "words", synced: "[00:01.00] words")
        let wrongLength = record(duration: 260, plain: nil, synced: "[00:01.00] other")
        let empty = record(duration: 200, plain: nil, synced: nil)

        XCTAssertEqual(LyricsClient.bestMatch(in: [wrongLength, empty, plainOnly, synced], durationMs: 200_000), synced)
        XCTAssertEqual(LyricsClient.bestMatch(in: [wrongLength, plainOnly], durationMs: 200_000), plainOnly)
        XCTAssertNil(LyricsClient.bestMatch(in: [wrongLength], durationMs: 200_000))
        XCTAssertEqual(LyricsClient.bestMatch(in: [wrongLength], durationMs: nil), wrongLength)
    }

    func testRequestUsesLeadArtist() throws {
        let summary = NowPlayingSummary(
            trackURI: "spotify:track:abc",
            title: "Song",
            artistLine: "Lead, Guest",
            artworkURL: nil,
            isPlaying: true,
            deviceName: nil,
            progressMs: 0,
            durationMs: 180_000,
            sampledAt: Date()
        )
        let request = try XCTUnwrap(LyricsRequest(summary: summary))

        XCTAssertEqual(request, LyricsRequest(id: "spotify:track:abc", title: "Song", artist: "Lead", durationMs: 180_000))
    }

    private func record(duration: Double?, plain: String?, synced: String?) -> LRCLibRecord {
        LRCLibRecord(
            trackName: "Song",
            artistName: "Artist",
            duration: duration,
            instrumental: false,
            plainLyrics: plain,
            syncedLyrics: synced
        )
    }
}
