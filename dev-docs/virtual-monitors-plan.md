# Virtual monitors: implementation plan

Goal: let one physical display show two workspaces side by side (or stacked), each region behaving as an ordinary monitor.
Upstream requests: nikitabobko/AeroSpace#465, discussion #1893.

Status: Tasks 0-5 are implemented on `feat/virtual-monitors` (442 unit tests pass). Task 6, manual verification on a real display, is still open. Two points changed during implementation and review, and the text below reflects them: splits of absent displays are kept instead of pruned (Task 3), and empty workspaces do not remember their region (Target workflow, step 5).

## Target workflow

Virtual monitors follow AeroSpace's existing multi-monitor model (`docs/guide.adoc`, "Multiple monitors"): every workspace is assigned to one monitor, and `workspace X` shows X on the monitor it is assigned to.

1. The display shows workspace A. `workspace B` switches it to B.
2. `split-monitor horizontal` splits the display. Every workspace of the display stays assigned to the left region, which keeps showing B. The right region shows an empty workspace.
3. `move-workspace-to-monitor right` moves B to the right region. The left region falls back to its previous workspace, A. Result: A left, B right, focus on B.
4. `workspace C` shows C in the left region, where it is assigned. `move-workspace-to-monitor right` moves it to the right region, and the left region falls back to A. Result: A left, C right.
5. From then on `workspace B` and `workspace C` show those workspaces in the right region, because that is where they are assigned. This holds for workspaces that contain windows or are listed in `persistent-workspaces`: AeroSpace garbage-collects an empty invisible workspace, which then forgets its region.
6. `split-monitor off` merges the regions. All workspaces are assigned to the single monitor again and the focused workspace is the visible one.

## Decisions

- **Split shape:** two regions per physical monitor, `horizontal` (left | right) or `vertical` (top / bottom), with a ratio. No N-way or nested splits.
- **Placement on split:** the visible workspace stays in the first region (left or top). The second region shows an empty workspace.
- **Virtual monitors are ordinary monitors.** Sequence numbers, `main`, name patterns, `focus-monitor`, `move-*-to-monitor`, per-monitor gaps and `workspace-to-monitor-force-assignment` all address virtual monitors. `workspace` and `summon-workspace` are unchanged. This keeps the diff against upstream small.
- **One exception, `secondary`:** it keeps meaning "the non-main physical display when exactly two displays are connected", so an existing `workspace-to-monitor-force-assignment` to `secondary` survives a split of the main display.
- **State:** split state is runtime-only and is lost on restart.
- **Out of scope:** persistence, macOS native fullscreen inside a region (it still covers the physical display), relative ratio adjustment, upstreaming.

## Future work (not in this plan)

Config-defined splits applied at startup, for a single ultrawide display that is always split (for example Slack on the left region and a browser on the right). `monitorSplits` from Task 1 is the state such a config option would seed.

## Global constraints

- Work on branch `feat/virtual-monitors`. Keep the diff confined to the files each task lists.
- Use the toolchain in `.swift-version` (install via `swiftly`, see `dev-docs/development.md`).
- Build with `./build-debug.sh`, test with `./swift-test.sh`. Both must pass after every task.
- Run `./format.sh` and `./lint.sh` before finishing a task. `lint.sh` runs periphery in `--strict` mode, which may reject a symbol that only a later task uses. If it does, move that symbol's introduction into the task that first uses it.
- After changing any `docs/aerospace-*.adoc`, run `./generate.sh --ignore-xcodeproj` and commit the regenerated `*Generated.swift` files.
- Terms: a **physical monitor** is one `NSScreen`. A **virtual monitor** is a `MonitorInfo` as the rest of the code sees it. An unsplit physical monitor yields one virtual monitor equal to itself. A split one yields two.
- Monitors are identified by `rect.topLeftCorner` throughout the code base. The first region of a split shares the physical monitor's top-left corner, so it keeps the existing `Monitor` tree node. Do not change this identity scheme.
- `Rect` is not `Equatable`. Tests compare `topLeftX`, `topLeftY`, `width`, `height` field by field.
- Follow the existing code style: no new comments unless they explain a non-obvious constraint.

