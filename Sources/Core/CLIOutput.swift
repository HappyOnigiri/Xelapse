import Foundation

// CLI の出力 JSON。バックアップ形式（BackupSnapshot）とは版数を連動させないよう別に定義する。
// 合成された Encodable は nil のキーを省くため、nullable な項目は明示的に null を書く。

extension KeyedEncodingContainer {
    mutating func encodeNullable<T: Encodable>(_ value: T?, forKey key: Key) throws {
        if let value {
            try encode(value, forKey: key)
        } else {
            try encodeNil(forKey: key)
        }
    }
}

struct CLIProjectsOutput: Encodable, Equatable {
    struct Item: Encodable, Equatable {
        let id: UUID
        let name: String
        let colorHex: String
        let sortOrder: Int
        let createdAt: Date
        let isRunning: Bool
    }

    let projects: [Item]
}

struct CLIStatusOutput: Encodable, Equatable {
    struct Item: Encodable, Equatable {
        let logID: UUID
        let projectID: UUID?
        let projectName: String?
        let colorHex: String?
        let startDate: Date
        let elapsedSeconds: Int
        let notes: [String]

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CLIDynamicKey.self)
            try container.encode(logID, forKey: CLIDynamicKey("logID"))
            try container.encodeNullable(projectID, forKey: CLIDynamicKey("projectID"))
            try container.encodeNullable(projectName, forKey: CLIDynamicKey("projectName"))
            try container.encodeNullable(colorHex, forKey: CLIDynamicKey("colorHex"))
            try container.encode(startDate, forKey: CLIDynamicKey("startDate"))
            try container.encode(elapsedSeconds, forKey: CLIDynamicKey("elapsedSeconds"))
            try container.encode(notes, forKey: CLIDynamicKey("notes"))
        }
    }

    let now: Date
    let lastHeartbeat: Date?
    let running: [Item]

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CLIDynamicKey.self)
        try container.encode(now, forKey: CLIDynamicKey("now"))
        try container.encodeNullable(lastHeartbeat, forKey: CLIDynamicKey("lastHeartbeat"))
        try container.encode(running, forKey: CLIDynamicKey("running"))
    }
}

/// logs / report に共通する期間の情報。
struct CLIRangeInfo: Equatable {
    let from: String
    let to: String
    let timeZone: String
    let rangeStart: Date
    let rangeEnd: Date
    let now: Date

    init(_ range: CLIDateRange, now: Date) {
        from = range.fromDay.description
        to = range.toDay.description
        timeZone = Calendar.jst.timeZone.identifier
        rangeStart = range.range.lowerBound
        rangeEnd = range.range.upperBound
        self.now = now
    }

    func encode(into container: inout KeyedEncodingContainer<CLIDynamicKey>) throws {
        try container.encode(from, forKey: CLIDynamicKey("from"))
        try container.encode(to, forKey: CLIDynamicKey("to"))
        try container.encode(timeZone, forKey: CLIDynamicKey("timeZone"))
        try container.encode(rangeStart, forKey: CLIDynamicKey("rangeStart"))
        try container.encode(rangeEnd, forKey: CLIDynamicKey("rangeEnd"))
        try container.encode(now, forKey: CLIDynamicKey("now"))
    }
}

/// 任意の名前のキー。手書きの encode(to:) で使い、期間情報とサブコマンド固有の項目を同じ階層に書く。
struct CLIDynamicKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init(_ stringValue: String) { self.stringValue = stringValue }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

struct CLILogsOutput: Encodable, Equatable {
    struct Item: Encodable, Equatable {
        let id: UUID
        let projectID: UUID?
        let projectName: String?
        let startDate: Date
        let endDate: Date?
        let durationSeconds: Int
        let secondsInRange: Int
        let notes: [String]

