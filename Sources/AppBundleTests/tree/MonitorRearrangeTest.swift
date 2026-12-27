@testable import AppBundle
import Common
import Foundation
import Testing

@MainActor
@Suite(.serializedGlobally)
struct MonitorRearrangeTest {
    init() { setUpWorkspacesForTests() }

    @Test func testWorkspaceOfRemovedRegionMovesToSamePhysicalMonitor() {
        unsafe testPhysicalMonitorInfos = [
            newTestMonitorInfo(name: "Main", rect: Rect(topLeftX: 0, topLeftY: 0, width: 1920, height: 1080), isMain: true),
            newTestMonitorInfo(name: "Second", rect: Rect(topLeftX: 1920, topLeftY: 0, width: 1920, height: 1080), isMain: false),
        ]
        monitorSplits[Point(x: 1920, y: 0)] = MonitorSplit(orientation: .horizontal, ratio: 0.5)
        rearrangeMonitorsAfterSplitChange()
        let region = globalSortedMonitorInfos.first { $0.rect.topLeftCorner == Point(x: 2880, y: 0) }.orDie()
        let x = Workspace.getOrCreate(byName: "x")
        assertTrue(region.bindWorkspace(x))
        assertEquals(x.workspaceMonitorInfo.rect.topLeftCorner, Point(x: 2880, y: 0))

        monitorSplits[Point(x: 1920, y: 0)] = nil
        rearrangeMonitorsAfterSplitChange()
        assertEquals(x.workspaceMonitorInfo.rect.topLeftCorner, Point(x: 1920, y: 0))
    }

    @Test func testRatioChangeKeepsVisibleWorkspace() {
        monitorSplits[Point(x: 0, y: 0)] = MonitorSplit(orientation: .horizontal, ratio: 0.5)
        rearrangeMonitorsAfterSplitChange()
        let before = globalSortedMonitorInfos[1].visibleWorkspace

        monitorSplits[Point(x: 0, y: 0)] = MonitorSplit(orientation: .horizontal, ratio: 0.6)
        rearrangeMonitorsAfterSplitChange()
        assertEquals(
            Set(Monitor.all.map { [$0.info.rect.topLeftX, $0.info.rect.topLeftY, $0.info.rect.width, $0.info.rect.height] }),
            [[0, 0, 1152, 1080], [1152, 0, 768, 1080]],
        )
        let second = globalSortedMonitorInfos[1]
        assertEquals(second.rect.topLeftX, 1152)
        assertTrue(second.visibleWorkspace === before)
        assertEquals(before.workspaceMonitorInfo.rect.topLeftX, 1152)
    }

    @Test func testSplitOfAbsentMonitorIsKeptAndIgnored() {
        monitorSplits[Point(x: 5000, y: 0)] = MonitorSplit(orientation: .horizontal, ratio: 0.5)
        rearrangeMonitorsAfterSplitChange()
        assertEquals(globalUnsortedMonitorInfos.count, 1)
        assertNotNil(monitorSplits[Point(x: 5000, y: 0)])
    }
}
