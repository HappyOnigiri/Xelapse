import Foundation

/// CLI のサブコマンド。引数解析とヘルプは、この定義だけから作る。
enum CLISubcommand: String, CaseIterable, Sendable {
    case projects
    case status
    case logs
    case report
    case dailyCSV = "daily-csv"
    case doctor
}

/// サブコマンドが受け付けるオプション。値を 1 つ取る。
struct CLIOption: Equatable, Sendable {
    let name: String
    let valueName: String
    let description: String
}

/// 解析結果の実行内容。
enum CLICommand: Equatable, Sendable {
    case projects
    case status
    case logs(CLIDayRangeArguments)
    case report(CLIDayRangeArguments)
    case dailyCSV(CLIDailyCSVArguments)
    case doctor

    var subcommand: CLISubcommand {
        switch self {
        case .projects: .projects
        case .status: .status
        case .logs: .logs
        case .report: .report
        case .dailyCSV: .dailyCSV
        case .doctor: .doctor
        }
    }
}

/// daily-csv の引数。`project` は名前か UUID の文字列で、どのプロジェクトを指すかはストアを開いた後に決める。
struct CLIDailyCSVArguments: Equatable, Sendable {
    var days = CLIDayRangeArguments()
    var project: String?
}

/// 引数を解析した結果。CLI ではない引数は `CLIParser.parse` が nil を返す。
enum CLIInvocation: Equatable, Sendable {
    /// ヘルプを stdout に出す。nil は全体のヘルプ。
    case help(CLISubcommand?)
    case run(CLICommand)
    /// 使い方を stderr に出して終了コード 2 で終える。
    case usageError(CLIUsageError, CLISubcommand?)
}

/// 終了コード。ヘルプにもこの定義から載せる。
enum CLIExitCode: Int32, CaseIterable, Sendable {
    case success = 0
    case internalError = 1
    case usageError = 2
    case storeUnavailable = 3

    var description: String {
        switch self {
        case .success: "Success (including help output)."
        case .internalError: "Unexpected internal error (for example, the output could not be encoded or written)."
        case .usageError: "Invalid arguments. An error and the usage are written to stderr."
        case .storeUnavailable: "The data store was not found or could not be opened read-only."
        }
    }
}

/// argv（実行ファイル名を除く）を解析する純粋関数。
enum CLIParser {
    /// 第 1 引数がこれらのとき全体のヘルプとして扱う。
    static let helpWords = ["help", "--help", "-h"]
    /// サブコマンドの後ろでヘルプを求めるフラグ。
    static let helpFlags = ["--help", "-h"]

    /// CLI として扱う引数なら解析結果を、そうでなければ nil（GUI として起動）を返す。
    ///
    /// `xcodebuild test` などがアプリに付ける引数で CLI に入らないよう、
    /// 第 1 引数が既知のサブコマンドかヘルプの語のときだけ CLI とみなす。
    static func parse(_ arguments: [String]) -> CLIInvocation? {
        guard let first = arguments.first else { return nil }
        if helpWords.contains(first) {
            return parseHelp(Array(arguments.dropFirst()))
        }
        guard let subcommand = CLISubcommand(rawValue: first) else { return nil }
        let rest = Array(arguments.dropFirst())
        if rest.contains(where: helpFlags.contains) {
            return .help(subcommand)
        }
        switch parseOptions(rest, for: subcommand) {
        case let .failure(error):
            return .usageError(error, subcommand)
        case let .success(values):
            return makeInvocation(subcommand, values: values)
        }
    }

    private static func parseHelp(_ rest: [String]) -> CLIInvocation {
        guard let topic = rest.first else { return .help(nil) }
        guard let subcommand = CLISubcommand(rawValue: topic) else {
            return .usageError(CLIUsageError(message: "unknown subcommand '\(topic)'"), nil)
        }
        guard rest.count == 1 else {
            return .usageError(CLIUsageError(message: "unexpected argument '\(rest[1])'"), subcommand)
        }
        return .help(subcommand)
    }

    /// `--name value` と `--name=value` を受け付ける。同じオプションの重複は誤りとする。
    private static func parseOptions(
        _ arguments: [String],
        for subcommand: CLISubcommand
    ) -> Result<[String: String], CLIUsageError> {
        var values: [String: String] = [:]
        var index = 0
        while index < arguments.count {
            let argument = arguments[index]
            index += 1
            guard argument.hasPrefix("--") else {
                return .failure(CLIUsageError(message: "unexpected argument '\(argument)'"))
            }
            let parts = argument.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let name = String(parts[0])
            guard subcommand.options.contains(where: { $0.name == name }) else {
                return .failure(CLIUsageError(message: "unknown option '\(name)' for '\(subcommand.rawValue)'"))
            }
            guard values[name] == nil else {
                return .failure(CLIUsageError(message: "option '\(name)' was given more than once"))
            }
            if parts.count == 2 {
                values[name] = String(parts[1])
            } else if index < arguments.count {
                values[name] = arguments[index]
                index += 1
            } else {
                return .failure(CLIUsageError(message: "option '\(name)' requires a value"))
            }
        }
        return .success(values)
    }

    private static func makeInvocation(_ subcommand: CLISubcommand, values: [String: String]) -> CLIInvocation {
        switch subcommand {
        case .projects: return .run(.projects)
        case .status: return .run(.status)
        case .doctor: return .run(.doctor)
        case .logs: return makeInvocation(subcommand, parsed: parseDayRange(values).map(CLICommand.logs))
        case .report: return makeInvocation(subcommand, parsed: parseDayRange(values).map(CLICommand.report))
        case .dailyCSV: return makeInvocation(subcommand, parsed: parseDailyCSV(values).map(CLICommand.dailyCSV))
        }
    }

    private static func makeInvocation(
        _ subcommand: CLISubcommand,
        parsed: Result<CLICommand, CLIUsageError>
    ) -> CLIInvocation {
        switch parsed {
        case let .failure(error): .usageError(error, subcommand)
        case let .success(command): .run(command)
        }
    }

    private static func parseDailyCSV(_ values: [String: String]) -> Result<CLIDailyCSVArguments, CLIUsageError> {
        let project = values["--project"]
        if let project, project.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .failure(CLIUsageError(message: "--project requires a project name or UUID"))
        }
        return parseDayRange(values).map { CLIDailyCSVArguments(days: $0, project: project) }
    }

    private static func parseDayRange(_ values: [String: String]) -> Result<CLIDayRangeArguments, CLIUsageError> {
        var range = CLIDayRangeArguments()
        for (name, keyPath) in [("--from", \CLIDayRangeArguments.from), ("--to", \CLIDayRangeArguments.to)] {
            guard let text = values[name] else { continue }
            guard let day = CLIDay.parse(text) else {
                return .failure(CLIUsageError(message: "invalid date '\(text)' for \(name); expected YYYY-MM-DD"))
            }
            range[keyPath: keyPath] = day
        }
        if let from = range.from, let to = range.to, from > to {
            return .failure(CLIUsageError(message: "--from (\(from)) is after --to (\(to))"))
        }
        return .success(range)
    }
}
