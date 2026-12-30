public struct ResizeMonitorCmdArgs: CmdArgs {
    /*conforms*/ public var commonState: CmdArgsCommonState
    fileprivate init(rawArgs: StrArrSlice) { self.commonState = .init(rawArgs) }
    public static let parser: CmdParser<Self> = .init(
        kind: .resizeMonitor,
        help: resize_monitor_help_generated,
        flags: [
            "--fail-if-noop": trueBoolFlag(\.failIfNoop),
        ],
        posArgs: [newMandatoryPosArgParser(\.units, parseUnits, placeholder: "[+|-]<number>")],
    )

    public var failIfNoop: Bool = false
    public var units: Lateinit<ResizeCmdArgs.Units> = .uninitialized
}

func parseResizeMonitorCmdArgs(_ args: StrArrSlice) -> ParsedCmd<ResizeMonitorCmdArgs> {
    parseSpecificCmdArgs(ResizeMonitorCmdArgs(rawArgs: args), args)
}
