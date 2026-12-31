import XCTest
import os
@testable import Spotlightify

@MainActor
final class PanelRequestTests: XCTestCase {
    func testRapidReopensSharePlaybackAndRecentButNotForcedReads() async throws {
        let model = try makeModel()
        model.setPresented(true)
        model.setMode(.recent)
        model.prepareForPresentation()
        await model.waitForReadsForTesting()
        guard case .loaded(let rows) = model.recentState else { return XCTFail("Missing Recent rows") }
        XCTAssertEqual(rows.count, 50)
        XCTAssertEqual(PanelProtocol.requests, ["/v1/me/player/recently-played?limit=50": 1, "/v1/me/player": 1])

        for _ in 0..<4 {
            model.setPresented(false)
            model.setPresented(true)
            model.prepareForPresentation()
            await model.waitForReadsForTesting()
        }
        XCTAssertEqual(PanelProtocol.requests.values.reduce(0, +), 2)
        model.refreshNowPlaying()
        await model.waitForReadsForTesting()
        XCTAssertEqual(PanelProtocol.requests["/v1/me/player"], 2)

        model.resetLibraryAccess()
        XCTAssertEqual(model.recentState, .idle)
        model.prepareForPresentation()
        await model.waitForReadsForTesting()
        XCTAssertEqual(PanelProtocol.requests["/v1/me/player/recently-played?limit=50"], 2)
        XCTAssertEqual(PanelProtocol.requests["/v1/me/player"], 3)
    }

    func testQueueInvalidationIsLazyWhenNotVisible() async throws {
        let model = try makeModel()
        model.setPresented(true)
        model.setMode(.queue)
        await model.waitForReadsForTesting()
        XCTAssertEqual(model.queueState, .empty)
        model.setMode(.search)
        model.refreshQueueAfterPlaybackChange()
        await model.waitForReadsForTesting()
        XCTAssertEqual(model.queueState, .idle)
        XCTAssertEqual(PanelProtocol.requests["/v1/me/player/queue"], 1)
        model.setMode(.queue)
        await model.waitForReadsForTesting()
        model.refreshQueueAfterPlaybackChange()
        await model.waitForReadsForTesting()
        XCTAssertEqual(PanelProtocol.requests["/v1/me/player/queue"], 3)
    }

    private func makeModel() throws -> SearchViewModel {
        PanelProtocol.counts.withLock { $0.removeAll() }
        let store = KeychainStore(service: "app.spotlightify.tests.\(UUID().uuidString)")
        do {
            try store.save(token: SpotifyToken(accessToken: "test", refreshToken: "test",
                                               expiryDate: Date().addingTimeInterval(3600)))
        } catch KeychainError.unexpectedStatus(let status)
            where [errSecInteractionNotAllowed, errSecNoDefaultKeychain, errSecNotAvailable, errSecAuthFailed].contains(status) {
            throw XCTSkip("No usable keychain here (status \(status))")
        }
        addTeardownBlock { try store.deleteToken() }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [PanelProtocol.self]
        let session = URLSession(configuration: config)
        let auth = SpotifyAuthManager(configuration: AppConfiguration(), keychain: store,
                                      clientIDProvider: { "" }, session: session)
        return SearchViewModel(apiClient: SpotifyAPIClient(authManager: auth, session: session),
                               redirectURI: "spotlightify://callback")
    }
}

private final class PanelProtocol: URLProtocol {
    static let counts = OSAllocatedUnfairLock(initialState: [String: Int]())
    static var requests: [String: Int] { counts.withLock { $0 } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let url = request.url!
        let key = url.path + (url.query.map { "?" + $0 } ?? "")
        Self.counts.withLock { $0[key, default: 0] += 1 }
        let body: String
        switch url.lastPathComponent {
        case "recently-played":
            let items = (0..<50).map { i in
                """
                {"track":{"name":"Test","id":"\(i)","uri":"spotify:track:\(i)","artists":[],"album":{"name":"Test","images":[]}}}
                """
            }
            body = "{\"items\":[\(items.joined(separator: ","))]}"
        case "queue": body = #"{"queue":[]}"#
        default: body = ""
        }
        let response = HTTPURLResponse(url: url, statusCode: body.isEmpty ? 204 : 200,
                                       httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if !body.isEmpty { client?.urlProtocol(self, didLoad: Data(body.utf8)) }
        client?.urlProtocolDidFinishLoading(self)
    }
}
