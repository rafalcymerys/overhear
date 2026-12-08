import AppKit
import XCTest
@testable import Overhear

/// The bubble beside the caret: up where the field says where its caret is,
/// centred below the menu bar when it does not, and nowhere for a password
/// field. `Specs/LivePreview.md`, `Specs/StatusDisplay.md`.
///
/// The preview tests run with the overlay off, so the bubble carries text and
/// nothing else; the overlay's own states are at the end.
@MainActor
final class CaretBubbleTests: OverhearTestCase {
    func testShowsUnderTheCaret() {
        let appState = AppState()
        let caret = caretAtMiddle()
        let preview = makeBubble(appState, caretLocation: { .at(caret) }, focus: FakeFocus())

        appState.partialTranscription = "so far"

        let panel = preview.panel
        XCTAssertEqual(panel?.isVisible, true)
        XCTAssertLessThanOrEqual(panel?.frame.maxY ?? .infinity, caret.minY, "below the line being written")
        XCTAssertEqual(panel?.ignoresMouseEvents, true, "it must never take a click meant for the field")
    }

    /// A field that will not say where its caret is gets the bubble centred
    /// at the top of the screen, below the menu bar.
    func testShowsAtTopOfScreenWhereTheCaretCannotBeFound() {
        let appState = AppState()
        let preview = makeBubble(appState, caretLocation: { .unknown }, focus: FakeFocus())

        appState.partialTranscription = "so far"
        appState.partialTranscription = "so far, and more"

        assertAtTopOfScreen(preview.panel)
        XCTAssertEqual(preview.panel?.ignoresMouseEvents, true)
    }

    /// A password field hides what is typed into it, so no preview shows it.
    func testShowsNothingForAPasswordField() {
        let appState = AppState()
        let preview = makeBubble(appState, caretLocation: { .secure }, focus: FakeFocus())

        appState.partialTranscription = "hunter2"

        XCTAssertNotEqual(preview.panel?.isVisible, true)
    }

    /// A Chromium window builds its accessibility tree after it is first asked,
    /// so a read that failed is tried again on a later preview of the batch —
    /// and the bubble moves from the top of the screen to the caret.
    func testTriesTheCaretAgainOnALaterPreview() {
        let appState = AppState()
        var reads = 0
        let caret = caretAtMiddle()
        let preview = makeBubble(appState, caretLocation: {
            reads += 1
            return reads >= 2 ? .at(caret) : .unknown
        }, focus: FakeFocus())

        appState.partialTranscription = "so"
        assertAtTopOfScreen(preview.panel)
        appState.partialTranscription = "so far"
        XCTAssertLessThanOrEqual(preview.panel?.frame.maxY ?? .infinity, caret.minY, "under the caret once found")

        appState.partialTranscription = "so far, and more"
        XCTAssertEqual(reads, 2, "the caret is not read again once found")
    }

    /// A field that never answers is not asked on every preview.
    func testStopsAskingAFieldThatWillNotAnswer() {
        let appState = AppState()
        var reads = 0
        let preview = makeBubble(appState, caretLocation: {
            reads += 1
            return .unknown
        }, focus: FakeFocus())

        for text in ["a", "a b", "a b c", "a b c d", "a b c d e"] { appState.partialTranscription = text }

        XCTAssertEqual(reads, 3)
        assertAtTopOfScreen(preview.panel)
    }

    func testHidesOnceTheBatchIsDone() {
        let appState = AppState()
        let caret = caretAtMiddle()
        let preview = makeBubble(appState, caretLocation: { .at(caret) }, focus: FakeFocus())

        appState.partialTranscription = "so far"
        appState.partialTranscription = nil

        XCTAssertEqual(preview.panel?.isVisible, false)
    }

    func testHidesOnceTheBatchIsDoneWithNoCaret() {
        let appState = AppState()
        let preview = makeBubble(appState, caretLocation: { .unknown }, focus: FakeFocus())

        appState.partialTranscription = "so far"
        appState.partialTranscription = nil

        XCTAssertEqual(preview.panel?.isVisible, false)
    }

    // MARK: - Following focus

    /// Text goes wherever focus is when the batch is pasted, so the bubble
    /// goes there too.
    func testMovesWithFocus() {
        let appState = AppState()
        let focus = FakeFocus()
        let first = caretAtMiddle(dx: -200)
        let second = caretAtMiddle(dx: 100, dy: 120)
        var caret = first
        let preview = makeBubble(appState, caretLocation: { .at(caret) }, focus: focus)

        appState.partialTranscription = "so far"
        let before = preview.panel?.frame

        caret = second
        focus.move()

        let after = preview.panel?.frame
        XCTAssertNotEqual(before, after)
        XCTAssertLessThanOrEqual(after?.maxY ?? .infinity, second.minY, "under the new caret")
        XCTAssertEqual(preview.panel?.isVisible, true)
    }