## Task 0: Toolchain and baseline

**Goal.** Make the unmodified branch build and pass tests locally, so later failures are attributable to the change.

**Files.** None.

**Steps.** Install `swiftly` and the toolchain named in `.swift-version` (`dev-docs/development.md`, section 1). The machine currently has Swift 6.3.3 while `.swift-version` asks for 6.4.3.

**Verification.** On `feat/virtual-monitors` with no source changes, `./build-debug.sh` and `./swift-test.sh` both succeed.

## Task 1: Physical/virtual monitor seam

**Goal.** Make `globalUnsortedMonitorInfos` return virtual monitors derived from physical monitors plus split state, and make monitors injectable in unit tests.

**Files.**
- Modify `Sources/AppBundle/model/MonitorInfo.swift`
- Create `Sources/AppBundle/model/MonitorSplit.swift`
- Modify `Sources/AppBundle/util/withYAxisFlipped.swift`: `mainMonitorInfo.height` → `physicalMainMonitorInfo.height` (two places).
- Modify `Sources/AppBundle/ui/VolumeView.swift`, `Sources/AppBundle/ui/SecureInputView.swift`: `mainMonitorInfo` → `physicalMainMonitorInfo`.
- Modify `Sources/AppBundle/tree/MacApp.swift` (`nativeFocus`): `globalUnsortedMonitorInfos.count == 1` → `physicalUnsortedMonitorInfos.count == 1`.
- Modify `Sources/AppBundle/model/MonitorDescriptionEx.swift` (`secondary`, see Behaviour).
- Modify `Sources/AppBundleTests/testUtil.swift`
- Create `Sources/AppBundleTests/model/MonitorSplitTest.swift`

**Produces.**

```swift
// MonitorSplit.swift
enum MonitorSplitOrientation: String, Sendable { case horizontal, vertical }

struct MonitorSplit: Equatable, Sendable {
    let orientation: MonitorSplitOrientation
    /// Share of the first region (left or top), 0.1 ... 0.9
    let ratio: CGFloat
}

/// Keyed by the physical monitor's rect.topLeftCorner
@MainActor var monitorSplits: [Point: MonitorSplit] = [:]

// MonitorInfo.swift
protocol MonitorInfo: AeroAny {
    // existing members stay
    /// rect of the physical monitor this monitor belongs to. Equals rect when not split
    var physicalRect: Rect { get }
    /// visibleRect of the physical monitor this monitor belongs to. Equals visibleRect when not split
    var physicalVisibleRect: Rect { get }
}

var physicalMainMonitorInfo: MonitorInfo        // non-isolated. Body of today's mainMonitorInfo
var physicalUnsortedMonitorInfos: [MonitorInfo] // non-isolated. Body of today's globalUnsortedMonitorInfos
@MainActor var mainMonitorInfo: MonitorInfo             // first region of physicalMainMonitorInfo
@MainActor var globalUnsortedMonitorInfos: [MonitorInfo] // physical monitors expanded by monitorSplits
@MainActor var globalSortedMonitorInfos: [MonitorInfo]   // unchanged sort: [\.rect.minX, \.rect.minY]

/// Test-only source of physical monitors. Used instead of NSScreen when isUnitTest
nonisolated(unsafe) var testPhysicalMonitorInfos: [MonitorInfo]
func newTestMonitorInfo(name: String, rect: Rect, isMain: Bool) -> MonitorInfo // visibleRect == rect
```

**Isolation.**
- The `physical*` accessors stay non-isolated because `withYAxisFlipped.swift` and `mouseLocation` (`Sources/AppBundle/mouse/mouse.swift`) call them from non-isolated code. For that reason `testPhysicalMonitorInfos` is `nonisolated(unsafe)`, read with `unsafe` as `Sources/AppBundle/util/appBundleUtil.swift` does for `_terminationHandler`.
- The virtual accessors become `@MainActor` because they read `monitorSplits`. Known non-annotated users are `monitorApproximation` (`appBundleUtil.swift`), `monitorId_oneBased` (`MonitorInfoEx.swift`) and `findRelativeMonitor` (`FocusMonitorCommand.swift`); mark them `@MainActor`. Their callers are already on the main actor. Fix any further compile error the same way.

