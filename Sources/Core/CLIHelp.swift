import Foundation

/// CLI のヘルプ文面。サブコマンドとオプションの定義から組み立てる（英語のみ、ローカライズしない）。
enum CLIHelp {
    static func general() -> String {
        let nameWidth = CLISubcommand.allCases.map(\.rawValue.count).max() ?? 0
        let subcommands = CLISubcommand.allCases.map {
            "  " + $0.rawValue.padding(toLength: nameWidth + 2, withPad: " ", startingAt: 0) + $0.summary
        }
        var lines = [
            "xelapse - read-only command-line access to Xelapse data",
            "",
            "USAGE",
            "  xelapse <subcommand> [options]",
            "  xelapse help [<subcommand>]",
            "  xelapse <subcommand> --help",
            "",
            "SUBCOMMANDS"
        ]
        lines += subcommands
        lines += [""] + commonSection + [""] + exitStatusSection
        lines += ["", "Run 'xelapse help <subcommand>' for its options, output fields, and examples."]
        return lines.joined(separator: "\n") + "\n"
    }

    static func subcommand(_ subcommand: CLISubcommand) -> String {
        var lines = ["xelapse \(subcommand.rawValue) - \(subcommand.summary)", "", "USAGE", "  \(subcommand.usage)"]
        lines += [""] + subcommand.details
        lines += ["", "OPTIONS"]
        let options = subcommand.options.map { ("\($0.name) \($0.valueName)", $0.description) }
            + [("-h, --help", "Show this help.")]
        lines += table(options)
        lines += ["", "OUTPUT (JSON object on stdout)"]
        lines += table(subcommand.outputFields.map { ("\($0.name)  \($0.type)", $0.description) })
        lines += ["", "EXAMPLES"] + subcommand.examples.map { "  " + $0 }
        lines += [""] + commonSection + [""] + exitStatusSection
        return lines.joined(separator: "\n") + "\n"
    }

    /// 使い方の誤りを伝える stderr 向けの文面。
    static func usageError(_ error: CLIUsageError, subcommand: CLISubcommand?) -> String {
        let usage = subcommand.map { "usage: \($0.usage)" } ?? "usage: xelapse <subcommand> [options]"
        let more = subcommand.map { "Run 'xelapse help \($0.rawValue)' for details." }
            ?? "Run 'xelapse help' for the list of subcommands."
        return "xelapse: error: \(error.message)\n\(usage)\n\(more)\n"
    }

    private static let commonSection = [
        "NOTES",
        "  Read-only: opens the same data store as the Xelapse app without saving, so it never changes data",
        "  and does not stop running timers. It works whether or not the app is running.",
        "  Output is pretty-printed JSON with sorted keys on stdout. Errors go to stderr.",
        "  Dates in options are YYYY-MM-DD in Japan Standard Time (Asia/Tokyo), regardless of the Mac's time zone.",
        "  Timestamps in output are ISO 8601 in JST with seconds precision, e.g. 2025-01-10T09:00:00+09:00.",
        "  Durations are whole seconds (rounded)."
    ]

    private static var exitStatusSection: [String] {
        ["EXIT STATUS"] + CLIExitCode.allCases.map { "  \($0.rawValue)  \($0.description)" }
    }

    private static func table(_ rows: [(String, String)]) -> [String] {
        let width = rows.map(\.0.count).max() ?? 0
        return rows.map { "  " + $0.0.padding(toLength: width + 2, withPad: " ", startingAt: 0) + $0.1 }
    }
}
