import Common

extension MonitorDescription {
    @MainActor func resolveMonitorInfo(sortedMonitors: [MonitorInfo]) -> MonitorInfo? {
        switch self {
            case .sequenceNumber(let number): sortedMonitors.getOrNil(atIndex: number - 1)
            case .main: mainMonitorInfo
            case .pattern(let regex): sortedMonitors.first { $0.name.contains(caseInsensitiveRegex: regex) }
            case .secondary:
                physicalUnsortedMonitorInfos.count == 2
                    ? sortedMonitors.first { $0.physicalRect.topLeftCorner != physicalMainMonitorInfo.rect.topLeftCorner }
                    : nil
        }
    }
}
