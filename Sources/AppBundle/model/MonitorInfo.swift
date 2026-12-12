import AppKit
import Common

private struct MonitorInfoImpl {
    let monitorAppKitNsScreenScreensId: Int
    let name: String
    let rect: Rect
    let visibleRect: Rect
    let isMain: Bool
    let physicalRect: Rect
    let physicalVisibleRect: Rect
}

extension MonitorInfoImpl: MonitorInfo {
    var height: CGFloat { rect.height }
    var width: CGFloat { rect.width }
}

/// Use it instead of NSScreen because it can be mocked in tests
protocol MonitorInfo: AeroAny {
    /// The index in NSScreen.screens array. 1-based index
    var monitorAppKitNsScreenScreensId: Int { get }
    var name: String { get }
    var rect: Rect { get }
    var visibleRect: Rect { get }
    var width: CGFloat { get }
    var height: CGFloat { get }
    var isMain: Bool { get }
    /// rect of the physical monitor this monitor belongs to. Equals rect when not split
    var physicalRect: Rect { get }
    /// visibleRect of the physical monitor this monitor belongs to. Equals visibleRect when not split
    var physicalVisibleRect: Rect { get }
}

final class LazyMonitorInfo: MonitorInfo {
    private let screen: NSScreen
    let monitorAppKitNsScreenScreensId: Int
    let name: String
    let width: CGFloat
    let height: CGFloat
    let isMain: Bool
    private var _rect: Rect?
    private var _visibleRect: Rect?

    init(monitorAppKitNsScreenScreensId: Int, isMain: Bool, _ screen: NSScreen) {
        self.monitorAppKitNsScreenScreensId = monitorAppKitNsScreenScreensId
        self.name = screen.localizedName
        self.width = screen.frame.width // Don't call rect because it would cause recursion during mainMonitor init
        self.height = screen.frame.height // Don't call rect because it would cause recursion during mainMonitor init
        self.screen = screen
        self.isMain = isMain
    }

    var rect: Rect {
        _rect ?? screen.rect.also { _rect = $0 }
    }

    var visibleRect: Rect {
        _visibleRect ?? screen.visibleRect.also { _visibleRect = $0 }
    }

    var physicalRect: Rect { rect }
    var physicalVisibleRect: Rect { visibleRect }
}

// Note to myself: Don't use NSScreen.main, it's garbage
// 1. The name is misleading, it's supposed to be called "focusedScreen"
// 2. It's inaccurate because NSScreen.main doesn't work correctly from NSWorkspace.didActivateApplicationNotification &
//    kAXFocusedWindowChangedNotification callbacks.
extension NSScreen {
    fileprivate func toMonitorInfo(monitorAppKitNsScreenScreensId: Int) -> MonitorInfo {
        let rect = rect
        let visibleRect = visibleRect
        return MonitorInfoImpl(
            monitorAppKitNsScreenScreensId: monitorAppKitNsScreenScreensId,
            name: localizedName,
            rect: rect,
            visibleRect: visibleRect,
            isMain: isMainScreen,
            physicalRect: rect,
            physicalVisibleRect: visibleRect,
        )
    }

    fileprivate var isMainScreen: Bool {
        frame.minX == 0 && frame.minY == 0
    }

    /// The property is a replacement for Apple's crazy ``frame``
    ///
    /// - For ``MacWindow.topLeftCorner``, (0, 0) is main screen top left corner, and positive y-axis goes down.
    /// - For ``frame``, (0, 0) is main screen bottom left corner, and positive y-axis goes up (which is crazy).
    ///
    /// The property "normalizes" ``frame``
    fileprivate var rect: Rect { frame.withYAxisFlipped }

    /// Same as ``rect`` but for ``visibleFrame``
    fileprivate var visibleRect: Rect { visibleFrame.withYAxisFlipped }
}

private let testMonitorInfoRect = Rect(topLeftX: 0, topLeftY: 0, width: 1920, height: 1080)
private let testMonitorInfo = MonitorInfoImpl(
    monitorAppKitNsScreenScreensId: 1,
    name: "Test Monitor",
    rect: testMonitorInfoRect,
    visibleRect: testMonitorInfoRect,
    isMain: true,
    physicalRect: testMonitorInfoRect,
    physicalVisibleRect: testMonitorInfoRect,
)

