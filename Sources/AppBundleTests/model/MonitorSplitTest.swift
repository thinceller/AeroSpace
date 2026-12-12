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
        assertRect(monitor.rect, monitor.physicalRect.topLeftX, monitor.physicalRect.topLeftY, monitor.physicalRect.width, monitor.physicalRect.height)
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
