import AppKit
import Common

enum MonitorSplitOrientation: String, Sendable { case horizontal, vertical }

struct MonitorSplit: Equatable, Sendable {
    let orientation: MonitorSplitOrientation
    /// Share of the first region (left or top), 0.1 ... 0.9
    let ratio: CGFloat
}

/// Keyed by the physical monitor's rect.topLeftCorner
@MainActor var monitorSplits: [Point: MonitorSplit] = [:]
