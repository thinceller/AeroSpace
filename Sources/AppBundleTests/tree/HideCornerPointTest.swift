@testable import AppBundle
import AppKit
import Testing

struct HideCornerPointTest {
    private let rect = Rect(topLeftX: 0, topLeftY: 0, width: 1920, height: 1080)

    @Test func testBottomRightCorner() {
        let p = hideCornerPoint(.bottomRightCorner, physicalVisibleRect: rect, windowSize: nil, onePixelOffset: true)
        assertEquals(p, Point(x: 1919, y: 1079))
    }

    @Test func testBottomLeftCorner() {
        let p = hideCornerPoint(.bottomLeftCorner, physicalVisibleRect: rect, windowSize: CGSize(width: 800, height: 600), onePixelOffset: true)
        assertEquals(p, Point(x: -799, y: 1079))
    }
}