**Behaviour.**
- Add `physicalRect` and `physicalVisibleRect` to `MonitorInfoImpl` and `LazyMonitorInfo`. For a physical monitor they equal `rect` and `visibleRect`.
- In tests, `physicalUnsortedMonitorInfos` returns `testPhysicalMonitorInfos` and `physicalMainMonitorInfo` returns its element with `isMain == true`.
- For a physical monitor `P` with split `S`, compute the boundary on the visible rect:
  `horizontal`: `x = P.visibleRect.minX + P.visibleRect.width * S.ratio`; `vertical`: `y = P.visibleRect.minY + P.visibleRect.height * S.ratio`.
  Round the boundary to a whole point, then cut both `P.rect` and `P.visibleRect` at that coordinate.
- First region: `name = "\(P.name) [1]"`, `isMain = P.isMain`. Second region: `name = "\(P.name) [2]"`, `isMain = false`.
- Both regions keep `P.monitorAppKitNsScreenScreensId` and set `physicalRect = P.rect`, `physicalVisibleRect = P.visibleRect`.
- Splits whose key matches no physical monitor are ignored here (Task 3 prunes them).
- `MonitorDescription.secondary` resolves to: when `physicalUnsortedMonitorInfos.count == 2`, the first monitor in `sortedMonitors` whose `physicalRect.topLeftCorner != physicalMainMonitorInfo.rect.topLeftCorner`; otherwise nil.
- `setUpWorkspacesForTests()` resets `monitorSplits = [:]` and `testPhysicalMonitorInfos` to the single 1920x1080 test monitor, then calls `gcMonitors()`, before it touches workspaces.

**Verification.** `./swift-test.sh` passes, including new tests in `MonitorSplitTest`:
- no split: one virtual monitor whose rect fields equal its `physicalRect` fields, name unchanged;
- `horizontal` ratio 0.5 on 1920x1080: rects `(0,0,960,1080)` and `(960,0,960,1080)`, names `Test Monitor [1]` / `Test Monitor [2]`, only the first `isMain`;
- `vertical` ratio 0.6: rects `(0,0,1920,648)` and `(0,648,1920,432)`;
- two physical monitors, only the second split: three virtual monitors, `monitorId_oneBased` is 1, 2, 3 in left-to-right order;
- two physical monitors `(0,0,1920,1080)` main and `(1920,0,1920,1080)`: with the main one split, `secondary` resolves to the monitor at `(1920,0)`; with the second one split instead, it resolves to the region at `(1920,0)`; with a single physical monitor split, it resolves to nil.

## Task 2: Hide windows at the physical display edge

**Goal.** Keep window hiding on physical geometry, so windows of hidden workspaces are parked at the edge of the display and not at the boundary between regions.

**Consumes.** `physicalUnsortedMonitorInfos`, `MonitorInfo.physicalRect`, `MonitorInfo.physicalVisibleRect` from Task 1.

**Files.**
- Modify `Sources/AppBundle/layout/refresh.swift` (`layoutWorkspaces`): compute `monitorToOptimalHideCorner` from `physicalUnsortedMonitorInfos`, keyed by physical `rect.topLeftCorner`; look it up with `monitorInfo.physicalRect.topLeftCorner`. The loop that lays out `monitor.visibleWorkspace` keeps iterating `globalUnsortedMonitorInfos`.
- Modify `Sources/AppBundle/tree/MacWindow.swift` (`hideInCorner`): take the corner from `nodeMonitorInfo.physicalVisibleRect` instead of `nodeMonitorInfo.visibleRect`. Move the point computation into a pure function so it can be tested:

