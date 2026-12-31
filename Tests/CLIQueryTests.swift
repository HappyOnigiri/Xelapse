import Foundation
import SwiftData
import Testing
@testable import TimeTracker

// ModelContainer を共有するため直列実行。CLIRunner は実ストアを開くためテストから呼ばない。
@MainActor
@Suite(.serialized)
struct CLIQueryTests {
    /// JST の日時。
    private func jst(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        Calendar.jst.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func range(_ from: String, _ to: String) throws -> CLIDateRange {
        let arguments = CLIDayRangeArguments(from: CLIDay.parse(from), to: CLIDay.parse(to))
        return try arguments.resolve(now: jst(2030, 1, 1)).get()
    }

    @Test("projects は sortOrder 順で、計測中かを返す")
    func projectsListsInOrder() throws {
        let context = try TestSupport.makeContext()
        let second = Project(name: "B", colorHex: "#00FF00", sortOrder: 1)
        let first = Project(name: "A", colorHex: "#FF0000", sortOrder: 0)
        context.insert(second)
        context.insert(first)
        context.insert(TimeLog(project: second, startDate: jst(2025, 1, 10, 9)))
        try context.save()

        let output = try CLIQuery.projects(in: context)
        #expect(output.projects.map(\.name) == ["A", "B"])
        #expect(output.projects.map(\.isRunning) == [false, true])
        #expect(output.projects[0].colorHex == "#FF0000")
    }

    @Test("status は終了時刻のないログを計測中として返し、lastHeartbeat を併記する")
    func statusReturnsOpenLogs() throws {
        let context = try TestSupport.makeContext()
        let project = Project(name: "A")
        context.insert(project)
        context.insert(TimeLog(project: project, startDate: jst(2025, 1, 10, 8), endDate: jst(2025, 1, 10, 9)))
        context.insert(TimeLog(project: project, startDate: jst(2025, 1, 10, 10), notes: ["設計"]))
        try context.save()

        let now = jst(2025, 1, 10, 10, 30)
        let heartbeat = jst(2025, 1, 10, 10, 29)
        let output = try CLIQuery.status(in: context, now: now, lastHeartbeat: heartbeat)
        #expect(output.running.count == 1)
        #expect(output.running[0].projectName == "A")
        #expect(output.running[0].startDate == jst(2025, 1, 10, 10))
        #expect(output.running[0].elapsedSeconds == 1800)
        #expect(output.running[0].notes == ["設計"])
        #expect(output.lastHeartbeat == heartbeat)

        let idle = try CLIQuery.status(in: try TestSupport.makeContext(), now: now, lastHeartbeat: nil)
        #expect(idle.running.isEmpty)
    }

    @Test("logs は期間と重なるログを切り出さずに返し、期間内の秒数を併記する")
    func logsClipToRange() throws {
        let context = try TestSupport.makeContext()
        let project = Project(name: "A")
        context.insert(project)
        // 1/9 23:00〜1/10 01:00（JST）。1/10 の範囲内は 1 時間。
        context.insert(TimeLog(project: project, startDate: jst(2025, 1, 9, 23), endDate: jst(2025, 1, 10, 1)))
        // 1/10 22:00〜計測中。now = 1/11 00:30 のため 1/10 の範囲内は 2 時間。
        context.insert(TimeLog(project: project, startDate: jst(2025, 1, 10, 22)))
        // 範囲外。
        context.insert(TimeLog(project: project, startDate: jst(2025, 1, 8, 9), endDate: jst(2025, 1, 8, 10)))
        try context.save()

        let now = jst(2025, 1, 11, 0, 30)
        let output = try CLIQuery.logs(in: context, range: try range("2025-01-10", "2025-01-10"), now: now)
        #expect(output.logs.count == 2)
        #expect(output.logs[0].startDate == jst(2025, 1, 9, 23))
        #expect(output.logs[0].durationSeconds == 7200)
        #expect(output.logs[0].secondsInRange == 3600)
        #expect(output.logs[1].endDate == nil)
        #expect(output.logs[1].isRunning)
        #expect(output.logs[1].durationSeconds == 9000)
        #expect(output.logs[1].secondsInRange == 7200)
        #expect(output.range.from == "2025-01-10")
        #expect(output.range.rangeStart == jst(2025, 1, 10))
        #expect(output.range.rangeEnd == jst(2025, 1, 11))
    }

    @Test("日付境界は実行環境ではなく JST で区切る")
    func usesJSTDayBoundaries() throws {
        let context = try TestSupport.makeContext()
        let project = Project(name: "A")
        context.insert(project)
        // UTC では 1/10 15:30〜16:30 だが、JST では 1/11 00:30〜01:30。
        context.insert(TimeLog(project: project, startDate: TestSupport.date(2025, 1, 10, 15, 30),
                               endDate: TestSupport.date(2025, 1, 10, 16, 30)))
        try context.save()

        let now = jst(2025, 2, 1)
        #expect(try CLIQuery.logs(in: context, range: try range("2025-01-10", "2025-01-10"), now: now).logs.isEmpty)
        #expect(try CLIQuery.logs(in: context, range: try range("2025-01-11", "2025-01-11"), now: now).logs.count == 1)
    }

    @Test("report はプロジェクト別と作業内容別の合計を返す")
    func reportTotals() throws {
        let context = try TestSupport.makeContext()
        let projectA = Project(name: "A", colorHex: "#FF0000")
        let projectB = Project(name: "B", colorHex: "#00FF00", sortOrder: 1)
        context.insert(projectA)
        context.insert(projectB)
        context.insert(TimeLog(project: projectA, startDate: jst(2025, 1, 10, 9), endDate: jst(2025, 1, 10, 11),
                               notes: ["設計", "レビュー"]))
        context.insert(TimeLog(project: projectB, startDate: jst(2025, 1, 10, 23), endDate: jst(2025, 1, 11, 1)))
        try context.save()

        let output = try CLIQuery.report(
            in: context, range: try range("2025-01-10", "2025-01-10"), now: jst(2025, 2, 1)
        )
        #expect(output.totalSeconds == 10800)
        #expect(output.projects.map(\.name) == ["A", "B"])
        #expect(output.projects.map(\.seconds) == [7200, 3600])
        let notes = Dictionary(uniqueKeysWithValues: output.notes.map { ($0.note ?? "<none>", $0.seconds) })
        #expect(notes == ["設計": 3600, "レビュー": 3600, "<none>": 3600])
    }

    @Test("問い合わせはストアに変更を残さない")
    func queriesDoNotModifyContext() throws {
        let context = try TestSupport.makeContext()
        let project = Project(name: "A")
        context.insert(project)
        context.insert(TimeLog(project: project, startDate: jst(2025, 1, 10, 9)))
        try context.save()

        let now = jst(2025, 1, 10, 10)
        _ = try CLIQuery.projects(in: context)
        _ = try CLIQuery.status(in: context, now: now, lastHeartbeat: nil)
        _ = try CLIQuery.logs(in: context, range: try range("2025-01-10", "2025-01-10"), now: now)
        _ = try CLIQuery.report(in: context, range: try range("2025-01-10", "2025-01-10"), now: now)
        #expect(!context.hasChanges)
        #expect(try context.fetch(FetchDescriptor<TimeLog>()).allSatisfy { $0.endDate == nil })
    }
}

// ModelContainer を共有するため、CLIQueryTests の直列実行に含める。
extension CLIQueryTests {
    private func dailyCSV(
        _ context: ModelContext, _ from: String, _ to: String,
        project: String? = nil, now: Date? = nil, language: String = "en"
    ) throws -> String {
        try CLIQuery.dailyCSV(
            in: context, range: try range(from, to), project: project,
            now: now ?? jst(2025, 2, 1), locale: Locale(identifier: language)
        )
    }

