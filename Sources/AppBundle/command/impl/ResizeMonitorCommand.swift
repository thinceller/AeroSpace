import AppKit
import Common

struct ResizeMonitorCommand: Command {
    let args: ResizeMonitorCmdArgs
    /*conforms*/ let shouldResetClosedWindowsCache = true

    func run(_ env: CmdEnv, _ io: CmdIo) -> BinaryExitCode {
        guard let target = args.resolveTargetOrReportError(env, io) else { return .fail }
        let monitor = target.workspace.workspaceMonitorInfo
        let key = monitor.physicalRect.topLeftCorner
        guard let split = monitorSplits[key] else {
            return .fail(io.err("Monitor '\(monitor.name)' isn't split. Use split-monitor to split it first"))
        }
        let orientation: Orientation = switch split.orientation {
            case .horizontal: .h
            case .vertical: .v
        }
        let total = monitor.physicalVisibleRect.getDimension(orientation)
        let size = monitor.visibleRect.getDimension(orientation)
        let requestedSize: CGFloat = switch args.units.val {
            case .set(let unit): CGFloat(unit)
            case .add(let unit): size + CGFloat(unit)
            case .subtract(let unit): size - CGFloat(unit)
        }
        let newSize = requestedSize.coerce(in: (total * 0.1).rounded() ... (total * 0.9).rounded())
        if newSize == size {
            return args.failIfNoop ? .fail : .succ
        }
        let isFirstRegion = monitor.rect.topLeftCorner == key
        monitorSplits[key] = MonitorSplit(
            orientation: split.orientation,
            ratio: (isFirstRegion ? newSize : total - newSize) / total,
        )
        rearrangeMonitorsAfterSplitChange()
        return .succ
    }
}