```swift
func hideCornerPoint(_ corner: OptimalHideCorner, physicalVisibleRect: Rect, windowSize: CGSize?, onePixelOffset: Bool) -> Point
```

  It returns exactly what the current `switch corner` computes (`bottomLeftCorner` falls back to the `bottomRightCorner` formula when `windowSize` is nil).
- Create `Sources/AppBundleTests/tree/HideCornerPointTest.swift`.

**Verification.** `./swift-test.sh` passes, including:
- `hideCornerPoint(.bottomRightCorner, physicalVisibleRect: (0,0,1920,1080), windowSize: nil, onePixelOffset: true)` equals `(1919, 1079)`;
- `hideCornerPoint(.bottomLeftCorner, physicalVisibleRect: (0,0,1920,1080), windowSize: 800x600, onePixelOffset: true)` equals `(-799, 1079)`.

The unit tests cover only the arithmetic. That hidden windows stay invisible is checked on a real display in Task 6 (items 1, 5 and 9).

## Task 3: Rebinding workspaces when a region disappears

**Goal.** When a split is removed, workspaces of the removed region move to the surviving region of the same physical monitor, not to the main monitor.

**Consumes.** `monitorSplits`, `physicalUnsortedMonitorInfos`, `MonitorInfo.physicalRect` from Task 1.

**Files.**
- Modify `Sources/AppBundle/tree/Monitor.swift` (`rearrangeMonitors`).
- Create `Sources/AppBundleTests/tree/MonitorRearrangeTest.swift`.

**Produces.**

```swift
/// Forces monitor tree nodes to match globalUnsortedMonitorInfos. Call after mutating monitorSplits
@MainActor func rearrangeMonitorsAfterSplitChange()
```

It calls the existing private `rearrangeMonitors()`. It is needed because `gcMonitors()` only reacts to a changed monitor count, and a ratio change keeps the count.

**Behaviour.**
- Do not prune `monitorSplits` when a display is missing. `NSScreen.screens` can be transiently incomplete (wake from sleep, dock reconnect), and pruning would delete the user's split for good. A split whose key matches no physical monitor is ignored by `globalUnsortedMonitorInfos` and applies again once a display is at that position.
- In the `while monitors.count > monitorInfos.count` loop, pick the destination for a removed `monitor` as: the `Monitor` in `pointToMonitor.values` whose `info.physicalRect.topLeftCorner == monitor.info.physicalRect.topLeftCorner`, falling back to `mainMonitor`. `monitor.info` still holds the pre-change info at that point.

Known limitation, to document in Task 5: splits are keyed by position, and `(0,0)` is always the main display. If the main display changes (lid closed, "Use as main display"), a split of the old main display applies to the new one.

**Verification.** `./swift-test.sh` passes, including:
- two physical monitors `(0,0,1920,1080)` main and `(1920,0,1920,1080)`; split the second horizontally; bind workspace `x` to the region at `(2880,0)`; remove the split and call `rearrangeMonitorsAfterSplitChange()`; `x.workspaceMonitorInfo.rect.topLeftCorner` is `(1920,0)`;
- single 1920x1080 monitor split horizontally at 0.5; change the ratio to 0.6 and call `rearrangeMonitorsAfterSplitChange()`; the second region's visible workspace is the same object as before, and its monitor rect starts at `x = 1152`;
- a split keyed `(5000,0)` with no such physical monitor is kept in `monitorSplits` after `rearrangeMonitorsAfterSplitChange()` and `globalUnsortedMonitorInfos.count` stays 1.

## Task 4: `split-monitor` command

**Goal.** Add the command that mutates split state at runtime.

**Consumes.** `monitorSplits`, `MonitorSplit`, `MonitorSplitOrientation` (Task 1), `rearrangeMonitorsAfterSplitChange()` (Task 3).

**Synopsis.**

```
aerospace split-monitor [-h|--help] [--ratio <percent>] [--fail-if-noop] (horizontal|vertical|off)
```

**Files.**
- Create `Sources/Common/cmdArgs/impl/SplitMonitorCmdArgs.swift`, modelled on `SplitCmdArgs.swift`:

