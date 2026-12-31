import Foundation

/// 出力 JSON のフィールドと出力 CSV の列の定義（ヘルプ用）。
extension CLISubcommand {
    static let projectsFields = [
        CLIField(name: "projects", type: "array", description: "Projects sorted by sortOrder."),
        CLIField(name: "projects[].id", type: "string", description: "Project UUID."),
        CLIField(name: "projects[].name", type: "string", description: "Project name."),
        CLIField(name: "projects[].colorHex", type: "string", description: "Color such as \"#4E9BFF\"."),
        CLIField(name: "projects[].sortOrder", type: "integer", description: "Order in the app."),
        CLIField(name: "projects[].createdAt", type: "string", description: "Creation time."),
        CLIField(name: "projects[].isRunning", type: "boolean", description: "Whether a timer is running.")
    ]

    static let statusFields = [
        CLIField(name: "now", type: "string", description: "Time this command read the data."),
        CLIField(
            name: "lastHeartbeat", type: "string|null",
            description: "Last time the app recorded that it was alive while tracking. null if never recorded."
        ),
        CLIField(name: "running", type: "array", description: "Running records sorted by startDate. Empty if none."),
        CLIField(name: "running[].logID", type: "string", description: "Record UUID."),
        CLIField(name: "running[].projectID", type: "string|null", description: "Project UUID."),
        CLIField(name: "running[].projectName", type: "string|null", description: "Project name."),
        CLIField(name: "running[].colorHex", type: "string|null", description: "Project color."),
        CLIField(name: "running[].startDate", type: "string", description: "Start time."),
        CLIField(name: "running[].elapsedSeconds", type: "integer", description: "Seconds from startDate to now."),
        CLIField(name: "running[].notes", type: "array of string", description: "Work notes.")
    ]

    static let rangeFields = [
        CLIField(name: "from", type: "string", description: "First day (YYYY-MM-DD, JST)."),
        CLIField(name: "to", type: "string", description: "Last day (YYYY-MM-DD, JST)."),
        CLIField(name: "timeZone", type: "string", description: "Always \"Asia/Tokyo\"."),
        CLIField(name: "rangeStart", type: "string", description: "Start of the from day."),
        CLIField(name: "rangeEnd", type: "string", description: "Start of the day after the to day (exclusive)."),
        CLIField(name: "now", type: "string", description: "Time used as the end of running records.")
    ]

    static let logsFields = [
        CLIField(name: "logs", type: "array", description: "Records overlapping the range."),
        CLIField(name: "logs[].id", type: "string", description: "Record UUID."),
        CLIField(name: "logs[].projectID", type: "string|null", description: "Project UUID."),
        CLIField(name: "logs[].projectName", type: "string|null", description: "Project name."),
        CLIField(name: "logs[].startDate", type: "string", description: "Start time."),
        CLIField(name: "logs[].endDate", type: "string|null", description: "End time. null while running."),
        CLIField(name: "logs[].isRunning", type: "boolean", description: "true when endDate is null."),
        CLIField(
            name: "logs[].durationSeconds", type: "integer",
            description: "Whole duration (up to now if running)."
        ),
        CLIField(name: "logs[].secondsInRange", type: "integer", description: "Duration clipped to the range."),
        CLIField(name: "logs[].notes", type: "array of string", description: "Work notes.")
    ]

    static let reportFields = [
        CLIField(
            name: "totalSeconds", type: "integer",
            description: "Sum of projects[].seconds. Excludes records without a project (projectID null)."
        ),
        CLIField(
            name: "projects", type: "array",
            description: "Per-project totals, longest first. Records without a project are not counted."
        ),
        CLIField(name: "projects[].projectID", type: "string", description: "Project UUID."),
        CLIField(name: "projects[].name", type: "string", description: "Project name."),
        CLIField(name: "projects[].colorHex", type: "string", description: "Project color."),
        CLIField(name: "projects[].seconds", type: "integer", description: "Tracked seconds in the range."),
        CLIField(name: "notes", type: "array", description: "Per-work-note totals, longest first."),
        CLIField(
            name: "notes[].note", type: "string|null",
            description: "Work note. null for records without a work note."
        ),
        CLIField(name: "notes[].seconds", type: "integer", description: "Tracked seconds in the range.")
    ]

    /// 列名は表示言語が英語のときのヘッダー。
    static let dailyCSVFields = [
        CLIField(name: "date", type: "YYYY-MM-DD", description: "Day (JST), in ascending order."),
        CLIField(name: "duration_hours", type: "decimal", description: "Tracked hours with 2 decimals, e.g. 7.50."),
        CLIField(
            name: "notes", type: "string",
            description: "Work notes of the day without duplicates, joined with commas. Empty if none."
        )
    ]

    static let doctorFields = [
        CLIField(name: "executablePath", type: "string", description: "argv[0] as given (a link path if linked)."),
        CLIField(name: "bundlePath", type: "string", description: "Bundle.main path."),
        CLIField(name: "bundleIdentifier", type: "string|null", description: "Bundle.main identifier."),
        CLIField(name: "homeDirectory", type: "string", description: "NSHomeDirectory() (the sandbox container)."),
        CLIField(name: "sandboxContainerID", type: "string|null", description: "APP_SANDBOX_CONTAINER_ID."),
        CLIField(name: "storePath", type: "string", description: "Data store file path."),
        CLIField(name: "storeExists", type: "boolean", description: "Whether the store file exists."),
        CLIField(name: "lastHeartbeat", type: "string|null", description: "Same as in status."),
        CLIField(name: "storeOpened", type: "boolean", description: "Whether the store opened read-only."),
        CLIField(name: "storeError", type: "string|null", description: "Why the store could not be opened."),
        CLIField(name: "projectCount", type: "integer|null", description: "Projects in the store, if opened."),
        CLIField(name: "timeLogCount", type: "integer|null", description: "Records in the store, if opened.")
    ]
}