    /// Focus moving into a field that will not say where its caret is moves
    /// the bubble to the top of the screen, rather than leaving it over the
    /// field that no longer gets the text.
    func testMovesToTopOfScreenWhenFocusMovesSomewhereUnreadable() {
        let appState = AppState()
        let focus = FakeFocus()
        var location = CaretLocation.at(caretAtMiddle())
        let preview = makeBubble(appState, caretLocation: { location }, focus: focus)

        appState.partialTranscription = "so far"
        location = .unknown
        focus.move()

        assertAtTopOfScreen(preview.panel)
    }

    /// Focus moving into a password field takes the bubble down.
    func testHidesWhenFocusMovesToAPasswordField() {
        let appState = AppState()
        let focus = FakeFocus()
        var location = CaretLocation.at(caretAtMiddle())
        let preview = makeBubble(appState, caretLocation: { location }, focus: focus)

        appState.partialTranscription = "so far"
        location = .secure
        focus.move()

        XCTAssertEqual(preview.panel?.isVisible, false)
    }

    /// Back in a field that answers, the bubble goes under its caret — the
    /// reads spent on the field that would not are not held against this one.
    func testMovesUnderTheCaretWhenFocusReturnsToAReadableField() {
        let appState = AppState()
        let focus = FakeFocus()
        let readable = caretAtMiddle()
        var location = CaretLocation.unknown
        let preview = makeBubble(appState, caretLocation: { location }, focus: focus)

        for text in ["a", "a b", "a b c", "a b c d"] { appState.partialTranscription = text }
        assertAtTopOfScreen(preview.panel)

        location = .at(readable)
        focus.move()

        XCTAssertEqual(preview.panel?.isVisible, true)
        XCTAssertLessThanOrEqual(preview.panel?.frame.maxY ?? .infinity, readable.minY)
    }

    /// Focus is watched only while there is a preview to move, so nothing is
    /// observing anyone's applications between utterances.
    func testWatchesFocusOnlyWhileAPreviewIsUp() {
        let appState = AppState()
        let focus = FakeFocus()
        let caret = caretAtMiddle()
        let preview = makeBubble(appState, caretLocation: { .at(caret) }, focus: focus)
        XCTAssertFalse(focus.isWatching)

        appState.partialTranscription = "so far"
        XCTAssertTrue(focus.isWatching)

        appState.partialTranscription = nil
        XCTAssertFalse(focus.isWatching)
        withExtendedLifetime(preview) {}
    }

    /// A focus change announced after the batch was inserted brings nothing
    /// back.
    func testIgnoresFocusMovingOnceTheBatchIsDone() {
        let appState = AppState()
        let focus = FakeFocus()
        let caret = caretAtMiddle()
        let preview = makeBubble(appState, caretLocation: { .at(caret) }, focus: focus)

        appState.partialTranscription = "so far"
        appState.partialTranscription = nil
        focus.move()

        XCTAssertEqual(preview.panel?.isVisible, false)
    }

    /// Wide before tall: a sentence stays on one line until the bubble is
    /// 800 points wide, and only then wraps.
    func testGrowsWideBeforeItWraps() throws {
        let appState = AppState()
        let preview = makeBubble(appState, caretLocation: { .unknown }, focus: FakeFocus())

        appState.partialTranscription = "so far"
        let short = try XCTUnwrap(preview.panel?.frame)

        appState.partialTranscription = "the quick brown fox jumps over the lazy dog and keeps on running"
        let sentence = try XCTUnwrap(preview.panel?.frame)
        XCTAssertGreaterThan(sentence.width, 420, "a sentence widens the bubble")
        XCTAssertEqual(sentence.height, short.height, "and stays on one line")

        appState.partialTranscription = String(repeating: "and then it went on and on ", count: 8)
        let paragraph = try XCTUnwrap(preview.panel?.frame)
        XCTAssertLessThanOrEqual(paragraph.width, 800)
        XCTAssertGreaterThan(paragraph.height, short.height, "past the widest it wraps")
    }

    // MARK: - Following the caret

    /// A click, an arrow key or typing moves the caret, and the bubble goes
    /// with it.
    func testFollowsTheCaretInTheSameField() {
        let appState = AppState()
        let focus = FakeFocus()
        var caret = caretAtMiddle()
        let moved = caretAtMiddle(dx: 150, dy: -40)
        let bubble = makeBubble(appState, caretLocation: { .at(caret) }, focus: focus)

        appState.partialTranscription = "so far"
        caret = moved
        focus.moveCaret()

        let frame = bubble.panel?.frame
        XCTAssertLessThanOrEqual(frame?.maxY ?? .infinity, moved.minY, "under the moved caret")
        XCTAssertEqual(frame?.minX ?? 0, moved.minX - 10, accuracy: 1)
    }