    /// 日またぎ・計測中・プロジェクトなし・作業内容の重複を含むデータ。
    private func insertDailyLogs(in context: ModelContext) throws -> Project {
        let projectA = Project(name: "A")
        let projectB = Project(name: "B", sortOrder: 1)
        context.insert(projectA)
        context.insert(projectB)
        context.insert(TimeLog(project: projectA, startDate: jst(2025, 1, 9, 23), endDate: jst(2025, 1, 10, 1, 30),
                               notes: ["設計"]))
        context.insert(TimeLog(project: projectA, startDate: jst(2025, 1, 10, 9), endDate: jst(2025, 1, 10, 10),
                               notes: ["設計", "実装"]))
        context.insert(TimeLog(project: projectB, startDate: jst(2025, 1, 10, 11), endDate: jst(2025, 1, 10, 13),
                               notes: ["会議"]))
        context.insert(TimeLog(project: nil, startDate: jst(2025, 1, 10, 14), endDate: jst(2025, 1, 10, 14, 15)))
        context.insert(TimeLog(project: projectA, startDate: jst(2025, 1, 12, 8), notes: ["調査"]))
        try context.save()
        return projectA
    }

    @Test("daily-csv は日またぎを分割し、稼働のない日と計測中の記録も出す")
    func dailyCSVRows() throws {
        let context = try TestSupport.makeContext()
        _ = try insertDailyLogs(in: context)
        let now = jst(2025, 1, 12, 8, 45)

        let csv = try dailyCSV(context, "2025-01-09", "2025-01-12", now: now)
        #expect(csv == """
        date,duration_hours,notes
        2025-01-09,1.00,設計
        2025-01-10,4.75,"設計,実装,会議"
        2025-01-11,0.00,
        2025-01-12,0.75,調査

        """)
        #expect(csv.hasSuffix("\n") && !csv.hasSuffix("\n\n"))
        #expect(!context.hasChanges)
    }

    @Test("daily-csv は名前と UUID で絞り込み、UUID の一致を名前より優先する")
    func dailyCSVFiltersByProject() throws {
        let context = try TestSupport.makeContext()
        let project = try insertDailyLogs(in: context)
        // 名前が別のプロジェクトの UUID と同じでも、UUID の一致を採る。
        context.insert(Project(name: project.id.uuidString, sortOrder: 2))
        try context.save()

        let expected = "date,duration_hours,notes\n2025-01-10,2.50,\"設計,実装\"\n"
        for text in ["A", project.id.uuidString, project.id.uuidString.lowercased()] {
            #expect(try dailyCSV(context, "2025-01-10", "2025-01-10", project: text) == expected, "\(text)")
        }
        #expect(!context.hasChanges)
    }

    @Test("daily-csv は画面の日付別 CSV と一致する", arguments: [false, true])
    func dailyCSVMatchesDashboard(filtersProject: Bool) throws {
        let context = try TestSupport.makeContext()
        let project = try insertDailyLogs(in: context)
        let now = jst(2025, 1, 12, 8, 45)
        let report = DashboardReport(
            logs: try context.fetch(FetchDescriptor<TimeLog>()),
            projectID: filtersProject ? project.id : nil,
            period: .month, selectedDate: jst(2025, 1, 1), now: now, calendar: .jst
        )
        let expected = CSVExporter.makeDailyWorkCSV(
            summaries: report.dailyWorkSummaries, calendar: .jst, locale: Locale(identifier: "ja")
        )
        let csv = try dailyCSV(
            context, "2025-01-01", "2025-01-31",
            project: filtersProject ? "A" : nil, now: now, language: "ja"
        )
        #expect(csv == expected)
        #expect(csv.split(separator: "\n").count == 32)
    }

    @Test("daily-csv は該当しないプロジェクトを誤りにする")
    func dailyCSVRejectsUnknownProject() throws {
        let context = try TestSupport.makeContext()
        _ = try insertDailyLogs(in: context)
        // 名前は完全一致で探すため、大文字小文字の違いも該当なしになる。
        for text in ["a", "None", UUID().uuidString] {
            let error = #expect(throws: CLIUsageError.self) {
                try dailyCSV(context, "2025-01-10", "2025-01-10", project: text)
            }
            #expect(error?.message.contains("'\(text)'") == true)
        }
    }

    @Test("daily-csv は同名のプロジェクトが複数あると候補の UUID を示して誤りにする")
    func dailyCSVRejectsAmbiguousName() throws {
        let context = try TestSupport.makeContext()
        let first = try insertDailyLogs(in: context)
        let second = Project(name: "A", sortOrder: 2)
        context.insert(second)
        try context.save()

        let error = #expect(throws: CLIUsageError.self) {
            try dailyCSV(context, "2025-01-10", "2025-01-10", project: "A")
        }
        #expect(error?.message.contains("\(first.id.uuidString), \(second.id.uuidString)") == true)
        #expect(try dailyCSV(context, "2025-01-10", "2025-01-10", project: second.id.uuidString)
            == "date,duration_hours,notes\n2025-01-10,0.00,\n")
    }

    @Test("daily-csv は同じ UUID のプロジェクトが複数あると、名前と UUID のどちらの指定も誤りにする")
    func dailyCSVRejectsSharedUUID() throws {
        let context = try TestSupport.makeContext()
        let first = try insertDailyLogs(in: context)
        let second = Project(name: "C", sortOrder: 2)
        second.id = first.id
        context.insert(second)
        try context.save()

        for text in ["A", "C", first.id.uuidString] {
            let error = #expect(throws: CLIUsageError.self) {
                try dailyCSV(context, "2025-01-10", "2025-01-10", project: text)
            }
            #expect(error?.message.contains("share the UUID \(first.id.uuidString)") == true, "\(text)")
        }
        #expect(try dailyCSV(context, "2025-01-10", "2025-01-10", project: "B")
            == "date,duration_hours,notes\n2025-01-10,2.00,会議\n")
    }

    @Test("daily-csv のヘッダーは表示言語に合わせる", arguments: [
        ("en", "date,duration_hours,notes"),
        ("ja", "日付,稼働時間(H),作業内容"),
        ("zh-Hans", "日期,时长（小时）,工作内容")
    ])
    func dailyCSVHeader(language: String, header: String) throws {
        let context = try TestSupport.makeContext()
        #expect(try dailyCSV(context, "2025-01-10", "2025-01-10", language: language)
            == "\(header)\n2025-01-10,0.00,\n")
    }
}

struct CLIOutputTests {
    private func object(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test("時刻は JST のオフセット付き ISO 8601 で書く")
    func formatsDatesInJST() {
        #expect(CLIJSON.format(TestSupport.date(2025, 1, 10, 0, 0)) == "2025-01-10T09:00:00+09:00")
    }

    @Test("値の無い nullable 項目は省かず null を書く")
    func encodesExplicitNulls() throws {
        let status = try object(CLIJSON.encode(CLIStatusOutput(now: Date(), lastHeartbeat: nil, running: [])))
        #expect(status["lastHeartbeat"] is NSNull)

        let note = CLIReportOutput.NoteItem(note: nil, seconds: 60)
        let noteObject = try object(CLIJSON.encode(note))
        #expect(noteObject["note"] is NSNull)

        let log = CLILogsOutput.Item(
            id: UUID(), projectID: nil, projectName: nil, startDate: Date(), endDate: nil,
            durationSeconds: 0, secondsInRange: 0, notes: []
        )
        let logObject = try object(CLIJSON.encode(log))
        #expect(logObject["endDate"] is NSNull)
        #expect(logObject["projectID"] is NSNull)
        #expect(logObject["isRunning"] as? Bool == true)
    }

    /// 出力のキーを、ヘルプのフィールド名と同じ `name` / `name[].child` の形で集める。
    private func fieldNames(_ object: [String: Any]) -> Set<String> {
        var names = Set<String>()
        for (key, value) in object {
            names.insert(key)
            if let first = (value as? [[String: Any]])?.first {
                names.formUnion(first.keys.map { "\(key)[].\($0)" })
            }
        }
        return names
    }

    @Test("JSON 出力のキーは配列の要素と doctor を含めてヘルプのフィールド定義と一致する")
    func keysMatchHelpFields() throws {
        let now = Date()
        let range = try CLIDayRangeArguments(from: CLIDay(year: 2025, month: 1, day: 1)).resolve(now: now).get()
        let projects = CLIProjectsOutput(projects: [
            .init(id: UUID(), name: "A", colorHex: "#FF0000", sortOrder: 0, createdAt: now, isRunning: false)
        ])
        let status = CLIStatusOutput(now: now, lastHeartbeat: nil, running: [
            .init(logID: UUID(), projectID: nil, projectName: nil, colorHex: nil, startDate: now,
                  elapsedSeconds: 0, notes: [])
        ])
        let logs = CLILogsOutput(range: CLIRangeInfo(range, now: now), logs: [
            .init(id: UUID(), projectID: nil, projectName: nil, startDate: now, endDate: nil,
                  durationSeconds: 0, secondsInRange: 0, notes: [])
        ])
        let report = CLIReportOutput(
            range: CLIRangeInfo(range, now: now), totalSeconds: 0,
            projects: [.init(projectID: UUID(), name: "A", colorHex: "#FF0000", seconds: 0)],
            notes: [.init(note: nil, seconds: 0)]
        )
        let doctor = CLIDoctorOutput(
            executablePath: "", bundlePath: "", bundleIdentifier: nil, homeDirectory: "",
            sandboxContainerID: nil, storePath: "", storeExists: false, lastHeartbeat: nil
        )
        let cases: [(CLISubcommand, Data)] = [
            (.projects, try CLIJSON.encode(projects)),
            (.status, try CLIJSON.encode(status)),
            (.logs, try CLIJSON.encode(logs)),
            (.report, try CLIJSON.encode(report)),
            (.doctor, try CLIJSON.encode(doctor))
        ]
        #expect(cases.map(\.0) == CLISubcommand.allCases.filter { $0.outputFormat == .json })
        for (subcommand, data) in cases {
            let documented = Set(subcommand.outputFields.map(\.name))
            #expect(fieldNames(try object(data)) == documented, "\(subcommand)")
        }
    }
}