```swift
public struct SplitMonitorCmdArgs: CmdArgs {
    public var ratio: UInt32? = nil          // "--ratio": singleValueSubArgParser(\.ratio, "<percent>", parseUInt32)
    public var failIfNoop: Bool = false      // "--fail-if-noop": trueBoolFlag(\.failIfNoop)
    public var arg: Lateinit<SplitMonitorArg> = .uninitialized
    public enum SplitMonitorArg: String, CaseIterable, Sendable { case horizontal, vertical, off }
}
func parseSplitMonitorCmdArgs(_ args: StrArrSlice) -> ParsedCmd<SplitMonitorCmdArgs>
```

  Parse-time filters: `--ratio` must be in `10...90` (`"--ratio must be between 10 and 90"`), and `--ratio` is incompatible with `off` (`"--ratio is incompatible with 'off'"`).
- Modify `Sources/Common/cmdArgs/cmdArgsManifest.swift`: add `case splitMonitor = "split-monitor"` after `split`, and register `SubCommandParser(parseSplitMonitorCmdArgs)` in `initSubcommands()`.
- Create `Sources/AppBundle/command/impl/SplitMonitorCommand.swift` with `shouldResetClosedWindowsCache = true`.
- Modify `Sources/AppBundle/command/cmdManifest.swift`: map `.splitMonitor` to `SplitMonitorCommand`.
- Create `docs/aerospace-split-monitor.adoc` (copy the structure of `docs/aerospace-split.adoc`; purpose: `Split the focused monitor into two virtual monitors`).
- Modify `docs/commands.adoc`: add a `== split-monitor` section after `== split`, same three `include::` lines.
- Modify `grammar/commands-bnf-grammar.txt`: after the `split` line add, following that file's convention of repeating flags after the positional argument,
  `| split-monitor [--ratio <number>|--fail-if-noop]... (horizontal|vertical|off) [--ratio <number>|--fail-if-noop]...`
- Regenerate with `./generate.sh --ignore-xcodeproj`.
- Create `Sources/AppBundleTests/command/SplitMonitorCommandTest.swift`.

**Behaviour of `run`.**
1. `workspace = target.workspace` (from `args.resolveTargetOrReportError`). `key = workspace.workspaceMonitorInfo.physicalRect.topLeftCorner`. `wasVisible = workspace.isVisible`.
2. `horizontal` / `vertical`: the ratio is `args.ratio` when given, else the ratio of the existing split at `key`, else 50 percent. `new = MonitorSplit(orientation:, ratio:)`. If `monitorSplits[key] == new`, it is a no-op. Otherwise set it.
3. `off`: if `monitorSplits[key] == nil`, it is a no-op. Otherwise remove it.
4. No-op: return `.fail` when `--fail-if-noop`, else `.succ`.
5. After a mutation call `rearrangeMonitorsAfterSplitChange()`, then `Workspace.forceAssignWorkspaces()` so `workspace-to-monitor-force-assignment` is re-resolved against the new monitor list. Then, if `wasVisible`, call `workspace.workspaceMonitorInfo.setVisibleWorkspace(workspace)` and return its result as the exit code. Do not rely on `focusWorkspace()` here: `setFocus` returns early when the focus is unchanged, so it would not make the workspace visible again after `off` removed its region.
6. Do not assign a workspace to the new second region. `getVisibleWorkspaceOrCreate` picks an empty, invisible, non-persistent workspace for a monitor whose container has no children. The test below pins this.

