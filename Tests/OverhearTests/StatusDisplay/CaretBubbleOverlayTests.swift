import AppKit
import XCTest
@testable import Overhear

/// The caret bubble as the overlay: the stop button, what it shows through an
/// utterance, when it takes a click, and the setting. `Specs/StatusDisplay.md`.
@MainActor
final class CaretBubbleOverlayTests: OverhearTestCase {
    /// Dictating with nothing heard: a stop button, which takes a click only
    /// with the pointer over it.
    func testOffersStopWhileWaiting() {
        let appState = AppState()
        var mouse = NSPoint.zero
        let bubble = makeBubble(appState, caretLocation: { .at(self.caretAtMiddle()) },
                                focus: FakeFocus(), showOverlay: true, mouse: { mouse })

        appState.status = .ready
        let frame = try? XCTUnwrap(bubble.panel?.frame)

        XCTAssertEqual(bubble.content, .stop)
        XCTAssertTrue(bubble.showsStop)
        XCTAssertEqual(bubble.panel?.isVisible, true)
        XCTAssertFalse(bubble.panel?.canBecomeKey ?? true, "clicking it must not take focus from the field")

        mouse = CaretBubbleView.stopButtonFrame(in: frame ?? .zero).center
        appState.status = .ready
        XCTAssertEqual(bubble.panel?.ignoresMouseEvents, false, "the stop button must take its click")
    }

    /// The button is a microphone until the pointer comes onto it, and a stop
    /// square while it is there.
    func testTurnsIntoStopUnderThePointer() throws {
        let appState = AppState()
        var mouse = NSPoint.zero
        let bubble = makeBubble(appState, caretLocation: { .at(self.caretAtMiddle()) },
                                focus: FakeFocus(), showOverlay: true, mouse: { mouse })

        appState.status = .ready
        XCTAssertFalse(bubble.isStopHovered)

        let frame = try XCTUnwrap(bubble.panel?.frame)
        mouse = CaretBubbleView.stopButtonFrame(in: frame).center
        appState.status = .ready
        XCTAssertTrue(bubble.isStopHovered)

        mouse = .zero
        appState.status = .listening
        XCTAssertFalse(bubble.isStopHovered)

        mouse = CaretBubbleView.stopButtonFrame(in: frame).center
        appState.status = .ready
        appState.status = .idle
        XCTAssertFalse(bubble.isStopHovered, "a bubble taken down forgets the pointer")
    }

    /// The button stays through the utterance, so it can be clicked at any
    /// point of one — and the words beside it stay click-through.
    func testKeepsTheButtonThroughAnUtterance() throws {
        let appState = AppState()
        var mouse = NSPoint.zero
        let bubble = makeBubble(appState, caretLocation: { .at(self.caretAtMiddle()) },
                                focus: FakeFocus(), showOverlay: true, mouse: { mouse })

        appState.status = .ready
        appState.status = .listening
        XCTAssertEqual(bubble.content, .listening)
        XCTAssertTrue(bubble.showsStop)

        appState.partialTranscription = "so far, and a good deal more than that"
        let frame = try XCTUnwrap(bubble.panel?.frame)
        XCTAssertTrue(bubble.showsStop)

        mouse = NSPoint(x: frame.maxX - 20, y: frame.midY)
        appState.partialTranscription = "so far, and a good deal more than that, too"
        XCTAssertEqual(bubble.panel?.ignoresMouseEvents, true, "a click on the words is meant for the field")

        // Measured again after the words changed, though at the left end the
        // button stays where it was.
        let widened = try XCTUnwrap(bubble.panel?.frame)
        mouse = CaretBubbleView.stopButtonFrame(in: widened).center
        appState.partialTranscription = "so far, and a good deal more than that, too"
        XCTAssertEqual(bubble.panel?.ignoresMouseEvents, false, "a click on the button is the button's")
    }

    /// Speech, then its preview, then the insertion — and back to stop.
    func testGoesFromListeningToTextAndBack() {
        let appState = AppState()
        let bubble = makeBubble(appState, caretLocation: { .at(self.caretAtMiddle()) },
                                focus: FakeFocus(), showOverlay: true)

        appState.status = .ready
        appState.status = .listening
        XCTAssertEqual(bubble.content, .listening)

        appState.partialTranscription = "so far"
        XCTAssertEqual(bubble.content, .text("so far"))

        appState.status = .transcribing
        XCTAssertEqual(bubble.content, .text("so far"), "the preview stays up until the text arrives")

        appState.partialTranscription = nil
        appState.status = .ready
        XCTAssertEqual(bubble.content, .stop)
    }

