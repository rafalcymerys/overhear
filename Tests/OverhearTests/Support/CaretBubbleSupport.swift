import AppKit
import XCTest
@testable import Overhear

/// What the caret bubble's tests share: a caret to put it by, a controller
/// over settings of their own, and focus that moves on request.
@MainActor
extension OverhearTestCase {
    var bubbleScreen: NSRect { NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900) }

    func caretAtMiddle(dx: CGFloat = 0, dy: CGFloat = 0) -> NSRect {
        NSRect(x: bubbleScreen.midX + dx, y: bubbleScreen.midY + dy, width: 0, height: 16)
    }

    func assertAtTopOfScreen(_ panel: NSPanel?, file: StaticString = #filePath, line: UInt = #line) {
        guard let frame = panel?.frame, let visible = NSScreen.main?.visibleFrame else {
            return XCTFail("no panel, or no screen to measure it against", file: file, line: line)
        }
        XCTAssertEqual(panel?.isVisible, true, file: file, line: line)
        XCTAssertEqual(frame.midX, visible.midX, accuracy: 1, "centred", file: file, line: line)
        XCTAssertLessThanOrEqual(frame.maxY, visible.maxY, "below the menu bar", file: file, line: line)
        XCTAssertGreaterThan(frame.maxY, visible.maxY - 20, "just below it", file: file, line: line)
    }

    func makeBubble(_ appState: AppState,
                    caretLocation: @escaping @MainActor () -> CaretLocation,
                    focus: FakeFocus,
                    showOverlay: Bool = false,
                    onStop: @escaping () -> Void = {},
                    mouse: @escaping @MainActor () -> NSPoint = { .zero }) -> CaretBubbleController {
        let settings = AppSettings(defaults: makeDefaults(), availableHotWords: HotWord.builtIn)
        settings.showOverlay = showOverlay
        let bubble = CaretBubbleController(appState: appState, onStop: onStop, settings: settings,
                                           caretLocation: caretLocation, focus: focus, animates: false,
                                           mouseLocation: mouse)
        addTeardownBlock { @MainActor in bubble.panel?.orderOut(nil) }
        return bubble
    }
}

/// Focus that moves when the test says so.
@MainActor
final class FakeFocus: FocusWatching {
    var onChange: (() -> Void)?
    var onCaretMove: (() -> Void)?
    private(set) var isWatching = false

    func start() { isWatching = true }
    func stop() { isWatching = false }

    func move() { onChange?() }
    func moveCaret() { onCaretMove?() }
}

extension NSRect {
    var center: NSPoint { NSPoint(x: midX, y: midY) }
}
