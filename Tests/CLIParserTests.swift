import Foundation
import Testing
@testable import TimeTracker

struct CLIParserTests {
    @Test("サブコマンドでもヘルプでもない第 1 引数は GUI 起動に回す")
    func unknownFirstArgumentIsNotCLI() {
        #expect(CLIParser.parse([]) == nil)
        #expect(CLIParser.parse(["-NSDocumentRevisionsDebugMode", "YES"]) == nil)
        #expect(CLIParser.parse(["-ApplePersistenceIgnoreState", "YES"]) == nil)
        #expect(CLIParser.parse(["stat"]) == nil)
    }

    @Test("help / --help / -h は全体のヘルプになる")
    func helpWordsShowGeneralHelp() {
        for word in ["help", "--help", "-h"] {
            #expect(CLIParser.parse([word]) == .help(nil))
        }
    }

    @Test("サブコマンドごとのヘルプを help <subcommand> と <subcommand> --help で求められる")
    func subcommandHelp() {
        for subcommand in CLISubcommand.allCases {
            #expect(CLIParser.parse(["help", subcommand.rawValue]) == .help(subcommand))
            #expect(CLIParser.parse([subcommand.rawValue, "--help"]) == .help(subcommand))
            #expect(CLIParser.parse([subcommand.rawValue, "-h"]) == .help(subcommand))
        }
        #expect(CLIParser.parse(["logs", "--from", "2025-01-01", "--help"]) == .help(.logs))
    }

    @Test("help に未知のサブコマンドや余分な引数を渡すと誤りになる")
    func helpWithInvalidTopic() {
        guard case .usageError(_, nil) = CLIParser.parse(["help", "nope"]) else {
            Issue.record("未知のサブコマンドが誤りにならない")
            return
        }
        guard case .usageError(_, .logs) = CLIParser.parse(["help", "logs", "extra"]) else {
            Issue.record("余分な引数が誤りにならない")
            return
        }
    }

    @Test("オプションのないサブコマンドを解析する")
    func simpleSubcommands() {
        #expect(CLIParser.parse(["projects"]) == .run(.projects))
        #expect(CLIParser.parse(["status"]) == .run(.status))
        #expect(CLIParser.parse(["doctor"]) == .run(.doctor))
    }

    @Test("日付オプションは空白区切りと = 区切りの両方を受け付ける")
    func dateOptions() {
        let expected = CLIDayRangeArguments(
            from: CLIDay(year: 2025, month: 1, day: 1),
            to: CLIDay(year: 2025, month: 1, day: 31)
        )
        #expect(CLIParser.parse(["logs", "--from", "2025-01-01", "--to", "2025-01-31"]) == .run(.logs(expected)))
        #expect(CLIParser.parse(["report", "--from=2025-01-01", "--to=2025-01-31"]) == .run(.report(expected)))
        #expect(CLIParser.parse(["logs"]) == .run(.logs(CLIDayRangeArguments())))
    }

    @Test("daily-csv は期間とプロジェクトの指定を解析する")
    func dailyCSVOptions() {
        let days = CLIDayRangeArguments(
            from: CLIDay(year: 2025, month: 1, day: 1),
            to: CLIDay(year: 2025, month: 1, day: 31)
        )
        #expect(CLIParser.parse(["daily-csv"]) == .run(.dailyCSV(CLIDailyCSVArguments())))
        #expect(CLIParser.parse(["daily-csv", "--from", "2025-01-01", "--to", "2025-01-31", "--project", "A B"])
            == .run(.dailyCSV(CLIDailyCSVArguments(days: days, project: "A B"))))
        #expect(CLIParser.parse(["daily-csv", "--project=A=B"])
            == .run(.dailyCSV(CLIDailyCSVArguments(project: "A=B"))))
    }

    @Test("誤った引数は該当サブコマンドの使い方つきの誤りになる", arguments: [
        ["logs", "--from"],
        ["logs", "--from", "2025-1-1"],
        ["logs", "--from", "2025-02-30"],
        ["logs", "--to", "2025-13-01"],
        ["logs", "--from", "2025-01-02", "--to", "2025-01-01"],
        ["logs", "--from", "2025-01-01", "--from", "2025-01-02"],
        ["logs", "--project", "A"],
        ["logs", "extra"],
        ["daily-csv", "--project"],
        ["daily-csv", "--project", ""],
        ["daily-csv", "--project="],
        ["daily-csv", "--project", " "],
        ["daily-csv", "--project", "A", "--project", "B"],
        ["daily-csv", "--from", "2025-01-02", "--to", "2025-01-01"],
        ["projects", "--from", "2025-01-01"],
        ["status", "now"]
    ])
    func invalidArguments(_ arguments: [String]) {
        guard case let .usageError(_, subcommand) = CLIParser.parse(arguments) else {
            Issue.record("誤りにならない: \(arguments)")
            return
        }
        #expect(subcommand?.rawValue == arguments[0])
    }

    @Test("YYYY-MM-DD を厳密に解釈する")
    func strictDayParsing() {
        #expect(CLIDay.parse("2024-02-29") == CLIDay(year: 2024, month: 2, day: 29))
        #expect(CLIDay.parse("2025-02-29") == nil)
        #expect(CLIDay.parse("2025-00-10") == nil)
        #expect(CLIDay.parse("２０２５-01-01") == nil)
        #expect(CLIDay.parse("2025/01/01") == nil)
        #expect(CLIDay.parse("") == nil)
    }

    @Test("翌日の境界は夏時間の切り替え日でも翌日の 0:00 になる")
    func nextStartDateAcrossDaylightSaving() {
        // 1948-05-02 は日本の夏時間が始まった日で、その日の始まりが 1:00 になる。
        for (day, next) in [
            (CLIDay(year: 1948, month: 5, day: 1), CLIDay(year: 1948, month: 5, day: 2)),
            (CLIDay(year: 1948, month: 5, day: 2), CLIDay(year: 1948, month: 5, day: 3)),
            (CLIDay(year: 2025, month: 1, day: 10), CLIDay(year: 2025, month: 1, day: 11))
        ] {
            #expect(day.nextStartDate == next.startDate, "\(day)")
        }
    }

    @Test("省略した日付は JST の今日から補う")
    func resolvesDefaults() throws {
        // 2025-01-10 15:30 UTC は JST で 2025-01-11 00:30。
        let now = TestSupport.date(2025, 1, 10, 15, 30)
        let today = CLIDay(year: 2025, month: 1, day: 11)

        let both = try CLIDayRangeArguments().resolve(now: now).get()
        #expect(both.fromDay == today && both.toDay == today)
        #expect(both.range.lowerBound == TestSupport.date(2025, 1, 10, 15, 0))
        #expect(both.range.upperBound == TestSupport.date(2025, 1, 11, 15, 0))

        let fromOnly = try CLIDayRangeArguments(from: CLIDay(year: 2025, month: 1, day: 1)).resolve(now: now).get()
        #expect(fromOnly.toDay == today)

        let toOnly = try CLIDayRangeArguments(to: CLIDay(year: 2025, month: 1, day: 5)).resolve(now: now).get()
        #expect(toOnly.fromDay == CLIDay(year: 2025, month: 1, day: 5))

        let future = CLIDayRangeArguments(from: CLIDay(year: 2025, month: 2, day: 1)).resolve(now: now)
        guard case .failure = future else {
            Issue.record("今日より後の --from だけの指定が誤りにならない")
            return
        }
    }
}

