@testable import AppBundle
import Common
import Foundation
import Testing

@MainActor
@Suite(.serializedGlobally)
struct MonitorSplitTest {
    init() { setUpWorkspacesForTests() }

    @Test func testNoSplit() {
        let monitor = globalUnsortedMonitorInfos.singleOrNil().orDie()
        assertRect(monitor.rect, 0, 0, 1920, 1080)
        assertRect(monitor.visibleRect, 0, 0, 1920, 1080)
        assertEquals(monitor.name, "Test Monitor")
    }

    @Test func testHorizontalSplit() {
        monitorSplits[Point(x: 0, y: 0)] = MonitorSplit(orientation: .horizontal, ratio: 0.5)
        let monitors = globalSortedMonitorInfos
        assertEquals(monitors.count, 2)
        assertRect(monitors[0].rect, 0, 0, 960, 1080)
        assertRect(monitors[1].rect, 960, 0, 960, 1080)
        assertEquals(monitors.map(\.name), ["Test Monitor [1]", "Test Monitor [2]"])
        assertEquals(monitors.map(\.isMain), [true, false])
    }

    @Test func testVerticalSplit() {
        monitorSplits[Point(x: 0, y: 0)] = MonitorSplit(orientation: .vertical, ratio: 0.6)
        let monitors = globalSortedMonitorInfos
        assertEquals(monitors.count, 2)
        assertRect(monitors[0].rect, 0, 0, 1920, 648)
        assertRect(monitors[1].rect, 0, 648, 1920, 432)
    }

    @Test func testVerticalSplitBoundaryOnVisibleRect() {
        unsafe testPhysicalMonitorInfos = [
            newTestMonitorInfo(
                name: "Main",
                rect: Rect(topLeftX: 0, topLeftY: 0, width: 1920, height: 1080),
                visibleRect: Rect(topLeftX: 0, topLeftY: 25, width: 1920, height: 1000),
                isMain: true,
            ),
        ]
        monitorSplits[Point(x: 0, y: 0)] = MonitorSplit(orientation: .vertical, ratio: 0.5)
        let monitors = globalSortedMonitorInfos
        assertEquals(monitors.count, 2)
        assertRect(monitors[0].rect, 0, 0, 1920, 525)
        assertRect(monitors[0].visibleRect, 0, 25, 1920, 500)
        assertRect(monitors[1].rect, 0, 525, 1920, 555)
        assertRect(monitors[1].visibleRect, 0, 525, 1920, 500)
        for monitor in monitors {
            assertRect(monitor.physicalRect, 0, 0, 1920, 1080)
            assertRect(monitor.physicalVisibleRect, 0, 25, 1920, 1000)
        }
    }

    @Test func testHorizontalSplitOfMonitorAtNegativeOrigin() {
        unsafe testPhysicalMonitorInfos = [
            newTestMonitorInfo(name: "Main", rect: Rect(topLeftX: 0, topLeftY: 0, width: 1920, height: 1080), isMain: true),
            newTestMonitorInfo(name: "Second", rect: Rect(topLeftX: -1920, topLeftY: -200, width: 1920, height: 1080), isMain: false),
        ]
        monitorSplits[Point(x: -1920, y: -200)] = MonitorSplit(orientation: .horizontal, ratio: 0.5)
        let regions = globalSortedMonitorInfos.filter { $0.physicalRect.topLeftCorner == Point(x: -1920, y: -200) }
        assertEquals(regions.count, 2)
        assertRect(regions[0].rect, -1920, -200, 960, 1080)
        assertRect(regions[1].rect, -960, -200, 960, 1080)
    }

    @Test func testHorizontalSplitRoundsFractionalBoundary() {
        unsafe testPhysicalMonitorInfos = [
            newTestMonitorInfo(name: "Main", rect: Rect(topLeftX: 0, topLeftY: 0, width: 1921, height: 1080), isMain: true),
        ]
        monitorSplits[Point(x: 0, y: 0)] = MonitorSplit(orientation: .horizontal, ratio: 0.5)
        let monitors = globalSortedMonitorInfos
        assertEquals(monitors.count, 2)
        assertEquals(monitors[0].rect.width + monitors[1].rect.width, 1921)
        assertEquals(monitors[1].rect.topLeftX, monitors[0].rect.width)
        assertEquals(monitors[1].rect.topLeftX, monitors[1].rect.topLeftX.rounded())
    }

    @Test func testMonitorIdWithSecondPhysicalMonitorSplit() {
        setUpTwoPhysicalMonitors()
        monitorSplits[Point(x: 1920, y: 0)] = MonitorSplit(orientation: .horizontal, ratio: 0.5)
        let monitors = globalUnsortedMonitorInfos.sortedBy { $0.rect.minX }
        assertEquals(monitors.count, 3)
        assertEquals(monitors.map(\.monitorId_oneBased), [1, 2, 3])
    }

    @Test func testSecondaryWithMainMonitorSplit() {
        setUpTwoPhysicalMonitors()
        monitorSplits[Point(x: 0, y: 0)] = MonitorSplit(orientation: .horizontal, ratio: 0.5)
        let secondary = MonitorDescription.secondary.resolveMonitorInfo(sortedMonitors: globalSortedMonitorInfos)
        assertEquals(secondary?.rect.topLeftCorner, Point(x: 1920, y: 0))
    }

    @Test func testSecondaryWithSecondMonitorSplit() {
        setUpTwoPhysicalMonitors()
        monitorSplits[Point(x: 1920, y: 0)] = MonitorSplit(orientation: .horizontal, ratio: 0.5)
        let secondary = MonitorDescription.secondary.resolveMonitorInfo(sortedMonitors: globalSortedMonitorInfos)
        assertEquals(secondary?.rect.topLeftCorner, Point(x: 1920, y: 0))
    }

    @Test func testSecondaryWithSinglePhysicalMonitorSplit() {
        monitorSplits[Point(x: 0, y: 0)] = MonitorSplit(orientation: .horizontal, ratio: 0.5)
        assertNil(MonitorDescription.secondary.resolveMonitorInfo(sortedMonitors: globalSortedMonitorInfos))
    }
}

private func setUpTwoPhysicalMonitors() {
    unsafe testPhysicalMonitorInfos = [
        newTestMonitorInfo(name: "Main", rect: Rect(topLeftX: 0, topLeftY: 0, width: 1920, height: 1080), isMain: true),
        newTestMonitorInfo(name: "Second", rect: Rect(topLeftX: 1920, topLeftY: 0, width: 1920, height: 1080), isMain: false),
    ]
}

private func assertRect(_ rect: Rect, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, sourceLocation: SourceLocation = #_sourceLocation) {
    assertEquals(rect.topLeftX, x, sourceLocation: sourceLocation)
    assertEquals(rect.topLeftY, y, sourceLocation: sourceLocation)
    assertEquals(rect.width, width, sourceLocation: sourceLocation)
    assertEquals(rect.height, height, sourceLocation: sourceLocation)
}
