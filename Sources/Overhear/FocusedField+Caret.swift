import AppKit
import ApplicationServices

/// Where the caret is on screen — what the caret bubble is placed by, as
/// against `caretContext()`, which is what the insertion rules read.
extension FocusedField {
    /// Where the caret is on screen, in AppKit's coordinates — bottom-left
    /// origin, the space an `NSWindow` frame is given in.
    ///
    /// `.unknown` whenever the answer cannot be trusted, and that is often: a
    /// field that draws its own text, and a good share of web views, which
    /// answer with an empty rectangle or one in the corner of the screen.
    /// `.secure` for a password field, kept apart from `.unknown` because a
    /// preview of it would put on screen what the field itself hides.
    static func caretLocation() -> CaretLocation {
        let first = readCaretLocation()
        guard first == .unknown else { return first }
        // The same Chromium switch `caretContext` throws. The read that follows
        // may still come back empty, since the tree is built after the switch
        // rather than during; the next one asks a window that answers.
        guard turnOnAccessibility() else { return .unknown }
        return readCaretLocation()
    }

    private static func readCaretLocation() -> CaretLocation {
        guard let element = focusedElement() else { return .unknown }
        guard !isSecure(element) else { return .secure }

        let field = frame(of: element)
        let fromRange = selectedRange(of: element).flatMap { caretByRange(in: element, selection: $0) }
        let fromMarkers = fromRange == nil ? caretByTextMarkers(in: element) : nil
        guard let caret = fromRange ?? fromMarkers else { return .unknown }

        guard let placed = placeInField(caret, field: field) else { return .unknown }

        // A field taller than the view it scrolls in still answers for a
        // caret scrolled out of that view, somewhere off the edge of what the
        // user can see.
        if let viewport = viewport(of: element),
           !viewport.insetBy(dx: -2, dy: -2).contains(CGPoint(x: placed.minX, y: placed.midY)) {
            return .outOfView
        }
        return appKitRect(fromAccessibility: placed).map(CaretLocation.at) ?? .unknown
    }

    /// The part of the field that is on screen: the frame of the nearest scroll
    /// area or web view holding it — a web view's frame is its viewport — or
    /// nil for a field that scrolls in nothing but its window.
    private static func viewport(of element: AXUIElement) -> CGRect? {
        var current = element
        for _ in 0..<12 {
            guard let parent = copy(kAXParentAttribute, from: current),
                  CFGetTypeID(parent) == AXUIElementGetTypeID() else { return nil }
            // swiftlint:disable:next force_cast
            current = parent as! AXUIElement
            switch copy(kAXRoleAttribute, from: current) as? String {
            case kAXScrollAreaRole, "AXWebArea": return frame(of: current)
            case kAXWindowRole, kAXApplicationRole: return nil
            default: continue
            }
        }
        return nil
    }

    /// A rectangle outside the field it is meant to be in is the field
    /// answering with something other than its caret — except for one a line
    /// off, which some single-line fields report with their line counted from
    /// the wrong edge. That one is moved onto the field.
    static func placeInField(_ caret: CGRect, field: CGRect?) -> CGRect? {
        guard let field else { return caret }
        let tolerant = field.insetBy(dx: -2, dy: -2)
        if tolerant.contains(CGPoint(x: caret.minX, y: caret.midY)) { return caret }
        guard caret.minX >= tolerant.minX, caret.minX <= tolerant.maxX,
              caret.maxY >= field.minY - caret.height, caret.minY <= field.maxY + caret.height else { return nil }
        let height = min(caret.height, field.height)
        return CGRect(x: caret.minX, y: field.midY - height / 2, width: 0, height: height)
    }

    /// The caret measured by character index. Where the insertion lands is
    /// the far end of a selection, which the paste replaces. An empty range
    /// there is the caret itself — but some fields only measure characters,
    /// Chromium among them, and answer an empty range with a rectangle of no
    /// height, so the character before it stands in.
    private static func caretByRange(in element: AXUIElement, selection: CFRange) -> CGRect? {
        let end = selection.location + selection.length
        if let caret = bounds(of: element, in: CFRange(location: end, length: 0)), caret.height > 0 {
            return caret
        }
        guard end > 0, let previous = bounds(of: element, in: CFRange(location: end - 1, length: 1)),
              previous.height > 0 else { return nil }
        return CGRect(x: previous.maxX, y: previous.minY, width: 0, height: previous.height)
    }