struct CLIHelpTests {
    @Test("全体のヘルプに全サブコマンドと終了コードが載る")
    func generalHelpListsEverything() {
        let help = CLIHelp.general()
        for subcommand in CLISubcommand.allCases {
            #expect(help.contains("  \(subcommand.rawValue) "))
            #expect(help.contains(subcommand.summary))
        }
        for code in CLIExitCode.allCases {
            #expect(help.contains("\(code.rawValue)  \(code.description)"))
        }
        #expect(help.contains("Read-only"))
        #expect(help.contains("Asia/Tokyo"))
    }

    @Test("サブコマンドのヘルプにオプション・出力フィールド・例が定義どおり載る")
    func subcommandHelpMatchesDefinitions() {
        for subcommand in CLISubcommand.allCases {
            let help = CLIHelp.subcommand(subcommand)
            #expect(help.contains(subcommand.usage))
            for option in subcommand.options {
                #expect(help.contains("\(option.name) \(option.valueName)"))
                #expect(help.contains(option.description))
            }
            for field in subcommand.outputFields {
                #expect(help.contains("\(field.name)  \(field.type)"))
            }
            for example in subcommand.examples {
                #expect(help.contains(example))
                // 例自体が解析を通ること。
                let arguments = example.split(separator: " ").dropFirst().map(String.init)
                #expect(CLIParser.parse(arguments) != nil)
                if case .usageError = CLIParser.parse(arguments) {
                    Issue.record("ヘルプの例が誤りになる: \(example)")
                }
            }
        }
    }

    @Test("status のヘルプは lastHeartbeat が null になりうることを説明する")
    func statusHelpExplainsHeartbeat() {
        let help = CLIHelp.subcommand(.status)
        #expect(help.contains("lastHeartbeat  string|null"))
    }

    @Test("ヘルプの出力の説明はサブコマンドの出力形式に合わせる")
    func helpDescribesOutputFormat() {
        for subcommand in CLISubcommand.allCases {
            let help = CLIHelp.subcommand(subcommand)
            let isCSV = subcommand.outputFormat == .csv
            #expect(help.contains("OUTPUT (CSV") == isCSV, "\(subcommand)")
            #expect(help.contains("OUTPUT (JSON") != isCSV, "\(subcommand)")
            #expect(help.contains("whole seconds") != isCSV, "\(subcommand)")
        }
        #expect(CLISubcommand.allCases.filter { $0.outputFormat == .csv } == [.dailyCSV])
        #expect(CLIHelp.general().contains("except for daily-csv"))
    }

    @Test("daily-csv のヘルプの列は英語のヘッダーと一致する")
    func dailyCSVHelpMatchesHeader() {
        let header = CSVExporter.makeDailyWorkCSV(summaries: [], locale: Locale(identifier: "en"))
        #expect(header == CLISubcommand.dailyCSV.outputFields.map(\.name).joined(separator: ",") + "\n")
    }

    @Test("使い方の誤りにはサブコマンドの使い方が付く")
    func usageErrorText() {
        let text = CLIHelp.usageError(CLIUsageError(message: "boom"), subcommand: .logs)
        #expect(text.contains("xelapse: error: boom"))
        #expect(text.contains(CLISubcommand.logs.usage))
    }
}
