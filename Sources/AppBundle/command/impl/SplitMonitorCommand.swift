import AppKit
import Common

struct SplitMonitorCommand: Command {
    let args: SplitMonitorCmdArgs
    /*conforms*/ let shouldResetClosedWindowsCache = true

    func run(_ env: CmdEnv, _ io: CmdIo) -> BinaryExitCode {
        guard let target = args.resolveTargetOrReportError(env, io) else { return .fail }
        let workspace = target.workspace
        let key = workspace.workspaceMonitorInfo.physicalRect.topLeftCorner
        let wasVisible = workspace.isVisible
        let orientation: MonitorSplitOrientation? = switch args.arg.val {
            case .horizontal: .horizontal
            case .vertical: .vertical
            case .off: nil
        }
        let newSplit = orientation.map {
            MonitorSplit(orientation: $0, ratio: args.ratio.map { CGFloat($0) / 100 } ?? monitorSplits[key]?.ratio ?? 0.5)
        }
        if monitorSplits[key] == newSplit {
            return args.failIfNoop ? .fail : .succ
        }
        monitorSplits[key] = newSplit
        rearrangeMonitorsAfterSplitChange()
        Workspace.forceAssignWorkspaces()
        if wasVisible {
            let monitor = workspace.workspaceMonitorInfo
            if !monitor.setVisibleWorkspace(workspace) {
                return .fail(io.err(
                    "Can't keep workspace '\(workspace.name)' visible on monitor '\(monitor.name)'. workspace-to-monitor-force-assignment doesn't allow it",
                ))
            }
        }
        return .succ
    }
}