    /// With the overlay off the preview carries no button, and takes no
    /// clicks anywhere.
    func testThePreviewAloneHasNoButton() {
        let appState = AppState()
        let bubble = makeBubble(appState, caretLocation: { .unknown }, focus: FakeFocus(),
                                mouse: { NSScreen.main.map { NSPoint(x: $0.visibleFrame.midX, y: $0.visibleFrame.maxY - 20) } ?? .zero })

        appState.partialTranscription = "so far"

        XCTAssertFalse(bubble.showsStop)
        XCTAssertEqual(bubble.panel?.ignoresMouseEvents, true)
    }

    /// Going from the listening mark to the words heard leaves the bubble where it
    /// was and the same height, so the words appear where the status was —
    /// including once SwiftUI has laid the new content out, which left to
    /// itself resizes the panel to a height of its own.
    func testKeepsItsTopEdgeAsTheContentChanges() async throws {
        let appState = AppState()
        let caret = caretAtMiddle()
        let bubble = makeBubble(appState, caretLocation: { .at(caret) }, focus: FakeFocus(), showOverlay: true)

        appState.status = .listening
        try await Task.sleep(for: .milliseconds(200))
        let listening = try XCTUnwrap(bubble.panel?.frame)

        appState.partialTranscription = "so far"
        try await Task.sleep(for: .milliseconds(200))
        let text = try XCTUnwrap(bubble.panel?.frame)
        XCTAssertEqual(text.maxY, listening.maxY, accuracy: 0.5, "the top edge stays put")
        XCTAssertEqual(text.height, listening.height, accuracy: 0.5,
                       "one line of words is as tall as one line of status, so they sit at the same height")
        XCTAssertEqual(text.minX, listening.minX, accuracy: 0.5, "and so does the left one")

        appState.partialTranscription = String(repeating: "and then it went on and on ", count: 8)
        try await Task.sleep(for: .milliseconds(200))
        let wrapped = try XCTUnwrap(bubble.panel?.frame)
        XCTAssertEqual(wrapped.maxY, listening.maxY, accuracy: 0.5, "wrapping grows it downwards")
    }

    /// With the preview off, transcribing is the button alone: its ring
    /// says it, with no words beside it.
    func testTranscribesWithoutWords() throws {
        let appState = AppState()
        let bubble = makeBubble(appState, caretLocation: { .unknown }, focus: FakeFocus(), showOverlay: true)

        appState.status = .listening
        appState.status = .transcribing

        XCTAssertEqual(bubble.content, .transcribing)
        let frame = try XCTUnwrap(bubble.panel?.frame)
        appState.status = .ready
        XCTAssertEqual(bubble.panel?.frame.size, frame.size, "as small as the stop button alone")
    }

    func testShowsCancelAndFailureWhileDictating() {
        let appState = AppState()
        let bubble = makeBubble(appState, caretLocation: { .unknown }, focus: FakeFocus(), showOverlay: true)

        appState.status = .ready
        appState.showCancelled = true
        XCTAssertEqual(bubble.content, .cancelled)
        appState.showCancelled = false
        appState.showFailedBatch = true
        XCTAssertEqual(bubble.content, .failed)
    }

    /// Loading, idle and failing are not dictation, and the bubble says
    /// nothing about them — the menu bar icon carries those.
    func testStaysAwayOutsideDictation() {
        let appState = AppState()
        let bubble = makeBubble(appState, caretLocation: { .unknown }, focus: FakeFocus(), showOverlay: true)

        for status in [EngineStatus.loading, .idle, .error, .stopped] {
            appState.status = status
            XCTAssertNil(bubble.content, "\(status)")
            XCTAssertNotEqual(bubble.panel?.isVisible, true, "\(status)")
        }
    }

    /// The setting applies at once, either way, and leaves the preview to its
    /// own setting.
    func testTheOverlaySettingAppliesWhileDictating() {
        let appState = AppState()
        let settings = AppSettings(defaults: makeDefaults(), availableHotWords: HotWord.builtIn)
        let bubble = CaretBubbleController(appState: appState, onStop: {}, settings: settings,
                                           caretLocation: { .unknown }, focus: FakeFocus(), animates: false)
        addTeardownBlock { @MainActor in bubble.panel?.orderOut(nil) }

        appState.status = .ready
        XCTAssertEqual(bubble.panel?.isVisible, true)

        settings.showOverlay = false
        XCTAssertNotEqual(bubble.panel?.isVisible, true)

        appState.partialTranscription = "so far"
        XCTAssertEqual(bubble.content, .text("so far"), "the preview is not the overlay")

        appState.partialTranscription = nil
        settings.showOverlay = true
        XCTAssertEqual(bubble.content, .stop)
    }
}
