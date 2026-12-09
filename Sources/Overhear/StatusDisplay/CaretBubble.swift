import AppKit
import QuartzCore
import Combine
import SwiftUI

/// A small bubble beside the caret: a stop button while dictation waits,
/// the orange mark alone once speech starts, and then the batch being recorded as it is
/// heard. `Specs/StatusDisplay.md`, `Specs/LivePreview.md`.
///
/// Drawn beside the field, never typed into it: the field gets the one paste
/// it always got, and nothing here touches its text, its undo history or the
/// pasteboard. Where the field will not say where its caret is — a terminal,
/// an editor that draws its own text — the bubble sits centred at the top of
/// the active screen, just below the menu bar, instead. A password field gets
/// no bubble at all.
///
/// The bubble follows focus. Text goes wherever focus is when the batch is
/// pasted, so a click into another field or a switch to another application
/// mid-sentence moves the bubble there — under the new caret, or to the top of
/// the screen where the new field will not say where its caret is.
@MainActor
final class CaretBubbleController {
    /// Exposed for tests, which assert on whether it is up and where.
    private(set) var panel: NSPanel?

    /// What the bubble shows now. Exposed for tests.
    private(set) var content: BubbleContent?

    private let onStop: () -> Void
    private var hosting: NSHostingController<CaretBubbleView>?
    private var cancellables = Set<AnyCancellable>()

    /// Where the caret was found in the field that has focus, or nil before
    /// it has been asked. Read when the bubble first goes up and again
    /// whenever focus moves, rather than on every change: the caret does not
    /// move while someone is talking, and every read is a round trip to
    /// another application.
    private var location: CaretLocation?

    /// How many reads have come back `.unknown` for the field that has focus.
    /// A few, since a Chromium window builds its tree after the first one
    /// asks; not one per change, since a field that will not answer will not
    /// start to. Focus moving starts the count again: it is another field.
    private var failedReads = 0
    private static let readsPerField = 3

    private let caretLocation: @MainActor () -> CaretLocation
    private let focus: FocusWatching
    private let screen: @MainActor () -> NSScreen?

    /// Whether moves are animated. Tests turn it off to read the frame the
    /// bubble is going to rather than one on the way there.
    private let animates: Bool

    /// Whether the bubble carries the stop button: whenever the overlay is on,
    /// alongside whatever else it shows, so dictation can be stopped at any
    /// point of an utterance. A preview shown with the overlay off has none.
    private(set) var showsStop = false

    private let mouseLocation: @MainActor () -> NSPoint
    private var mouseMonitors: [Any] = []

    /// Long enough to read as a glide, short enough that the bubble keeps up
    /// with a scroll read every 30 ms — each read picks the glide up from
    /// wherever the last one had got to.
    private static let moveDuration: TimeInterval = 0.12

    /// - Parameters:
    ///   - onStop: what the stop button does.
    ///   - settings: read for `showOverlay` and `overlayPosition`, and observed
    ///     for changes to them. Tests pass their own so they never write the
    ///     user's.
    ///   - caretLocation: where the caret is, in AppKit coordinates. A closure
    ///     so tests can place a caret without an application to read it out
    ///     of.
    ///   - focus: what says focus has moved. Tests move it by hand.
    ///   - screen: the screen the user is working on, for a caret that cannot
    ///     be found.
    ///   - mouseLocation: where the pointer is, which decides whether a click
    ///     is the stop button's. Tests put it where they like.
    init(appState: AppState,
         onStop: @escaping () -> Void,
         settings: AppSettings? = nil,
         caretLocation: @escaping @MainActor () -> CaretLocation = { FocusedField.caretLocation() },
         focus: FocusWatching? = nil,
         screen: @escaping @MainActor () -> NSScreen? = { NSScreen.main ?? NSScreen.screens.first },
         animates: Bool = true,
         mouseLocation: @escaping @MainActor () -> NSPoint = { NSEvent.mouseLocation }) {
        self.caretLocation = caretLocation
        self.screen = screen
        self.animates = animates
        self.mouseLocation = mouseLocation
        // Resolved here rather than as default arguments, which are not main
        // actor isolated.
        self.focus = focus ?? FocusWatcher()
        let settings = settings ?? .shared
        self.onStop = onStop
        self.focus.onChange = { [weak self] in self?.focusMoved() }
        self.focus.onCaretMove = { [weak self] in self?.caretMoved() }

        // Synchronous, and from the values the publishers hand over rather
        // than read back off `appState`: `@Published` announces a change
        // before it is made, and a hop to read it after would leave the bubble
        // a frame behind.
        Publishers.CombineLatest(
            Publishers.CombineLatest4(appState.$status, appState.$partialTranscription,
                                      appState.$showCancelled, appState.$showFailedBatch),
            settings.$showOverlay
        )
        .sink { [weak self] state, showOverlay in
            let (status, preview, cancelled, failed) = state
            let content = BubbleContent(status: status, preview: preview, showCancelled: cancelled,
                                        showFailedBatch: failed, showOverlay: showOverlay)
            self?.showsStop = showOverlay && content != nil
            self?.show(content)
        }
        .store(in: &cancellables)

        // Applies to the bubble on screen, not only the next one.
        settings.$overlayPosition
            .sink { [weak self] position in
                guard let self else { return }
                self.position = position
                if self.content != nil { self.present() }
            }
            .store(in: &cancellables)
    }

