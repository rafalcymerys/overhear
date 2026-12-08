import AppKit

/// Where the caret bubble goes. `Specs/Settings.md`.
enum OverlayPosition: String, CaseIterable, Identifiable {
    /// Under the caret, where the words will land — or below the menu bar
    /// where the field will not say where its caret is.
    case caret

    /// Centred below the menu bar, whatever the field.
    case top

    /// Centred above the Dock, whatever the field.
    case bottom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .caret: return "Follow the cursor"
        case .top: return "Top of the screen"
        case .bottom: return "Bottom of the screen"
        }
    }
}

/// The point of the bubble that stays put while its size changes: the
/// top-left corner under a caret, the words reading on from where they
/// land; the middle of the top or bottom edge for a bubble centred on the
/// screen, the edge it is set against.
enum BubbleAnchor {
    case topLeft, top, bottom

    func point(of rect: NSRect) -> NSPoint {
        switch self {
        case .topLeft: return NSPoint(x: rect.minX, y: rect.maxY)
        case .top: return NSPoint(x: rect.midX, y: rect.maxY)
        case .bottom: return NSPoint(x: rect.midX, y: rect.minY)
        }
    }

    func rect(of size: NSSize, at point: NSPoint) -> NSRect {
        switch self {
        case .topLeft: return NSRect(x: point.x, y: point.y - size.height, width: size.width, height: size.height)
        case .top: return NSRect(x: point.x - size.width / 2, y: point.y - size.height,
                                 width: size.width, height: size.height)
        case .bottom: return NSRect(x: point.x - size.width / 2, y: point.y, width: size.width, height: size.height)
        }
    }
}
