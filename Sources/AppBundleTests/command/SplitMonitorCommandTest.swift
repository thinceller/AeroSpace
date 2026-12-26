@testable import AppBundle
import Common
import Foundation
import Testing

@MainActor
@Suite(.serializedGlobally)
struct SplitMonitorCommandTest {
    init() { setUpWorkspacesForTests() }

    @Test func testParse() {
        assertEquals(parseSplitMonitorCmdArgs("split-monitor horizontal")?.arg.val, .horizontal)
        let vertical = parseSplitMonitorCmdArgs("split-monitor --ratio 60 vertical")
        assertEquals(vertical?.arg.val, .vertical)
        assertEquals(vertical?.ratio, 60)
        assertEquals(parseSplitMonitorCmdArgs("split-monitor off")?.arg.val, .off)
        assertEquals(parseCommand("split-monitor").errorOrNil, "ERROR: Argument '(horizontal|vertical|off)' is mandatory")
        assertEquals(parseCommand("split-monitor --ratio 5 horizontal").errorOrNil, "--ratio must be between 10 and 90")
        assertEquals(parseCommand("split-monitor --ratio 60 off").errorOrNil, "--ratio is incompatible with 'off'")
    }

    @Test func testTargetWorkflow() async {
        TestWindow.new(id: 1, parent: Workspace.getOrCreate(byName: "a").rootTilingContainer)
        TestWindow.new(id: 2, parent: Workspace.getOrCreate(byName: "b").rootTilingContainer)
        TestWindow.new(id: 3, parent: Workspace.getOrCreate(byName: "c").rootTilingContainer)
        assertEquals(await run("workspace a"), 0)
        assertEquals(await run("workspace b"), 0)

        assertEquals(await run("split-monitor horizontal"), 0)
        assertEquals(globalUnsortedMonitorInfos.count, 2)
        assertEquals(visibleName(at: Point(x: 0, y: 0)), "b")
        assertEquals(monitor(at: Point(x: 0, y: 0)).rect.width, 960)
        let right = monitor(at: Point(x: 960, y: 0)).visibleWorkspace
        assertTrue(right.isEffectivelyEmpty)
        assertFalse(["a", "b"].contains(right.name))
        assertEquals(globalFocus.workspace.name, "b")

        assertEquals(await run("move-workspace-to-monitor right"), 0)
        assertEquals(visibleName(at: Point(x: 960, y: 0)), "b")
        assertEquals(visibleName(at: Point(x: 0, y: 0)), "a")
        assertEquals(globalFocus.workspace.name, "b")

        assertEquals(await run("workspace c"), 0)
        assertEquals(visibleName(at: Point(x: 0, y: 0)), "c")
        assertEquals(await run("move-workspace-to-monitor right"), 0)
        assertEquals(visibleName(at: Point(x: 960, y: 0)), "c")
        assertEquals(visibleName(at: Point(x: 0, y: 0)), "a")
        assertFalse(Workspace.getOrCreate(byName: "b").isVisible)
        assertEquals(Workspace.getOrCreate(byName: "b").workspaceMonitorInfo.rect.topLeftCorner, Point(x: 960, y: 0))

        assertEquals(await run("split-monitor off"), 0)
        assertEquals(globalUnsortedMonitorInfos.count, 1)
        assertTrue(Workspace.getOrCreate(byName: "c").isVisible)
        assertFalse(Workspace.getOrCreate(byName: "a").isVisible)
        assertFalse(Workspace.getOrCreate(byName: "b").isVisible)
        for name in ["a", "b", "c"] {
            assertEquals(Workspace.getOrCreate(byName: name).workspaceMonitorInfo.rect.topLeftCorner, Point(x: 0, y: 0))
        }
    }