        var isRunning: Bool { endDate == nil }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CLIDynamicKey.self)
            try container.encode(id, forKey: CLIDynamicKey("id"))
            try container.encodeNullable(projectID, forKey: CLIDynamicKey("projectID"))
            try container.encodeNullable(projectName, forKey: CLIDynamicKey("projectName"))
            try container.encode(startDate, forKey: CLIDynamicKey("startDate"))
            try container.encodeNullable(endDate, forKey: CLIDynamicKey("endDate"))
            try container.encode(isRunning, forKey: CLIDynamicKey("isRunning"))
            try container.encode(durationSeconds, forKey: CLIDynamicKey("durationSeconds"))
            try container.encode(secondsInRange, forKey: CLIDynamicKey("secondsInRange"))
            try container.encode(notes, forKey: CLIDynamicKey("notes"))
        }
    }

    let range: CLIRangeInfo
    let logs: [Item]

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CLIDynamicKey.self)
        try range.encode(into: &container)
        try container.encode(logs, forKey: CLIDynamicKey("logs"))
    }
}

struct CLIReportOutput: Encodable, Equatable {
    struct ProjectItem: Encodable, Equatable {
        let projectID: UUID
        let name: String
        let colorHex: String
        let seconds: Int
    }

    struct NoteItem: Encodable, Equatable {
        let note: String?
        let seconds: Int

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CLIDynamicKey.self)
            try container.encodeNullable(note, forKey: CLIDynamicKey("note"))
            try container.encode(seconds, forKey: CLIDynamicKey("seconds"))
        }
    }

    let range: CLIRangeInfo
    let totalSeconds: Int
    let projects: [ProjectItem]
    let notes: [NoteItem]

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CLIDynamicKey.self)
        try range.encode(into: &container)
        try container.encode(totalSeconds, forKey: CLIDynamicKey("totalSeconds"))
        try container.encode(projects, forKey: CLIDynamicKey("projects"))
        try container.encode(notes, forKey: CLIDynamicKey("notes"))
    }
}

struct CLIDoctorOutput: Encodable, Equatable {
    let executablePath: String
    let bundlePath: String
    let bundleIdentifier: String?
    let homeDirectory: String
    let sandboxContainerID: String?
    let storePath: String
    let storeExists: Bool
    let lastHeartbeat: Date?
    var storeOpened = false
    var storeError: String?
    var projectCount: Int?
    var timeLogCount: Int?

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CLIDynamicKey.self)
        try container.encode(executablePath, forKey: CLIDynamicKey("executablePath"))
        try container.encode(bundlePath, forKey: CLIDynamicKey("bundlePath"))
        try container.encodeNullable(bundleIdentifier, forKey: CLIDynamicKey("bundleIdentifier"))
        try container.encode(homeDirectory, forKey: CLIDynamicKey("homeDirectory"))
        try container.encodeNullable(sandboxContainerID, forKey: CLIDynamicKey("sandboxContainerID"))
        try container.encode(storePath, forKey: CLIDynamicKey("storePath"))
        try container.encode(storeExists, forKey: CLIDynamicKey("storeExists"))
        try container.encodeNullable(lastHeartbeat, forKey: CLIDynamicKey("lastHeartbeat"))
        try container.encode(storeOpened, forKey: CLIDynamicKey("storeOpened"))
        try container.encodeNullable(storeError, forKey: CLIDynamicKey("storeError"))
        try container.encodeNullable(projectCount, forKey: CLIDynamicKey("projectCount"))
        try container.encodeNullable(timeLogCount, forKey: CLIDynamicKey("timeLogCount"))
    }
}

/// CLI 出力用の JSON エンコーダ。
enum CLIJSON {
    /// 時刻は JST のオフセット付き ISO 8601（秒精度）で書く。
    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(format(date))
        }
        return try encoder.encode(value)
    }

    static func format(_ date: Date) -> String {
        date.formatted(
            Date.ISO8601FormatStyle(timeZoneSeparator: .colon, timeZone: Calendar.jst.timeZone)
        )
    }

    /// 秒数を整数に丸める。
    static func seconds(_ interval: TimeInterval) -> Int {
        Int(interval.rounded())
    }
}
