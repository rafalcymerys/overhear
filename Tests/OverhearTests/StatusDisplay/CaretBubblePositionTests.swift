import AppKit
import XCTest
@testable import Overhear

/// Where the bubble goes by the overlay position setting: by the caret, or
/// fixed at the top or bottom of the screen. `Specs/StatusDisplay.md`.
@MainActor
final class CaretBubblePositionTests: OverhearTestCase {
    private func makeBubble(_ appState: AppState,
                            position: OverlayPosition,
                            caretLocation: @escaping @MainActor () -> CaretLocation)
        -> (CaretBubbleController, AppSettings) {
        let settings = AppSettings(defaults: makeDefaults(), availableHotWords: HotWord.builtIn)
        settings.overlayPosition = position
        let bubble = CaretBubbleController(appState: appState, onStop: {}, settings: settings,
                                           caretLocation: caretLocation, focus: FakeFocus(), animates: false)
        addTeardownBlock { @MainActor in bubble.panel?.orderOut(nil) }
        return (bubble, settings)
    }

    private func assertAtBottomOfScreen(_ panel: NSPanel?, file: StaticString = #filePath, line: UInt = #line) {
        guard let frame = panel?.frame, let visible = NSScreen.main?.visibleFrame else {
            return XCTFail("no panel, or no screen to measure it against", file: file, line: line)
        }
        XCTAssertEqual(panel?.isVisible, true, file: file, line: line)
        XCTAssertEqual(frame.midX, visible.midX, accuracy: 1, "centred", file: file, line: line)
        XCTAssertGreaterThanOrEqual(frame.minY, visible.minY, "above the Dock", file: file, line: line)
        XCTAssertLessThan(frame.minY, visible.minY + 20, "just above it", file: file, line: line)
    }

    func testTopIgnoresTheCaret() {
        let appState = AppState()
        let (bubble, _) = makeBubble(appState, position: .top, caretLocation: { .at(self.caretAtMiddle()) })

        appState.status = .ready
        assertAtTopOfScreen(bubble.panel)
    }

    func testBottomSitsAboveTheDock() {
        let appState = AppState()
        let (bubble, _) = makeBubble(appState, position: .bottom, caretLocation: { .at(self.caretAtMiddle()) })

        appState.status = .ready
        assertAtBottomOfScreen(bubble.panel)
    }

    /// A wrapping preview grows upwards, its bottom edge staying put.
    func testBottomGrowsUpwards() throws {
        let appState = AppState()
        let (bubble, settings) = makeBubble(appState, position: .bottom, caretLocation: { .unknown })
        settings.showOverlay = true

        appState.status = .listening
        let before = try XCTUnwrap(bubble.panel?.frame)
        appState.partialTranscription = String(repeating: "a rather long sentence ", count: 60)
        let after = try XCTUnwrap(bubble.panel?.frame)

        XCTAssertGreaterThan(after.height, before.height)
        XCTAssertEqual(after.minY, before.minY, accuracy: 0.5)
        assertAtBottomOfScreen(bubble.panel)
    }

    /// Fixed, the bubble still stays off a password field…
    func testFixedStillHidesForAPasswordField() {
        let appState = AppState()
        let (bubble, _) = makeBubble(appState, position: .bottom, caretLocation: { .secure })

        appState.status = .ready
        XCTAssertNotEqual(bubble.panel?.isVisible, true)
    }

    /// …but not off a caret scrolled out of view, which it never sat beside.
    func testFixedShowsWithTheCaretOutOfView() {
        let appState = AppState()
        let (bubble, _) = makeBubble(appState, position: .top, caretLocation: { .outOfView })

        appState.status = .ready
        assertAtTopOfScreen(bubble.panel)
    }

    func testMovesWhenTheSettingChanges() {
        let appState = AppState()
        let caret = caretAtMiddle()
        let (bubble, settings) = makeBubble(appState, position: .caret, caretLocation: { .at(caret) })

        appState.status = .ready
        XCTAssertEqual(bubble.panel?.frame.maxY ?? 0, caret.minY, accuracy: 10, "under the caret")

        settings.overlayPosition = .bottom
        assertAtBottomOfScreen(bubble.panel)

        settings.overlayPosition = .top
        assertAtTopOfScreen(bubble.panel)
    }
}