    /// The caret measured by text marker — the WebKit way of naming a place in
    /// text, which Chromium answers too, and sometimes where it will not
    /// answer by index. The selection itself first; then the character before
    /// its end; then the line it is on, which still has a height in an empty
    /// field.
    private static func caretByTextMarkers(in element: AXUIElement) -> CGRect? {
        guard let selection = copy("AXSelectedTextMarkerRange", from: element) else { return nil }
        // A collapsed selection is answered with the box of the line it is
        // on, whose left edge is the caret in an empty field. A real selection
        // is replaced by the paste, which lands where it ends.
        let whole = markerBounds(of: element, for: selection)
        if let whole, whole.height > 0 {
            let collapsed = (selectedRange(of: element)?.length ?? 0) == 0
            return CGRect(x: collapsed ? whole.minX : whole.maxX, y: whole.minY, width: 0, height: whole.height)
        }

        guard let end = parameterized("AXEndTextMarkerForTextMarkerRange", of: element, with: selection) else { return nil }
        if let previous = parameterized("AXPreviousTextMarkerForTextMarker", of: element, with: end),
           let range = parameterized("AXTextMarkerRangeForUnorderedTextMarkers", of: element,
                                     with: [previous, end] as CFArray) {
            let character = markerBounds(of: element, for: range)
            if let character, character.height > 0 {
                return CGRect(x: character.maxX, y: character.minY, width: 0, height: character.height)
            }
        }
        if let line = parameterized("AXLineTextMarkerRangeForTextMarker", of: element, with: end) {
            let lineBounds = markerBounds(of: element, for: line)
            if let lineBounds, lineBounds.height > 0 {
                return CGRect(x: lineBounds.minX, y: lineBounds.minY, width: 0, height: lineBounds.height)
            }
        }
        return nil
    }

    private static func markerBounds(of element: AXUIElement, for range: CFTypeRef) -> CGRect? {
        guard let value = parameterized("AXBoundsForTextMarkerRange", of: element, with: range),
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        // swiftlint:disable:next force_cast
        guard AXValueGetValue(value as! AXValue, .cgRect, &rect), !rect.isNull else { return nil }
        return rect
    }

    private static func parameterized(_ attribute: String, of element: AXUIElement, with parameter: CFTypeRef) -> CFTypeRef? {
        var value: CFTypeRef?
        let result = AXUIElementCopyParameterizedAttributeValue(element, attribute as CFString, parameter, &value)
        return result == .success ? value : nil
    }

    private static func bounds(of element: AXUIElement, in range: CFRange) -> CGRect? {
        var range = range
        guard let requested = AXValueCreate(.cfRange, &range) else { return nil }

        var value: CFTypeRef?
        let result = AXUIElementCopyParameterizedAttributeValue(
            element,
            kAXBoundsForRangeParameterizedAttribute as CFString,
            requested,
            &value
        )
        guard result == .success, let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }

        var rect = CGRect.zero
        // swiftlint:disable:next force_cast
        guard AXValueGetValue(value as! AXValue, .cgRect, &rect) else { return nil }
        return rect.isNull || rect == .zero ? nil : rect
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        guard let position = copy(kAXPositionAttribute, from: element),
              let size = copy(kAXSizeAttribute, from: element),
              CFGetTypeID(position) == AXValueGetTypeID(),
              CFGetTypeID(size) == AXValueGetTypeID() else { return nil }

        var origin = CGPoint.zero
        var extent = CGSize.zero
        // swiftlint:disable force_cast
        guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(size as! AXValue, .cgSize, &extent) else { return nil }
        // swiftlint:enable force_cast
        guard extent.width > 0, extent.height > 0 else { return nil }
        return CGRect(origin: origin, size: extent)
    }

    /// Accessibility measures from the top-left of the primary display, AppKit
    /// from its bottom-left. A rectangle on no display at all is not a caret.
    private static func appKitRect(fromAccessibility rect: CGRect) -> NSRect? {
        guard let primary = NSScreen.screens.first else { return nil }
        let flipped = NSRect(
            x: rect.minX,
            y: primary.frame.maxY - rect.maxY,
            width: rect.width,
            height: rect.height
        )
        let probe = NSPoint(x: flipped.minX, y: flipped.midY)
        guard NSScreen.screens.contains(where: { $0.frame.contains(probe) }) else { return nil }
        return flipped
    }
}

/// What `FocusedField.caretLocation()` found.
enum CaretLocation: Equatable {
    /// The caret, in AppKit's coordinates.
    case at(NSRect)
    /// The field would not say, or said something that cannot be trusted.
    case unknown
    /// A password field: whatever is said into it stays off the screen.
    case secure
    /// The field answered, and its caret is scrolled out of view.
    case outOfView
}