    /// Where the bubble goes: by the caret, or fixed at the top or bottom of
    /// the screen. Fixed, the caret is still read — a password field gets no
    /// bubble wherever it would have gone — but not followed.
    private var position: OverlayPosition = .caret

    private func show(_ content: BubbleContent?) {
        self.content = content
        guard let content else {
            location = nil
            failedReads = 0
            focus.stop()
            stopFollowingMouse()
            panel?.orderOut(nil)
            return
        }

        focus.start()
        if location == nil || location == .unknown { readCaret() }
        present()
    }

    /// Another field, so another caret — and another few chances to find it.
    private func focusMoved() {
        guard content != nil else { return }
        location = nil
        failedReads = 0
        readCaret()
        present()
    }

    /// The same field, its caret somewhere else — moved by a click, an arrow
    /// key, typing, the paste that ended the last batch, or the text scrolling
    /// under it. Scrolled out of view, the bubble goes until it scrolls back. A field that has
    /// stopped answering mid-sentence keeps the bubble where it last was, close
    /// to right, rather than sending it to the top of the screen and back with
    /// every keystroke.
    private func caretMoved() {
        guard position == .caret, content != nil, location != .secure,
              failedReads < Self.readsPerField else { return }
        let found = caretLocation()
        switch found {
        case .at, .secure, .outOfView:
            guard found != location else { return }
            location = found
            present()
        case .unknown:
            failedReads += 1
        }
    }

    private func readCaret() {
        guard failedReads < Self.readsPerField else { return }
        location = caretLocation()
        if location == .unknown { failedReads += 1 }
    }

    private func present() {
        // A caret scrolled out of view matters only to a bubble that would
        // have gone beside it.
        if location == .secure || (location == .outOfView && position == .caret) {
            stopFollowingMouse()
            panel?.orderOut(nil)
            return
        }
        let panel = self.panel ?? makePanel()
        // Handed over as a value rather than published through a model: the
        // view has to hold the new content by the time it is measured, and a
        // published change reaches it only on the next pass of the run loop.
        if let content {
            render(content)
        }
        switch (position, location) {
        case (.caret, .at(let caret)?):
            place(panel, at: caret)
        case (.caret, _), (.top, _):
            placeAtTopOfScreen(panel)
        case (.bottom, _):
            placeAtBottomOfScreen(panel)
        }
        panel.orderFrontRegardless()
        if showsStop { followMouse() } else { stopFollowingMouse() }
        updateClickThrough()
    }

    // MARK: - Clicks

    /// The stop button is the one thing here to click. Everything else lies
    /// over the text being written, and a click there is meant for it — but a
    /// window takes clicks everywhere or nowhere, so it takes them only while
    /// the pointer is over the button, and lets them through the rest of the
    /// time.
    private func updateClickThrough() {
        guard let panel else { return }
        let hovered = showsStop && CaretBubbleView.stopButtonFrame(in: panel.frame).contains(mouseLocation())
        panel.ignoresMouseEvents = !hovered
        guard hovered != isStopHovered else { return }
        isStopHovered = hovered
        if let content { render(content) }
    }

    /// Whether the pointer is over the stop button, which shows a microphone
    /// until it is.
    private(set) var isStopHovered = false

    private func render(_ content: BubbleContent) {
        hosting?.rootView = CaretBubbleView(content: content, showsStop: showsStop,
                                            isHovered: isStopHovered, onStop: onStop)
    }