**Verification.** `./swift-test.sh` passes, including:
- parsing: `split-monitor horizontal`, `split-monitor --ratio 60 vertical`, `split-monitor off` succeed; `split-monitor` fails with a mandatory-argument error; `split-monitor --ratio 5 horizontal` and `split-monitor --ratio 60 off` fail with the messages above;
- the target workflow, on the single test monitor: focus `a`, focus `b`, `split-monitor horizontal` → two monitors, `b` visible at `(0,0)` with width 960, the monitor at `(960,0)` shows an empty workspace that is neither `a` nor `b`, `globalFocus.workspace == b`. Then `move-workspace-to-monitor right` → `b` visible at `(960,0)`, `a` visible at `(0,0)`, focus on `b`. Then focus `c` (visible at `(0,0)`), `move-workspace-to-monitor right` → `c` visible at `(960,0)`, `a` visible at `(0,0)`, `b` not visible and still assigned to the monitor at `(960,0)`;
- continuing, `split-monitor off` → one monitor, `c` visible, `a` and `b` not visible, and all three report `workspaceMonitorInfo.rect.topLeftCorner == (0,0)`;
- `split-monitor --ratio 70 horizontal` then `split-monitor vertical` keeps ratio 0.7;
- `split-monitor --fail-if-noop off` on an unsplit monitor exits with failure.

Also `./.debug/aerospace split-monitor --help` prints the synopsis.

## Task 5: User documentation

**Goal.** Document virtual monitors and their limitations.

**Files.** Modify `docs/guide.adoc`: add a `=== Virtual monitors` subsection at the end of `== Multiple monitors`.

**Content.**
- What `split-monitor` does, with the target workflow from the top of this plan and an example binding block (`split-monitor horizontal`, `split-monitor off`, `focus-monitor left/right`, `move-workspace-to-monitor --wrap-around next`).
- Virtual monitors are ordinary monitors: they appear in `list-monitors` as `<name> [1]` and `<name> [2]`, sequence numbers count them left to right then top to bottom, and every monitor command and per-monitor setting addresses them.
- Consequences: splitting a display renumbers the monitors after it. `main` is the first region of the main display. A name pattern matches the first region it finds, so per-monitor gaps written for `main` or a display name apply to region `[1]` only, and regexes anchored at the end of the name no longer match. Both regions report the same `monitor-appkit-nsscreen-screens-id`. Outer gaps apply to each region, so the gap at the boundary is doubled.
- `secondary` is the exception: it still means the non-main physical display when exactly two displays are connected.
- Limitations: split state is not persisted; macOS native fullscreen covers the whole display; a split follows the position of the display, so it moves to whichever display becomes main.

**Verification.** `./build-docs.sh` succeeds (requires asciidoctor), or, without it, `grep -n "Virtual monitors" docs/guide.adoc` shows the new section.

## Task 6: Manual verification on a real display

**Goal.** Confirm behaviour that unit tests cannot cover. Run the debug build with `./run-debug.sh` (quit the installed AeroSpace first).

**Checklist.**
1. A → `workspace B` → `split-monitor horizontal`: B fills the left half, the right half is empty. Windows of A are not visible anywhere, including along the middle boundary.
2. `move-workspace-to-monitor right`: B fills the right half and A reappears on the left. `workspace C` shows C on the left; `move-workspace-to-monitor right` puts C on the right with A on the left. `workspace B` then shows B on the right.
3. Accordion and tiles layouts work inside each region. Gaps apply per region.
4. `split-monitor --ratio 70 horizontal` resizes both regions without changing which workspace each shows.
5. `split-monitor vertical` while split horizontally switches to top/bottom and keeps both workspaces visible. Windows of hidden workspaces are not visible along the horizontal boundary.
6. `split-monitor off` from the right region: the focused workspace takes the full display, the other becomes hidden.
7. Floating windows stay inside their region when switching workspaces. Dragging a window across the boundary moves it to the other region's workspace.
8. Fullscreen (`fullscreen` command) covers the region, not the display.
9. With a second physical display attached: splitting the main display leaves the other untouched and workspaces force-assigned to `secondary` stay on it; no hidden window shows on either display; `split-monitor off` returns workspaces to the same display.
10. `aerospace list-monitors` and `aerospace list-workspaces --monitor all --format '%{workspace} %{monitor-name}'` report the regions.
11. A window whose minimum size is wider than its region: note what happens.

**Verification.** Every item observed and recorded as pass or fail in the PR description.