    /// A field that answers once and then not — mid-keystroke, say — keeps
    /// the bubble where it was rather than sending it to the top of the screen.
    func testStaysPutWhenAMovedCaretCannotBeFound() {
        let appState = AppState()
        let focus = FakeFocus()
        var location = CaretLocation.at(caretAtMiddle())
        let bubble = makeBubble(appState, caretLocation: { location }, focus: focus)

        appState.partialTranscription = "so far"
        let before = bubble.panel?.frame
        location = .unknown
        focus.moveCaret()

        XCTAssertEqual(bubble.panel?.frame, before)
        XCTAssertEqual(bubble.panel?.isVisible, true)
    }

    /// Scrolling the caret out of view takes the bubble with it, and
    /// scrolling it back brings the bubble back under it.
    func testHidesWhileTheCaretIsScrolledOutOfView() {
        let appState = AppState()
        let focus = FakeFocus()
        var location = CaretLocation.at(caretAtMiddle())
        let back = caretAtMiddle(dy: 80)
        let bubble = makeBubble(appState, caretLocation: { location }, focus: focus)

        appState.partialTranscription = "so far"
        location = .outOfView
        focus.moveCaret()
        XCTAssertEqual(bubble.panel?.isVisible, false)

        appState.partialTranscription = "so far, and more"
        XCTAssertEqual(bubble.panel?.isVisible, false, "new words do not bring it back while the caret is away")

        location = .at(back)
        focus.moveCaret()
        XCTAssertEqual(bubble.panel?.isVisible, true)
        XCTAssertLessThanOrEqual(bubble.panel?.frame.maxY ?? .infinity, back.minY)
    }

    /// Animated, a move glides rather than jumps, and still ends under the
    /// caret.
    func testGlidesToAMovedCaret() async throws {
        let appState = AppState()
        let focus = FakeFocus()
        var caret = caretAtMiddle()
        let moved = caretAtMiddle(dx: 200, dy: -60)
        let settings = AppSettings(defaults: makeDefaults(), availableHotWords: HotWord.builtIn)
        settings.showOverlay = false
        let bubble = CaretBubbleController(appState: appState, onStop: {}, settings: settings,
                                           caretLocation: { .at(caret) }, focus: focus)
        addTeardownBlock { @MainActor in bubble.panel?.orderOut(nil) }

        appState.partialTranscription = "so far"
        let start = try XCTUnwrap(bubble.panel?.frame)
        caret = moved
        focus.moveCaret()

        try await Task.sleep(for: .milliseconds(400))
        let end = try XCTUnwrap(bubble.panel?.frame)
        XCTAssertNotEqual(start.origin, end.origin)
        XCTAssertEqual(end.minX, moved.minX - 10, accuracy: 1, "ends under the moved caret")
        XCTAssertLessThanOrEqual(end.maxY, moved.minY)
    }

    /// Words arriving resize the bubble at once, from its top-left corner —
    /// a box stretching to fit its words looks wrong — even with moves
    /// animated.
    func testResizesWithoutAnimating() async throws {
        let appState = AppState()
        let caret = caretAtMiddle()
        let settings = AppSettings(defaults: makeDefaults(), availableHotWords: HotWord.builtIn)
        settings.showOverlay = false
        let bubble = CaretBubbleController(appState: appState, onStop: {}, settings: settings,
                                           caretLocation: { .at(caret) }, focus: FakeFocus())
        addTeardownBlock { @MainActor in bubble.panel?.orderOut(nil) }

        appState.partialTranscription = "so far"
        let short = try XCTUnwrap(bubble.panel?.frame)
        appState.partialTranscription = "so far, and a good deal more than that"
        let long = try XCTUnwrap(bubble.panel?.frame)

        XCTAssertGreaterThan(long.width, short.width, "the new size is there straight away")
        XCTAssertEqual(long.minX, short.minX, accuracy: 0.5)
        XCTAssertEqual(long.maxY, short.maxY, accuracy: 0.5)

        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(bubble.panel?.frame, long, "and nothing goes on moving afterwards")
    }

    /// Between batches the caret is watched only while the bubble is up —
    /// with the overlay off and no preview, nothing reads it.
    func testIgnoresCaretMovesWhileHidden() {
        let appState = AppState()
        let focus = FakeFocus()
        var reads = 0
        _ = makeBubble(appState, caretLocation: { reads += 1; return .at(self.caretAtMiddle()) }, focus: focus)

        focus.moveCaret()

        XCTAssertEqual(reads, 0)
    }
}
