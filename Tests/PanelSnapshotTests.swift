import AppKit
import SwiftUI
import XCTest
@testable import Spotlightify

/// Renders the panel in fixed states to PNGs for design review. Skipped unless
/// SNAPSHOT_DIR is set (pass TEST_RUNNER_SNAPSHOT_DIR to xcodebuild).
@MainActor
final class PanelSnapshotTests: XCTestCase {
    private var outputDirectory: URL!

    override func setUp() async throws {
        guard let path = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else {
            throw XCTSkip("Set SNAPSHOT_DIR to render panel snapshots")
        }
        outputDirectory = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
    }

    func testRenderPanelStates() async throws {
        // Bring the test host forward first, so the opening render isn't an inactive window.
        NSApp.activate(ignoringOtherApps: true)
        try await Task.sleep(for: .milliseconds(500))

        for appearance in [AppearancePreference.light, .dark] {
            let suffix = appearance == .light ? "light" : "dark"

            let listening = try await makeFixture(appearance: appearance)
            try await render(listening, name: "listening-\(suffix)")

            let working = try await makeFixture(appearance: appearance)
            working.search.query = "massive"
            // The search field echoes its text back once it renders, so results land after that.
            try await render(working, name: "working-\(suffix)") {
                working.search.applySearchResults(Self.results)
                working.search.moveSelection(by: 1)
            }

            let idle = try await makeFixture(appearance: appearance, playing: false)
            try await render(idle, name: "nothing-playing-\(suffix)")

            let setup = try await makeFixture(appearance: appearance, playing: false)
            setup.search.presentSetup(clientID: "", hasSavedClientID: false)
            try await render(setup, name: "setup-\(suffix)")
        }
    }

    /// Switches the theme on one live panel the way the app does (store + window appearance)
    /// and checks the land and water actually repaint for each choice, including back to System.
    func testThemeSwitchRepaintsLandAndWater() async throws {
        NSApp.activate(ignoringOtherApps: true)
        let fixture = try await makeFixture(appearance: .light, playing: false)
        let view = SearchPanelView(
            viewModel: fixture.search,
            lyricsViewModel: fixture.lyrics,
            appearanceStore: fixture.appearance,
            onAppearanceChanged: { _ in }
        )
        let size = NSSize(width: SearchPanelLayout.windowWidth, height: SearchPanelLayout.windowHeight)
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: size)
        let window = KeyPanel(contentRect: NSRect(x: -4000, y: -4000, width: size.width, height: size.height), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = hosting
        window.appearance = AppearancePreference.light.appKitAppearance
        window.makeKeyAndOrderFront(nil)

        let systemIsDark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        var log: [String] = []
        var failures: [String] = []

        for preference in [AppearancePreference.light, .dark, .system, .light, .system, .dark] {
            fixture.appearance.setPreference(preference)
            window.appearance = preference.appKitAppearance
            try await Task.sleep(for: .milliseconds(900))

            let expectDark = preference == .dark || (preference == .system && systemIsDark)
            let water = sample(hosting, x: SearchPanelLayout.windowInset + SearchPanelLayout.cardWidth - 60, y: SearchPanelLayout.windowInset + 500)
            let land = sample(hosting, x: SearchPanelLayout.windowInset + 60, y: SearchPanelLayout.windowInset + 500)
            let waterDark = water < 0.3
            let landDark = land < 0.55
            log.append("\(preference.rawValue): water=\(String(format: "%.2f", water)) land=\(String(format: "%.2f", land)) expectDark=\(expectDark)")
            if waterDark != expectDark || landDark != expectDark {
                failures.append(log.last!)
            }
        }
        print("THEME-SWITCH\n" + log.joined(separator: "\n"))
        window.orderOut(nil)
        XCTAssertTrue(failures.isEmpty, "Theme didn't repaint: \(failures)")
    }

