public struct SplitMonitorCmdArgs: CmdArgs {
    /*conforms*/ public var commonState: CmdArgsCommonState
    fileprivate init(rawArgs: StrArrSlice) { self.commonState = .init(rawArgs) }
    public static let parser: CmdParser<Self> = .init(
        kind: .splitMonitor,
        help: split_monitor_help_generated,
        flags: [
            "--ratio": singleValueSubArgParser(\.ratio, "<percent>", parseUInt32),
            "--fail-if-noop": trueBoolFlag(\.failIfNoop),
        ],
        posArgs: [newMandatoryPosArgParser(\.arg, parseSplitMonitorArg, placeholder: SplitMonitorArg.unionLiteral)],
    )

    public var ratio: UInt32? = nil
    public var failIfNoop: Bool = false
    public var arg: Lateinit<SplitMonitorArg> = .uninitialized

    public enum SplitMonitorArg: String, CaseIterable, Sendable {
        case horizontal, vertical, off
    }
}

func parseSplitMonitorCmdArgs(_ args: StrArrSlice) -> ParsedCmd<SplitMonitorCmdArgs> {
    parseSpecificCmdArgs(SplitMonitorCmdArgs(rawArgs: args), args)
        .filter("--ratio must be between 10 and 90") { $0.ratio.map { (10 ... 90).contains($0) } ?? true }
        .filter("--ratio is incompatible with 'off'") { $0.ratio == nil || $0.arg.val != .off }
}

private func parseSplitMonitorArg(i: PosArgParserInput) -> ParsedCliArgs<SplitMonitorCmdArgs.SplitMonitorArg> {
    .init(parseEnum(i.arg, SplitMonitorCmdArgs.SplitMonitorArg.self), advanceBy: 1)
}