    /// Pointer moves bound for other applications while the bubble lets
    /// clicks through, and for the bubble itself while it takes them.
    private func followMouse() {
        guard mouseMonitors.isEmpty else { return }
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.updateClickThrough() }
        }) {
            mouseMonitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.updateClickThrough() }
            return event
        }) {
            mouseMonitors.append(local)
        }
    }

    private func stopFollowingMouse() {
        mouseMonitors.forEach(NSEvent.removeMonitor)
        mouseMonitors.removeAll()
        // Nothing follows the pointer from here, so the next button starts as
        // a microphone rather than as whatever this one was left as.
        isStopHovered = false
    }

    /// Wide before tall: the bubble grows along the line the words are
    /// written on, and wraps only once it is this wide, so a sentence reads
    /// as a strip under the caret rather than a block over the text below it.
    private static let maxWidth: CGFloat = 800
    private static let gap: CGFloat = 6
    private static let menuBarGap: CGFloat = 8
    private static let dockGap: CGFloat = 8

    /// The size the content wants, no wider than `maxWidth` nor than the
    /// screen it is going on.
    private func fittedSize(on visible: NSRect) -> NSSize? {
        guard let hosting else { return nil }
        let width = min(Self.maxWidth, visible.width - 8)
        let fitted = hosting.sizeThatFits(in: NSSize(width: width, height: 400))
        return NSSize(width: ceil(min(fitted.width, width)), height: ceil(fitted.height))
    }

    /// Under the caret, left edges aligned, so the words read on from where
    /// they will land. Above it where the screen runs out below, and pulled in
    /// from either side rather than hanging off it.
    private func place(_ panel: NSPanel, at caret: NSRect) {
        let probe = NSPoint(x: caret.minX, y: caret.midY)
        let screen = NSScreen.screens.first { $0.frame.contains(probe) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 10_000, height: 10_000)
        guard let size = fittedSize(on: visible) else { return }

        var origin = NSPoint(x: caret.minX - 10, y: caret.minY - Self.gap - size.height)
        if origin.y < visible.minY {
            origin.y = caret.maxY + Self.gap
        }
        origin.x = min(max(origin.x, visible.minX + 4), visible.maxX - size.width - 4)

        move(panel, to: NSRect(origin: origin, size: size), anchor: .topLeft)
    }

    /// Centred at the top of the screen the user is working on, just below
    /// the menu bar: where it was asked to go, or somewhere fixed to glance at
    /// when there is no caret to put the bubble beside.
    private func placeAtTopOfScreen(_ panel: NSPanel) {
        guard let screen = screen() else { return }
        let visible = screen.visibleFrame
        guard let size = fittedSize(on: visible) else { return }
        let origin = NSPoint(x: (visible.midX - size.width / 2).rounded(),
                             y: visible.maxY - Self.menuBarGap - size.height)
        move(panel, to: NSRect(origin: origin, size: size), anchor: .top)
    }

    /// Centred at the bottom of the screen the user is working on, just above
    /// the Dock — or above the bottom edge, with the Dock hidden or beside.
    /// A wrapping preview grows upwards from there.
    private func placeAtBottomOfScreen(_ panel: NSPanel) {
        guard let screen = screen() else { return }
        let visible = screen.visibleFrame
        guard let size = fittedSize(on: visible) else { return }
        let origin = NSPoint(x: (visible.midX - size.width / 2).rounded(),
                             y: visible.minY + Self.dockGap)
        move(panel, to: NSRect(origin: origin, size: size), anchor: .bottom)
    }

    /// Glides there when the bubble is already up — following a caret, a
    /// scroll or a change of focus — and appears there when it is not, rather
    /// than flying in from wherever it was last put away. Only the position
    /// glides: a change of size is made at once, about the anchor, so the
    /// words never sit in a box still stretching to fit them. Reduce Motion
    /// gets no glide at all.
    private func move(_ panel: NSPanel, to frame: NSRect, anchor: BubbleAnchor) {
        guard animates, panel.isVisible,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            panel.setFrame(frame, display: true)
            return
        }
        var current = panel.frame
        if current.size != frame.size {
            current = anchor.rect(of: frame.size, at: anchor.point(of: current))
            // Through the animator, over no time at all, so a glide still
            // under way is replaced rather than left to finish at the old size.
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0
                panel.animator().setFrame(current, display: true)
            }
            panel.setFrame(current, display: true)
        }
        let from = anchor.point(of: current)
        let to = anchor.point(of: frame)
        guard abs(from.x - to.x) > 0.5 || abs(from.y - to.y) > 0.5 else {
            // Where it was meant to be, to the half point the centring rounds.
            panel.setFrame(frame, display: true)
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.moveDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            context.allowsImplicitAnimation = true
            panel.animator().setFrame(frame, display: true)
        }
    }

    private func makePanel() -> NSPanel {
        let hosting = NSHostingController(rootView: CaretBubbleView(content: content ?? .stop, showsStop: showsStop,
                                                                    onStop: onStop))
        // The controller sizes the panel itself, here: left to SwiftUI, it
        // resizes the window again after every change of content, from its
        // bottom-left corner and to a size measured its own way.
        hosting.sizingOptions = []
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 30),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        // Above the field, and never in its way: it takes no focus and no
        // place in the window cycle, and clicks only on the stop button.
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
        panel.contentViewController = hosting

        self.hosting = hosting
        self.panel = panel
        return panel
    }
}