    @Test func testOrientationChangeKeepsRatio() async {
        TestWindow.new(id: 1, parent: Workspace.getOrCreate(byName: "a").rootTilingContainer)
        TestWindow.new(id: 2, parent: Workspace.getOrCreate(byName: "b").rootTilingContainer)
        assertEquals(await run("workspace a"), 0)
        assertEquals(await run("workspace b"), 0)
        assertEquals(await run("split-monitor --ratio 70 horizontal"), 0)
        assertEquals(monitorSplits[Point(x: 0, y: 0)], MonitorSplit(orientation: .horizontal, ratio: 0.7))
        assertEquals(await run("move-workspace-to-monitor right"), 0)
        assertEquals(visibleName(at: Point(x: 0, y: 0)), "a")
        assertEquals(visibleName(at: Point(x: 1344, y: 0)), "b")

        assertEquals(await run("split-monitor vertical"), 0)
        assertEquals(monitorSplits[Point(x: 0, y: 0)], MonitorSplit(orientation: .vertical, ratio: 0.7))
        assertTrue(Workspace.getOrCreate(byName: "a").isVisible)
        assertTrue(Workspace.getOrCreate(byName: "b").isVisible)
        assertEquals(globalFocus.workspace.name, "b")
    }

    @Test func testIdenticalSplitIsNoop() async {
        assertEquals(await run("split-monitor horizontal"), 0)
        let splits = monitorSplits
        assertEquals(await run("split-monitor --fail-if-noop horizontal"), BinaryExitCode.fail.rawValue)
        assertEquals(await run("split-monitor --fail-if-noop --ratio 50 horizontal"), BinaryExitCode.fail.rawValue)
        assertEquals(monitorSplits, splits)
    }

    @Test func testOffFromFirstRegion() async {
        TestWindow.new(id: 1, parent: Workspace.getOrCreate(byName: "a").rootTilingContainer)
        TestWindow.new(id: 2, parent: Workspace.getOrCreate(byName: "b").rootTilingContainer)
        assertEquals(await run("workspace b"), 0)
        assertEquals(await run("split-monitor horizontal"), 0)
        assertEquals(await run("move-workspace-to-monitor right"), 0)
        assertEquals(await run("focus-monitor left"), 0)
        assertEquals(await run("workspace a"), 0)
        assertEquals(visibleName(at: Point(x: 0, y: 0)), "a")
        assertEquals(visibleName(at: Point(x: 960, y: 0)), "b")

        assertEquals(await run("split-monitor off"), 0)
        assertEquals(globalUnsortedMonitorInfos.count, 1)
        assertTrue(Workspace.getOrCreate(byName: "a").isVisible)
        assertEquals(globalFocus.workspace.name, "a")
        assertFalse(Workspace.getOrCreate(byName: "b").isVisible)
        assertEquals(Workspace.getOrCreate(byName: "b").workspaceMonitorInfo.rect.topLeftCorner, Point(x: 0, y: 0))
    }

    @Test func testForceAssignmentToNewRegionKeepsFocusedWorkspaceVisible() async {
        config.workspaceToMonitorForceAssignment = ["9": [.sequenceNumber(2), .sequenceNumber(1)]]
        TestWindow.new(id: 1, parent: Workspace.getOrCreate(byName: "9").rootTilingContainer)
        assertEquals(await run("workspace 9"), 0)

        assertEquals(await run("split-monitor horizontal"), 0)
        assertEquals(globalUnsortedMonitorInfos.count, 2)
        assertEquals(visibleName(at: Point(x: 960, y: 0)), "9")
        assertNotEquals(visibleName(at: Point(x: 0, y: 0)), "9")
        assertEquals(globalFocus.workspace.name, "9")
    }

    @Test func testFailIfNoop() async {
        assertEquals(await run("split-monitor --fail-if-noop off"), BinaryExitCode.fail.rawValue)
        assertEquals(await run("split-monitor off"), 0)
    }
}

@MainActor
private func run(_ raw: String) async -> Int32 {
    await parseCommand(raw).cmdOrDie.run(.defaultEnv, .emptyStdin).exitCode.rawValue
}

@MainActor
private func visibleName(at point: Point) -> String {
    monitor(at: point).visibleWorkspace.name
}

@MainActor
private func monitor(at point: Point) -> MonitorInfo {
    globalSortedMonitorInfos.first { $0.rect.topLeftCorner == point }.orDie()
}

@MainActor
private func parseSplitMonitorCmdArgs(_ raw: String) -> SplitMonitorCmdArgs? {
    guard case .cmd(.cmd(let cmd)) = parseCommand(raw) else { return nil }
    return cmd.args as? SplitMonitorCmdArgs
}
