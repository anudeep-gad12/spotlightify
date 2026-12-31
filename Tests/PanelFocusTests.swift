import AppKit
import XCTest
@testable import Spotlightify

/// Opt in with TEST_RUNNER_PANEL_FOCUS_APP=com.google.Chrome (or another running app).
@MainActor
final class PanelFocusTests: XCTestCase {
    func testSearchTakesKeyboardFocusWithoutSwitchingApps() async throws {
        guard let bundleID = ProcessInfo.processInfo.environment["PANEL_FOCUS_APP"] else {
            throw XCTSkip("Set PANEL_FOCUS_APP to test keyboard focus over another app")
        }
        let otherApp = try XCTUnwrap(NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first)
        let originalApp = NSWorkspace.shared.frontmostApplication
        defer { originalApp?.activate() }
        XCTAssertTrue(otherApp.activate())
        for _ in 0..<50 where !otherApp.isActive {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertTrue(otherApp.isActive)

        // Show the real window without starting Spotify, registering hotkeys or loading credentials.
        let environment = AppEnvironment()
        environment.searchViewModel.isSpotifyConfigured = { true }
        let controller = SearchPanelController(environment: environment)
        defer { controller.close() }
        let window = try XCTUnwrap(controller.window)
        for _ in 0..<2 {
            controller.toggle()
            try await Task.sleep(for: .milliseconds(150))
            XCTAssertTrue(otherApp.isActive)
            XCTAssertTrue(window.isKeyWindow)
            let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
            XCTAssertTrue(editor.isFieldEditor && editor.isEditable)
            // Send only to the test host's key window, never to the user's foreground app.
            let keyWindow = try XCTUnwrap(NSApp.keyWindow)
            XCTAssertTrue(keyWindow === window)
            let key = try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: keyWindow.windowNumber, context: nil, characters: "a",
                charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0
            ))
            keyWindow.sendEvent(key)
            XCTAssertEqual(environment.searchViewModel.query, "a")
            editor.deleteBackward(nil)
            XCTAssertEqual(environment.searchViewModel.query, "")
            controller.close()
            XCTAssertFalse(window.isKeyWindow)
            XCTAssertTrue(otherApp.isActive)
        }
    }
}
