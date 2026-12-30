@testable import AppBundle
import Common
import Foundation
import Testing

@MainActor
@Suite(.serializedGlobally)
struct ResizeMonitorCommandTest {
    init() { setUpWorkspacesForTests() }

    @Test func testParse() {
        assertEquals(parseResizeMonitorCmdArgs("resize-monitor +50")?.units.val, .add(50))
        assertEquals(parseResizeMonitorCmdArgs("resize-monitor -50")?.units.val, .subtract(50))
        assertEquals(parseResizeMonitorCmdArgs("resize-monitor --fail-if-noop 800")?.units.val, .set(800))
        assertEquals(parseCommand("resize-monitor").errorOrNil, "ERROR: Argument '[+|-]<number>' is mandatory")
        assertEquals(parseCommand("resize-monitor foo").errorOrNil, "ERROR: <number> argument must be a number")
    }

    @Test func testFailsWhenNotSplit() async {
        assertEquals(await run("resize-monitor +50"), BinaryExitCode.fail.rawValue)
        assertTrue(monitorSplits.isEmpty)
    }

    @Test func testResizeFocusedRegion() async {
        TestWindow.new(id: 1, parent: Workspace.getOrCreate(byName: "a").rootTilingContainer)
        TestWindow.new(id: 2, parent: Workspace.getOrCreate(byName: "b").rootTilingContainer)
        assertEquals(await run("workspace a"), 0)
        assertEquals(await run("workspace b"), 0)
        assertEquals(await run("split-monitor horizontal"), 0)
        assertEquals(await run("move-workspace-to-monitor right"), 0)
        assertEquals(globalFocus.workspace.name, "b")

        assertEquals(await run("resize-monitor +50"), 0)
        assertEquals(regionWidths(), [910, 1010])
        assertEquals(visibleNames(), ["a", "b"])
        assertEquals(globalFocus.workspace.name, "b")

        assertEquals(await run("focus-monitor left"), 0)
        assertEquals(await run("resize-monitor +50"), 0)
        assertEquals(regionWidths(), [960, 960])
        assertEquals(await run("resize-monitor -60"), 0)
        assertEquals(regionWidths(), [900, 1020])
        assertEquals(await run("resize-monitor 1200"), 0)
        assertEquals(regionWidths(), [1200, 720])
        assertEquals(visibleNames(), ["a", "b"])
        assertEquals(globalFocus.workspace.name, "a")
    }

    @Test func testVerticalSplitResizesHeight() async {
        assertEquals(await run("split-monitor vertical"), 0)
        assertEquals(await run("resize-monitor +60"), 0)
        assertEquals(globalSortedMonitorInfos.map(\.rect.height), [600, 480])
    }

    @Test func testSizeIsLimited() async {
        assertEquals(await run("split-monitor horizontal"), 0)
        assertEquals(await run("resize-monitor +5000"), 0)
        assertEquals(regionWidths(), [1728, 192])
        assertEquals(await run("resize-monitor --fail-if-noop +50"), BinaryExitCode.fail.rawValue)
        assertEquals(await run("resize-monitor +50"), 0)
        assertEquals(await run("resize-monitor -5000"), 0)
        assertEquals(regionWidths(), [192, 1728])
    }

    @Test func testResizesOnlyTheFocusedDisplay() async {
        unsafe testPhysicalMonitorInfos = [
            newTestMonitorInfo(name: "Main", rect: Rect(topLeftX: 0, topLeftY: 0, width: 1920, height: 1080), isMain: true),
            newTestMonitorInfo(name: "Other", rect: Rect(topLeftX: 1920, topLeftY: 0, width: 1920, height: 1080), isMain: false),
        ]
        rearrangeMonitorsAfterSplitChange()
        assertEquals(await run("split-monitor horizontal"), 0)
        assertEquals(await run("focus-monitor 3"), 0)
        assertEquals(await run("split-monitor horizontal"), 0)
        assertEquals(await run("resize-monitor +100"), 0)
        assertEquals(regionWidths(), [960, 960, 1060, 860])
    }
}

@MainActor
private func run(_ raw: String) async -> Int32 {
    await parseCommand(raw).cmdOrDie.run(.defaultEnv, .emptyStdin).exitCode.rawValue
}

@MainActor
private func regionWidths() -> [CGFloat] { globalSortedMonitorInfos.map(\.rect.width) }

@MainActor
private func visibleNames() -> [String] { globalSortedMonitorInfos.map(\.visibleWorkspace.name) }

@MainActor
private func parseResizeMonitorCmdArgs(_ raw: String) -> ResizeMonitorCmdArgs? {
    guard case .cmd(.cmd(let cmd)) = parseCommand(raw) else { return nil }
    return cmd.args as? ResizeMonitorCmdArgs
}
