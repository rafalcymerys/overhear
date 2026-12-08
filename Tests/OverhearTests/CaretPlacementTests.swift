import CoreGraphics
import XCTest
@testable import Overhear

/// Whether a caret a field reports is believed, in the Accessibility API's
/// top-left coordinates.
@MainActor
final class CaretPlacementTests: XCTestCase {
    private let field = CGRect(x: 40, y: 120, width: 350, height: 16)

    func testKeepsACaretInsideItsField() {
        let caret = CGRect(x: 60, y: 120, width: 0, height: 16)
        XCTAssertEqual(FocusedField.placeInField(caret, field: field), caret)
    }

    func testKeepsACaretWhenTheFieldIsUnknown() {
        let caret = CGRect(x: 0, y: 0, width: 0, height: 16)
        XCTAssertEqual(FocusedField.placeInField(caret, field: nil), caret)
    }

    /// Some single-line fields count their line from the wrong edge and
    /// report a caret one line above themselves.
    func testMovesACaretOneLineOffOntoTheField() {
        let caret = CGRect(x: 60, y: 104, width: 0, height: 16)
        let placed = FocusedField.placeInField(caret, field: field)
        XCTAssertEqual(placed?.minX, 60)
        XCTAssertEqual(placed?.midY, field.midY)
    }

    /// Chromium's answer for an empty field: a rectangle of nothing in the
    /// corner of the screen.
    func testTurnsDownACaretFarFromItsField() {
        XCTAssertNil(FocusedField.placeInField(CGRect(x: 0, y: 982, width: 0, height: 16), field: field))
        XCTAssertNil(FocusedField.placeInField(CGRect(x: 60, y: 400, width: 0, height: 16), field: field))
    }

    func testTurnsDownACaretBesideItsField() {
        XCTAssertNil(FocusedField.placeInField(CGRect(x: 500, y: 104, width: 0, height: 16), field: field))
    }
}
