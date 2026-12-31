import XCTest
@testable import Spotlightify

final class NowPlayingTests: XCTestCase {
    func testDisplayUpdatesFollowSamplesAndStopWhenPausedOrFinished() {
        let start = Date(timeIntervalSince1970: 1_000)
        let playing = makeSummary(progressMs: 10_500, durationMs: 20_000, isPlaying: true, sampledAt: start)
        XCTAssertEqual(playing.nextDisplayUpdate(at: 11_500) { _ in 12_000 }, start.addingTimeInterval(1.5))
        XCTAssertNil(playing.nextDisplayUpdate(at: 20_000) { _ in 21_000 })
        XCTAssertNil(playing.nextDisplayUpdate(at: 20_000) { _ in 20_000 })
        XCTAssertNil(playing.nextDisplayUpdate(at: 11_500) { _ in nil })
        let paused = playing.with(isPlaying: false, progressMs: 10_500, sampledAt: start)
        XCTAssertNil(paused.nextDisplayUpdate(at: 10_500) { _ in 11_000 })
    }

    func testProgressAdvancesWhilePlayingAndStopsAtDuration() {
        let start = Date(timeIntervalSince1970: 1_000)
        let summary = makeSummary(progressMs: 10_000, durationMs: 20_000, isPlaying: true, sampledAt: start)

        XCTAssertEqual(summary.progressMs(at: start.addingTimeInterval(5)), 15_000)
        XCTAssertEqual(summary.progressMs(at: start.addingTimeInterval(60)), 20_000)
        XCTAssertEqual(summary.remainingMs(at: start.addingTimeInterval(4)), 6_000)
    }

    func testProgressHoldsWhilePaused() {
        let start = Date(timeIntervalSince1970: 1_000)
        let summary = makeSummary(progressMs: 10_000, durationMs: 20_000, isPlaying: false, sampledAt: start)

        XCTAssertEqual(summary.progressMs(at: start.addingTimeInterval(30)), 10_000)
        XCTAssertEqual(summary.progressFraction(at: start.addingTimeInterval(30)), 0.5)
    }

    func testPlayerEventParsesSpotifyBroadcast() {
        let event = SpotifyPlayerEvent(userInfo: [
            "Player State": "Playing",
            "Track ID": "spotify:track:abc",
            "Name": "Song",
            "Artist": "Artist",
            "Playback Position": NSNumber(value: 12.5),
            "Duration": NSNumber(value: 180_000)
        ])

        XCTAssertEqual(event, SpotifyPlayerEvent(
            state: .playing,
            trackURI: "spotify:track:abc",
            title: "Song",
            artist: "Artist",
            positionMs: 12_500,
            durationMs: 180_000
        ))
    }

    func testPlayerEventIgnoresUnknownPayloads() {
        XCTAssertNil(SpotifyPlayerEvent(userInfo: nil))
        XCTAssertNil(SpotifyPlayerEvent(userInfo: ["Player State": "Buffering"]))
    }

    func testMenuBarTitleOnlyShowsWhilePlayingAndTruncates() {
        let playing = MenuBarNowPlaying(title: "Harder, Better, Faster, Stronger", artist: "Daft Punk", isPlaying: true)
        let paused = MenuBarNowPlaying(title: "Song", artist: "Artist", isPlaying: false)

        XCTAssertNil(StatusBarController.menuBarTitle(for: nil))
        XCTAssertNil(StatusBarController.menuBarTitle(for: paused))
        XCTAssertEqual(StatusBarController.menuBarTitle(for: playing, maxLength: 100), "Harder, Better, Faster, Stronger — Daft Punk")

        let truncated = StatusBarController.menuBarTitle(for: playing, maxLength: 20)
        XCTAssertEqual(truncated?.count, 20)
        XCTAssertEqual(truncated?.hasSuffix("…"), true)
    }

    func testStaleAPIReadDoesNotUndoARecentSeek() {
        let seekAt = Date(timeIntervalSince1970: 1_000)
        let shown = makeSummary(progressMs: 60_000, durationMs: 200_000, isPlaying: true, sampledAt: seekAt)
        // The API still reports where playback was before the seek.
        let stale = makeSummary(progressMs: 12_000, durationMs: 200_000, isPlaying: true, sampledAt: seekAt.addingTimeInterval(1))

        let kept = SearchViewModel.keepingTrustedPosition(
            stale,
            shown: .showing(shown),
            trustedAt: seekAt,
            now: seekAt.addingTimeInterval(1)
        )
        XCTAssertEqual(kept.progressMs(at: seekAt.addingTimeInterval(1)), 61_000)
    }

    func testAPIReadPositionWinsOnceTrustExpiresOrTrackDiffers() {
        let seekAt = Date(timeIntervalSince1970: 1_000)
        let shown = makeSummary(progressMs: 60_000, durationMs: 200_000, isPlaying: true, sampledAt: seekAt)
        let later = seekAt.addingTimeInterval(SearchViewModel.positionTrustWindow + 1)
        let fetched = makeSummary(progressMs: 12_000, durationMs: 200_000, isPlaying: true, sampledAt: later)

        XCTAssertEqual(
            SearchViewModel.keepingTrustedPosition(fetched, shown: .showing(shown), trustedAt: seekAt, now: later),
            fetched
        )

        let otherTrack = NowPlayingSummary(
            trackURI: "spotify:track:other", title: "Other", artistLine: "Artist", artworkURL: nil,
            isPlaying: true, deviceName: nil, progressMs: 1_000, durationMs: 100_000, sampledAt: seekAt
        )
        XCTAssertEqual(
            SearchViewModel.keepingTrustedPosition(otherTrack, shown: .showing(shown), trustedAt: seekAt, now: seekAt),
            otherTrack
        )
    }

    private func makeSummary(progressMs: Int, durationMs: Int, isPlaying: Bool, sampledAt: Date) -> NowPlayingSummary {
        NowPlayingSummary(
            trackURI: "spotify:track:now",
            title: "Now",
            artistLine: "Artist",
            artworkURL: nil,
            isPlaying: isPlaying,
            deviceName: nil,
            progressMs: progressMs,
            durationMs: durationMs,
            sampledAt: sampledAt
        )
    }
}