func newTestMonitorInfo(name: String, rect: Rect, visibleRect: Rect? = nil, isMain: Bool) -> MonitorInfo {
    let visibleRect = visibleRect ?? rect
    return MonitorInfoImpl(
        monitorAppKitNsScreenScreensId: 1,
        name: name,
        rect: rect,
        visibleRect: visibleRect,
        isMain: isMain,
        physicalRect: rect,
        physicalVisibleRect: visibleRect,
    )
}

/// Test-only source of physical monitors. Used instead of NSScreen when isUnitTest
nonisolated(unsafe) var testPhysicalMonitorInfos: [MonitorInfo] = [testMonitorInfo]

var physicalMainMonitorInfo: MonitorInfo {
    if isUnitTest { return unsafe testPhysicalMonitorInfos.first(where: \.isMain).orDie() }
    let screens = NSScreen.screens
    // Fallback: If main screen can't be found (e.g., during display reconfiguration),
    // return screens.first or testMonitor to avoid crash
    let screen = screens.withIndex.singleOrNil(where: \.value.isMainScreen) ?? screens.first.map { (0, $0) }
    guard let screen else { return testMonitorInfo }
    return LazyMonitorInfo(monitorAppKitNsScreenScreensId: screen.index + 1, isMain: true, screen.value)
}

var physicalUnsortedMonitorInfos: [MonitorInfo] {
    isUnitTest
        ? unsafe testPhysicalMonitorInfos
        : NSScreen.screens.enumerated().map { $0.element.toMonitorInfo(monitorAppKitNsScreenScreensId: $0.offset + 1) }
}

@MainActor var mainMonitorInfo: MonitorInfo {
    let physical = physicalMainMonitorInfo
    return monitorSplits[physical.rect.topLeftCorner].map { splitIntoRegions(physical, $0)[0] } ?? physical
}

@MainActor var globalUnsortedMonitorInfos: [MonitorInfo] {
    physicalUnsortedMonitorInfos.flatMap { physical in
        monitorSplits[physical.rect.topLeftCorner].map { splitIntoRegions(physical, $0) } ?? [physical]
    }
}

@MainActor var globalSortedMonitorInfos: [MonitorInfo] {
    globalUnsortedMonitorInfos.sortedBy([\.rect.minX, \.rect.minY])
}

private func splitIntoRegions(_ physical: MonitorInfo, _ split: MonitorSplit) -> [MonitorInfo] {
    let rect = physical.rect
    let visibleRect = physical.visibleRect
    let (firstRect, secondRect, firstVisibleRect, secondVisibleRect): (Rect, Rect, Rect, Rect)
    switch split.orientation {
        case .horizontal:
            let x = (visibleRect.minX + visibleRect.width * split.ratio).rounded()
            (firstRect, secondRect) = rect.cut(atX: x)
            (firstVisibleRect, secondVisibleRect) = visibleRect.cut(atX: x)
        case .vertical:
            let y = (visibleRect.minY + visibleRect.height * split.ratio).rounded()
            (firstRect, secondRect) = rect.cut(atY: y)
            (firstVisibleRect, secondVisibleRect) = visibleRect.cut(atY: y)
    }
    let first = MonitorInfoImpl(
        monitorAppKitNsScreenScreensId: physical.monitorAppKitNsScreenScreensId,
        name: "\(physical.name) [1]",
        rect: firstRect,
        visibleRect: firstVisibleRect,
        isMain: physical.isMain,
        physicalRect: rect,
        physicalVisibleRect: visibleRect,
    )
    let second = MonitorInfoImpl(
        monitorAppKitNsScreenScreensId: physical.monitorAppKitNsScreenScreensId,
        name: "\(physical.name) [2]",
        rect: secondRect,
        visibleRect: secondVisibleRect,
        isMain: false,
        physicalRect: rect,
        physicalVisibleRect: visibleRect,
    )
    return [first, second]
}

extension Rect {
    fileprivate func cut(atX x: CGFloat) -> (Rect, Rect) {
        (
            Rect(topLeftX: minX, topLeftY: minY, width: x - minX, height: height),
            Rect(topLeftX: x, topLeftY: minY, width: maxX - x, height: height),
        )
    }

    fileprivate func cut(atY y: CGFloat) -> (Rect, Rect) {
        (
            Rect(topLeftX: minX, topLeftY: minY, width: width, height: y - minY),
            Rect(topLeftX: minX, topLeftY: y, width: width, height: maxY - y),
        )
    }
}
