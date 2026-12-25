import AppKit
import SwiftUI
import XCTest
@testable import Spotlightify

/// Guards against the panel drawing on every display refresh while music plays, which kept
/// the window server busy even with the panel closed. The window here is never ordered in:
/// the original bug drew just as much in a panel that had never been shown.
@MainActor
final class PanelIdleTests: XCTestCase {
    func testPlayingPanelOnlyRedrawsWhilePresentedAndNotOnEveryRefresh() async throws {
        let configuration = AppConfiguration()
        let authManager = SpotifyAuthManager(
            configuration: configuration,
            keychain: KeychainStore(service: "app.spotlightify.tests.\(UUID().uuidString)"),
            clientIDProvider: { "test" }
        )
        let search = SearchViewModel(
            apiClient: SpotifyAPIClient(authManager: authManager),
            redirectURI: configuration.redirectURI
        )
        let suiteName = "panel-idle-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.protocolClasses = [StubLyricsProtocol.self]
        let lyrics = LyricsViewModel(
            client: LyricsClient(session: URLSession(configuration: sessionConfiguration)),
            defaults: defaults
        )

        // The last lyric line is already being sung, so no scroll animation adds redraws.
        let summary = NowPlayingSummary(
            trackURI: "spotify:track:teardrop",
            title: "Teardrop",
            artistLine: "Massive Attack",
            artworkURL: nil,
            isPlaying: true,
            deviceName: nil,
            progressMs: 100_000,
            durationMs: 330_000,
            sampledAt: Date()
        )
        search.showNowPlayingForTesting(summary)
        await lyrics.load(try XCTUnwrap(LyricsRequest(summary: summary)))
        guard case .loaded(let loaded) = lyrics.state, loaded.isSynced else {
            return XCTFail("Expected synced lyrics, got \(lyrics.state)")
        }

        let hosting = LayoutCountingHostingView(rootView: SearchPanelView(
            viewModel: search,
            lyricsViewModel: lyrics,
            appearanceStore: AppearancePreferenceStore(defaults: defaults),
            onAppearanceChanged: { _ in }
        ))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: SearchPanelLayout.windowWidth, height: SearchPanelLayout.windowHeight),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = hosting

        let closed = try await redraws(of: hosting)
        search.setPresented(true)
        let open = try await redraws(of: hosting)
        search.setPresented(false)
        let closedAgain = try await redraws(of: hosting)
        print("PANEL-IDLE closed=\(closed) open=\(open) closedAgain=\(closedAgain)")

        XCTAssertLessThanOrEqual(closed, 3, "The panel keeps redrawing before it was ever opened")
        XCTAssertLessThanOrEqual(closedAgain, 3, "The panel keeps redrawing after it was closed")
        // The lyrics tick 10 times a second and the seek bar 4; a 60 Hz display would add 60 or more.
        XCTAssertGreaterThan(open, 3, "The panel stopped following the song while open")
        XCTAssertLessThan(open, 40, "The panel redraws on every display refresh while open")
    }

    /// Redraws in one second, after letting the previous change settle.
    private func redraws(of view: LayoutCountingHostingView<SearchPanelView>) async throws -> Int {
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(800))
        view.layoutCount = 0
        try await Task.sleep(for: .seconds(1))
        return view.layoutCount
    }
}

private final class LayoutCountingHostingView<Content: View>: NSHostingView<Content> {
    var layoutCount = 0

    override func layout() {
        layoutCount += 1
        super.layout()
    }
}