    /// Brightness (0-1) of the panel at a point in window coordinates (origin top-left).
    private func sample(_ view: NSView, x: CGFloat, y: CGFloat) -> CGFloat {
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return -1 }
        view.cacheDisplay(in: view.bounds, to: rep)
        let scale = CGFloat(rep.pixelsWide) / view.bounds.width
        guard let color = rep.colorAt(x: Int(x * scale), y: Int(y * scale))?.usingColorSpace(.sRGB) else { return -1 }
        return 0.2126 * color.redComponent + 0.7152 * color.greenComponent + 0.0722 * color.blueComponent
    }

    // MARK: Fixtures

    private struct Fixture {
        let search: SearchViewModel
        let lyrics: LyricsViewModel
        let appearance: AppearancePreferenceStore
    }

    private func makeFixture(appearance: AppearancePreference, playing: Bool = true) async throws -> Fixture {
        let configuration = AppConfiguration(bundledSpotifyClientID: "test", callbackScheme: "spotlightify")
        let authManager = SpotifyAuthManager(
            configuration: configuration,
            keychain: KeychainStore(service: "panel-snapshot-tests"),
            clientIDProvider: { "" },
            session: .shared
        )
        // A long debounce keeps typed queries from firing real (failing) searches.
        let search = SearchViewModel(
            apiClient: SpotifyAPIClient(authManager: authManager),
            redirectURI: "http://127.0.0.1:43821/callback",
            debounceDelay: .seconds(3_600)
        )

        let defaults = UserDefaults(suiteName: "panel-snapshots-\(UUID().uuidString)")!
        let appearanceStore = AppearancePreferenceStore(defaults: defaults)
        appearanceStore.setPreference(appearance)

        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.protocolClasses = [StubLyricsProtocol.self]
        let lyrics = LyricsViewModel(client: LyricsClient(session: URLSession(configuration: sessionConfiguration)), defaults: defaults)

        if playing {
            search.applyPlayerEvent(Self.playingEvent)
            if case .showing(let summary) = search.nowPlayingState, let request = LyricsRequest(summary: summary) {
                await lyrics.load(request)
            }
        }
        search.setPresented(true)
        return Fixture(search: search, lyrics: lyrics, appearance: appearanceStore)
    }

    private func render(_ fixture: Fixture, name: String, afterAppear: (() -> Void)? = nil) async throws {
        let view = SearchPanelView(
            viewModel: fixture.search,
            lyricsViewModel: fixture.lyrics,
            appearanceStore: fixture.appearance,
            onAppearanceChanged: { _ in }
        )
        let size = NSSize(width: SearchPanelLayout.windowWidth, height: SearchPanelLayout.windowHeight)
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: size)

        let window = KeyPanel(contentRect: NSRect(x: -4000, y: -4000, width: size.width, height: size.height), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = NSColor(white: 0.55, alpha: 1)
        window.appearance = fixture.appearance.preference.appKitAppearance
        window.contentView = hosting
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)

        try await Task.sleep(for: .milliseconds(300))
        afterAppear?()
        // Let layout, the coast spring and the lyric scroll settle.
        try await Task.sleep(for: .milliseconds(1_200))
        hosting.layoutSubtreeIfNeeded()

        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
            XCTFail("No bitmap for \(name)")
            return
        }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        try data.write(to: outputDirectory.appendingPathComponent("\(name).png"))
        window.orderOut(nil)
    }

    private static let playingEvent = SpotifyPlayerEvent(
        state: .playing,
        trackURI: "spotify:track:teardrop",
        title: "Teardrop",
        artist: "Massive Attack",
        positionMs: 48_000,
        durationMs: 330_000
    )

    private static let results: SearchResults = {
        let tracks: [(String, String, String, Int)] = [
            ("Teardrop", "Massive Attack", "Mezzanine", 330_000),
            ("Angel", "Massive Attack", "Mezzanine", 379_000),
            ("Unfinished Sympathy", "Massive Attack", "Blue Lines", 308_000),
            ("Paradise Circus", "Massive Attack", "Heligoland", 297_000),
            ("Protection", "Massive Attack, Tracey Thorn", "Protection", 471_000),
            ("Inertia Creeps", "Massive Attack", "Mezzanine", 356_000),
            ("Karmacoma", "Massive Attack", "Protection", 316_000),
            ("Safe From Harm", "Massive Attack", "Blue Lines", 318_000)
        ]
        let decoded = tracks.enumerated().map { index, track in
            let json = """
            {"id":"t\(index)","name":"\(track.0)","type":"track","uri":"spotify:track:\(index == 0 ? "teardrop" : "t\(index)")",
             "duration_ms":\(track.3),"artists":[{"name":"\(track.1)"}],
             "album":{"id":"a\(index)","name":"\(track.2)","uri":"spotify:album:a\(index)","images":[]}}
            """
            return try! JSONDecoder().decode(SpotifyTrack.self, from: Data(json.utf8))
        }
        let albums = ["Mezzanine", "Blue Lines", "Protection", "Heligoland", "100th Window"].enumerated().map { index, name in
            SpotifyAlbumItem(id: "alb\(index)", name: name, artists: [], images: [], uri: "spotify:album:alb\(index)", albumType: "album", totalTracks: 10)
        }
        let artists = [SpotifyArtistItem(id: "ma", name: "Massive Attack", uri: "spotify:artist:ma", images: [])]
        return SearchResults(tracks: decoded, albums: albums, artists: artists)
    }()
}

/// Mirrors the shipping panel window: key-capable, with the palette field editor.
private final class KeyPanel: NSWindow {
    override var canBecomeKey: Bool { true }

    override func makeFirstResponder(_ responder: NSResponder?) -> Bool {
        let changed = super.makeFirstResponder(responder)
        MapFieldEditor.styleFirstResponder(of: self)
        return changed
    }

    override func becomeKey() {
        super.becomeKey()
        MapFieldEditor.styleFirstResponder(of: self)
    }
}

/// Answers LRCLIB searches with one synced result.
final class StubLyricsProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let body = """
        [{"trackName":"Teardrop","artistName":"Massive Attack","duration":330,"instrumental":false,
          "plainLyrics":"","syncedLyrics":"[00:20.00] Love, love is a verb\\n[00:26.00] Love is a doing word\\n[00:33.00] Fearless on my breath\\n[00:40.00] Gentle impulsion\\n[00:46.00] Shakes me, makes me lighter\\n[00:53.00] Fearless on my breath\\n[01:00.00] Teardrop on the fire\\n[01:06.00] Fearless on my breath"}]
        """
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
