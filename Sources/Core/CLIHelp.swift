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
        lines += [""] + notesSection(generalOutputNotes) + [""] + exitStatusSection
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
        switch subcommand.outputFormat {
        case .json: lines += ["", "OUTPUT (JSON object on stdout)"]
        case .csv: lines += ["", "OUTPUT (CSV with a header row on stdout)"]
        }
        lines += table(subcommand.outputFields.map { ("\($0.name)  \($0.type)", $0.description) })
        lines += ["", "EXAMPLES"] + subcommand.examples.map { "  " + $0 }
        let outputNotes = switch subcommand.outputFormat {
        case .json: jsonOutputNotes
        case .csv: csvOutputNotes
        }
        lines += [""] + notesSection(outputNotes) + [""] + exitStatusSection
        return lines.joined(separator: "\n") + "\n"
    }

    /// 使い方の誤りを伝える stderr 向けの文面。
    static func usageError(_ error: CLIUsageError, subcommand: CLISubcommand?) -> String {
        let usage = subcommand.map { "usage: \($0.usage)" } ?? "usage: xelapse <subcommand> [options]"
        let more = subcommand.map { "Run 'xelapse help \($0.rawValue)' for details." }
            ?? "Run 'xelapse help' for the list of subcommands."
        return "xelapse: error: \(error.message)\n\(usage)\n\(more)\n"
    }

    /// どの出力形式にも共通する注意書きに、出力形式の説明を加える。
    private static func notesSection(_ outputNotes: [String]) -> [String] {
        [
            "NOTES",
            "  Read-only: opens the same data store as the Xelapse app without saving, so it never changes data",
            "  and does not stop running timers. It works whether or not the app is running.",
            "  Dates in options are YYYY-MM-DD in Japan Standard Time (Asia/Tokyo), regardless of the Mac's time zone."
        ] + outputNotes
    }

    private static let generalOutputNotes = [
        "  Output is pretty-printed JSON with sorted keys on stdout, except for daily-csv, which prints CSV.",
        "  Errors go to stderr.",
        "  Timestamps in JSON are ISO 8601 in JST with seconds precision, e.g. 2025-01-10T09:00:00+09:00.",
        "  Durations are whole seconds (rounded) in JSON, and hours with 2 decimals in daily-csv."
    ]

    private static let jsonOutputNotes = [
        "  Output is pretty-printed JSON with sorted keys on stdout. Errors go to stderr.",
        "  Timestamps in output are ISO 8601 in JST with seconds precision, e.g. 2025-01-10T09:00:00+09:00.",
        "  Durations are whole seconds (rounded)."
    ]

    private static let csvOutputNotes = [
        "  Output is UTF-8 CSV without a BOM on stdout. Errors go to stderr.",
        "  Fields that contain commas, quotes, or line breaks are enclosed in double quotes.",
        "  A notes field that starts with =, +, -, @, a tab, or a carriage return gets a leading ' so that",
        "  spreadsheets do not run it as a formula."
    ]

    private static var exitStatusSection: [String] {
        ["EXIT STATUS"] + CLIExitCode.allCases.map { "  \($0.rawValue)  \($0.description)" }
    }

    private static func table(_ rows: [(String, String)]) -> [String] {
        let width = rows.map(\.0.count).max() ?? 0
        return rows.map { "  " + $0.0.padding(toLength: width + 2, withPad: " ", startingAt: 0) + $0.1 }
    }
}
