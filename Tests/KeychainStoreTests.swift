import XCTest
@testable import Spotlightify

final class KeychainStoreTests: XCTestCase {
    private var store: KeychainStore!

    override func setUp() {
        store = KeychainStore(service: "app.spotlightify.tests.\(UUID().uuidString)")
    }

    override func tearDown() {
        try? store.deleteToken()
    }

    func testSavingAgainUpdatesTheExistingItem() throws {
        let first = SpotifyToken(accessToken: "a1", refreshToken: "r1", expiryDate: Date(timeIntervalSince1970: 1_000), scope: "x")
        let second = SpotifyToken(accessToken: "a2", refreshToken: "r2", expiryDate: Date(timeIntervalSince1970: 2_000), scope: "x y")

        try saveOrSkip(first)
        try store.save(token: second)

        XCTAssertEqual(try store.loadToken(), second)
    }

    func testDeleteThenLoadReturnsNil() throws {
        try saveOrSkip(SpotifyToken(accessToken: "a", refreshToken: "r", expiryDate: Date()))
        try store.deleteToken()

        XCTAssertNil(try store.loadToken())
    }

    /// CI runners can lack an unlocked login keychain; that's an environment gap, not a failure.
    private func saveOrSkip(_ token: SpotifyToken) throws {
        do {
            try store.save(token: token)
        } catch KeychainError.unexpectedStatus(let status)
            where [errSecInteractionNotAllowed, errSecNoDefaultKeychain, errSecNotAvailable, errSecAuthFailed].contains(status) {
            throw XCTSkip("No usable keychain here (status \(status))")
        }
    }
}
