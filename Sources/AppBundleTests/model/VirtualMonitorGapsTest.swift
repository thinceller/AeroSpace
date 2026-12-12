@testable import AppBundle
import Common
import Foundation
import Testing

@MainActor
@Suite(.serializedGlobally)
struct VirtualMonitorGapsTest {
    init() { setUpWorkspacesForTests() }

    @Test func testHorizontalSplitUsesInnerGapAtBoundary() {
        config.gaps = Gaps(inner: .init(vertical: 10, horizontal: 10), outer: .zero)
        splitMonitor(.horizontal, 0.5)
        let monitors = globalSortedMonitorInfos
        assertRect(monitors[0].visibleRectPaddedByOuterGaps, 0, 0, 955, 1080)
        assertRect(monitors[1].visibleRectPaddedByOuterGaps, 965, 0, 955, 1080)
    }

    @Test func testHorizontalSplitKeepsOuterGapsOnDisplayEdges() {
        config.gaps = Gaps(inner: .init(vertical: 10, horizontal: 10), outer: .init(left: 8, bottom: 8, top: 8, right: 8))
        splitMonitor(.horizontal, 0.5)
        let monitors = globalSortedMonitorInfos
        assertRect(monitors[0].visibleRectPaddedByOuterGaps, 8, 8, 947, 1064)
        assertRect(monitors[1].visibleRectPaddedByOuterGaps, 965, 8, 947, 1064)
    }

    @Test func testVerticalSplitUsesInnerGapAtBoundary() {
        config.gaps = Gaps(inner: .init(vertical: 10, horizontal: 0), outer: .zero)
        splitMonitor(.vertical, 0.5)
        let monitors = globalSortedMonitorInfos
        assertRect(monitors[0].visibleRectPaddedByOuterGaps, 0, 0, 1920, 535)
        assertRect(monitors[1].visibleRectPaddedByOuterGaps, 0, 545, 1920, 535)
    }

    @Test func testNoSplitUsesOuterGaps() {
        config.gaps = Gaps(inner: .init(vertical: 10, horizontal: 10), outer: .init(left: 8, bottom: 8, top: 8, right: 8))
        let monitor = globalUnsortedMonitorInfos.singleOrNil().orDie()
        assertRect(monitor.visibleRectPaddedByOuterGaps, 8, 8, 1904, 1064)
    }

    @Test func testOddInnerGapIsHalvedExactly() {
        config.gaps = Gaps(inner: .init(vertical: 0, horizontal: 5), outer: .zero)
        splitMonitor(.horizontal, 0.5)
        let monitors = globalSortedMonitorInfos
        assertEquals(monitors[0].visibleRectPaddedByOuterGaps.width, 957.5)
        assertEquals(monitors[1].visibleRectPaddedByOuterGaps.topLeftX, 962.5)
    }
}

@MainActor
private func splitMonitor(_ orientation: MonitorSplitOrientation, _ ratio: CGFloat) {
    monitorSplits[Point(x: 0, y: 0)] = MonitorSplit(orientation: orientation, ratio: ratio)
    rearrangeMonitorsAfterSplitChange()
}

private func assertRect(_ rect: Rect, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, sourceLocation: SourceLocation = #_sourceLocation) {
    assertEquals(rect.topLeftX, x, sourceLocation: sourceLocation)
    assertEquals(rect.topLeftY, y, sourceLocation: sourceLocation)
    assertEquals(rect.width, width, sourceLocation: sourceLocation)
    assertEquals(rect.height, height, sourceLocation: sourceLocation)
}
