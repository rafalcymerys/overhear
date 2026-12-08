import AppKit
import ApplicationServices

/// Tells whoever is listening when keyboard focus moves — to another
/// application, to another window, or to another element inside the same one —
/// and, separately, when the caret moves inside the element that has it,
/// whether the caret moved through the text, the text was scrolled under it,
/// or the window holding it was moved.
///
/// Only while started. The caret bubble starts it when it goes up and stops it
/// when it comes down, so nothing here is watching anyone's applications
/// outside dictation.
@MainActor
protocol FocusWatching: AnyObject {
    var onChange: (() -> Void)? { get set }
    var onCaretMove: (() -> Void)? { get set }
    func start()
    func stop()
}

@MainActor
final class FocusWatcher: FocusWatching {
    var onChange: (() -> Void)?
    var onCaretMove: (() -> Void)?

    private var activation: NSObjectProtocol?
    private var observer: AXObserver?
    private var observed: AXUIElement?
    private var pending: DispatchWorkItem?
    private var pendingCaret: DispatchWorkItem?
    private var scrollMonitor: Any?
    private var scrollRead: DispatchWorkItem?
    private var scrollSettled: DispatchWorkItem?

    /// Inside an application, focus moving is announced as it happens. Across
    /// applications it is not: the one just activated has not settled on an
    /// element when the activation arrives, and asking it straight away finds
    /// whatever it had focused before. A moment later it has.
    private static let settleDelay: TimeInterval = 0.12

    /// A caret is moved by typing as much as by clicking, and a burst of
    /// keystrokes is one move as far as the bubble is concerned — and the
    /// application has laid the new text out by the time it is asked where
    /// the caret went.
    private static let caretDelay: TimeInterval = 0.05

    private static let focusNotifications = [
        kAXFocusedUIElementChangedNotification,
        kAXFocusedWindowChangedNotification,
    ]

    /// Posted by the element whose selection changed, the caret moving being a
    /// selection of nothing changing place. Registered on the application, it
    /// arrives from whichever of its elements has focus. A window moved or
    /// resized carries its caret with it, so those count as the caret moving
    /// too.
    private static let caretNotifications = [
        kAXSelectedTextChangedNotification,
        kAXWindowMovedNotification,
        kAXWindowResizedNotification,
    ]

    private static var notifications: [String] { focusNotifications + caretNotifications }

    /// No application says it scrolled, so the scroll wheel itself is
    /// watched: a scroll anywhere may have carried the caret with it. So is a
    /// drag, since most applications announce a window moved only once it is
    /// let go. Read at most this often while either goes on, so the bubble
    /// rides along with the text rather than catching up once it stops…
    private static let scrollInterval: TimeInterval = 0.03

    /// …and once more this long after the last of it, when a trackpad's
    /// momentum has spent itself and the application has drawn where it ended.
    private static let scrollSettleDelay: TimeInterval = 0.12

    func start() {
        guard activation == nil else { return }
        activation = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                guard let self else { return }
                self.observe(app?.processIdentifier)
                self.announce(after: Self.settleDelay)
            }
        }
        observe(NSWorkspace.shared.frontmostApplication?.processIdentifier)
        // Events bound for other applications, which is every scroll that
        // matters: the bubble takes none. Needs the Accessibility grant
        // Overhear already holds.
        scrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.scrollWheel, .leftMouseDragged]) { [weak self] _ in
            MainActor.assumeIsolated { self?.announceScroll() }
        }
    }

    func stop() {
        if let activation {
            NSWorkspace.shared.notificationCenter.removeObserver(activation)
        }
        activation = nil
        pending?.cancel()
        pending = nil
        pendingCaret?.cancel()
        pendingCaret = nil
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        scrollMonitor = nil
        scrollRead?.cancel()
        scrollRead = nil
        scrollSettled?.cancel()
        scrollSettled = nil
        unobserve()
    }

    /// Follow focus inside `pid`, the frontmost application. One at a time:
    /// focus inside an application in the background is not where text goes.
    private func observe(_ pid: pid_t?) {
        unobserve()
        guard let pid, pid != ProcessInfo.processInfo.processIdentifier else { return }

        var created: AXObserver?
        let callback: AXObserverCallback = { _, _, notification, refcon in
            guard let refcon else { return }
            let watcher = Unmanaged<FocusWatcher>.fromOpaque(refcon).takeUnretainedValue()
            // Spelled out rather than read from `focusNotifications`: this is a
            // C function, and the list is isolated to the main actor.
            let name = notification as String
            let caretMoved = name != kAXFocusedUIElementChangedNotification
                && name != kAXFocusedWindowChangedNotification
            // Delivered on the main run loop, which is where the source is
            // added below.
            MainActor.assumeIsolated {
                if caretMoved {
                    watcher.announceCaretMove()
                } else {
                    watcher.announce(after: 0)
                }
            }
        }
        guard AXObserverCreate(pid, callback, &created) == .success, let created else { return }

        let application = AXUIElementCreateApplication(pid)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        for name in Self.notifications {
            AXObserverAddNotification(created, application, name as CFString, refcon)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .defaultMode)

        observer = created
        observed = application
    }

    private func unobserve() {
        guard let observer, let observed else { return }
        for name in Self.notifications {
            AXObserverRemoveNotification(observer, observed, name as CFString)
        }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        self.observer = nil
        self.observed = nil
    }

    /// Coalesced: a click into another window announces the window and the
    /// element in it, and one read of the caret answers both.
    private func announce(after delay: TimeInterval) {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.onChange?() }
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// Coalesced on its own, so a keystroke never swallows a focus change
    /// that arrived with it.
    private func announceCaretMove() {
        pendingCaret?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.onCaretMove?() }
        }
        pendingCaret = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.caretDelay, execute: work)
    }

    /// Throttled rather than coalesced like a keystroke: a scroll or a drag is
    /// followed while it happens, then read once more after it settles.
    private func announceScroll() {
        if scrollRead == nil {
            let work = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    self?.scrollRead = nil
                    self?.onCaretMove?()
                }
            }
            scrollRead = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.scrollInterval, execute: work)
        }

        scrollSettled?.cancel()
        let settled = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.onCaretMove?() }
        }
        scrollSettled = settled
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.scrollSettleDelay, execute: settled)
    }
}
