import Foundation

/// サブコマンドが stdout に出す形式。
enum CLIOutputFormat: Equatable, Sendable {
    case json
    case csv
}

/// ヘルプに載せる出力 JSON のフィールド、または出力 CSV の列。型の "|null" は値が無いとき null を出すことを表す。
struct CLIField: Equatable, Sendable {
    let name: String
    let type: String
    let description: String
}

extension CLISubcommand {
    static let dateRangeOptions = [
        CLIOption(
            name: "--from", valueName: "YYYY-MM-DD",
            description: "First day of the range (inclusive, JST). Default: the --to day if only --to is given, "
                + "otherwise today."
        ),
        CLIOption(
            name: "--to", valueName: "YYYY-MM-DD",
            description: "Last day of the range (inclusive, JST). Default: today."
        )
    ]

    static let projectOption = CLIOption(
        name: "--project", valueName: "NAME|UUID",
        description: "Only records of this project (a UUID or an exact name). Default: all records, "
            + "including those without a project."
    )

    var outputFormat: CLIOutputFormat {
        switch self {
        case .projects, .status, .logs, .report, .doctor: .json
        case .dailyCSV: .csv
        }
    }

    var options: [CLIOption] {
        switch self {
        case .logs, .report: Self.dateRangeOptions
        case .dailyCSV: Self.dateRangeOptions + [Self.projectOption]
        case .projects, .status, .doctor: []
        }
    }

    var summary: String {
        switch self {
        case .projects: "List all projects."
        case .status: "Show running timers (records whose endDate is not set)."
        case .logs: "List time records that overlap a date range."
        case .report: "Total tracked time per project and per work note for a date range."
        case .dailyCSV: "Print tracked hours and work notes per day as CSV for a date range."
        case .doctor: "Diagnose which data store and settings this command reads."
        }
    }

    /// 概要に続けて出す補足。
    var details: [String] {
        switch self {
        case .projects:
            ["Projects are sorted by their order in the app (sortOrder)."]
        case .status:
            [
                "A record stays running until the app closes it. If the app was force-quit, a record can remain "
                    + "open until the next launch. Compare lastHeartbeat with now: while a timer runs, the app "
                    + "updates lastHeartbeat about every 5 seconds, so a much older value is a hint that the app "
                    + "is not running or not tracking.",
                "Right after a timer starts, lastHeartbeat can still hold an older value until the next update "
                    + "(about 5 seconds). Do not treat a record as stale only because its startDate is newer than "
                    + "lastHeartbeat."
            ]
        case .logs:
            [
                "A record is included when any part of it falls inside the range. startDate and endDate are the "
                    + "record's own times (not clipped); secondsInRange is the part inside the range.",
                "Records are sorted by startDate."
            ]
        case .report:
            [
                "Records that cross the range boundaries are clipped to the range. Running records count up to now.",
                "A record with several work notes splits its time equally among them, so the note totals add up "
                    + "to the tracked time (before rounding to whole seconds).",
                "Records without a project (projectID is null in logs, e.g. restored from a backup) are counted in "
                    + "notes but not in projects or totalSeconds, so totalSeconds can be less than the sum of notes."
            ]
        case .dailyCSV:
            [
                "Same content as the daily CSV export in the app's dashboard. Every day in the range has a row; "
                    + "days without records show 0.00.",
                "Records that cross midnight are split by day, and their work notes appear on each of those days. "
                    + "Running records count up to now.",
                "The header names follow the app's display language. The names under OUTPUT are the English ones; "
                    + "the column order is the same in every language.",
                "--project matches a UUID first, then an exact name. If no project matches, or several projects "
                    + "share the name, the command prints an error and exits with 2. For a shared name, the error "
                    + "lists the UUIDs to choose from."
            ]
        case .doctor:
            [
                "Prints the paths and identifiers this process resolved, then tries to open the store read-only. "
                    + "The same paths are also written to stderr before opening the store.",
                "Use it to check that the command reads the same sandbox container as the app, including when "
                    + "it is started through the wrapper script in ~/.local/bin. Exits with 3 when the store cannot be "
                    + "opened, after printing the JSON."
            ]
        }
    }

    var outputFields: [CLIField] {
        switch self {
        case .projects: Self.projectsFields
        case .status: Self.statusFields
        case .logs: Self.rangeFields + Self.logsFields
        case .report: Self.rangeFields + Self.reportFields
        case .dailyCSV: Self.dailyCSVFields
        case .doctor: Self.doctorFields
        }
    }

    var examples: [String] {
        switch self {
        case .projects: ["xelapse projects"]
        case .status: ["xelapse status"]
        case .logs:
            ["xelapse logs", "xelapse logs --from 2025-01-01 --to 2025-01-31", "xelapse logs --to=2025-01-10"]
        case .report:
            ["xelapse report --from 2025-01-01 --to 2025-01-31", "xelapse report --from 2025-01-01"]
        case .dailyCSV:
            [
                "xelapse daily-csv --from 2025-01-01 --to 2025-01-31",
                "xelapse daily-csv --from 2025-01-01 --to 2025-01-31 --project MyProject"
            ]
        case .doctor: ["xelapse doctor"]
        }
    }

    var usage: String {
        let options = options.map { "[\($0.name) \($0.valueName)]" }
        return (["xelapse", rawValue] + options).joined(separator: " ")
    }
}
