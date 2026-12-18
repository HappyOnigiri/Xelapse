import Foundation
import SwiftData

/// CLI の問い合わせ。ModelContext から読むだけで、挿入・変更・保存は一切しない。
@MainActor
enum CLIQuery {
    static func projects(in context: ModelContext) throws -> CLIProjectsOutput {
        let runningIDs = Set(try openLogs(in: context).compactMap { $0.project?.id })
        let projects = try context.fetch(FetchDescriptor<Project>())
            .sorted { ($0.sortOrder, $0.createdAt) < ($1.sortOrder, $1.createdAt) }
        return CLIProjectsOutput(projects: projects.map {
            CLIProjectsOutput.Item(
                id: $0.id, name: $0.name, colorHex: $0.colorHex,
                sortOrder: $0.sortOrder, createdAt: $0.createdAt,
                isRunning: runningIDs.contains($0.id)
            )
        })
    }

    /// 終了時刻のないログを計測中としてそのまま返す。強制終了で閉じられなかったログも含むため、
    /// 呼び出し側が古さを見分けられるよう lastHeartbeat を併記する。
    static func status(in context: ModelContext, now: Date, lastHeartbeat: Date?) throws -> CLIStatusOutput {
        let running = try openLogs(in: context)
            .sorted { $0.startDate < $1.startDate }
            .map {
                CLIStatusOutput.Item(
                    logID: $0.id,
                    projectID: $0.project?.id,
                    projectName: $0.project?.name,
                    colorHex: $0.project?.colorHex,
                    startDate: $0.startDate,
                    elapsedSeconds: CLIJSON.seconds(max(0, $0.duration(asOf: now))),
                    notes: $0.notes
                )
            }
        return CLIStatusOutput(now: now, lastHeartbeat: lastHeartbeat, running: running)
    }

    /// 期間と一部でも重なるログを、開始時刻順に返す。
    static func logs(in context: ModelContext, range: CLIDateRange, now: Date) throws -> CLILogsOutput {
        let bounds = range.range
        let items = try context.fetch(FetchDescriptor<TimeLog>())
            .compactMap { log -> CLILogsOutput.Item? in
                let end = log.endDate ?? now
                let clipped = min(end, bounds.upperBound).timeIntervalSince(max(log.startDate, bounds.lowerBound))
                guard clipped > 0 else { return nil }
                return CLILogsOutput.Item(
                    id: log.id,
                    projectID: log.project?.id,
                    projectName: log.project?.name,
                    startDate: log.startDate,
                    endDate: log.endDate,
                    durationSeconds: CLIJSON.seconds(max(0, log.duration(asOf: now))),
                    secondsInRange: CLIJSON.seconds(clipped),
                    notes: log.notes
                )
            }
            .sorted { $0.startDate < $1.startDate }
        return CLILogsOutput(range: CLIRangeInfo(range, now: now), logs: items)
    }

    /// プロジェクト別・作業内容別の合計。GUI のダッシュボードと同じ集計ロジックを JST で使う。
    static func report(in context: ModelContext, range: CLIDateRange, now: Date) throws -> CLIReportOutput {
        let logs = try context.fetch(FetchDescriptor<TimeLog>())
        let projectTotals = ReportAggregator.projectTotals(logs: logs, in: range.range, now: now, calendar: .jst)
        let noteTotals = ReportAggregator.noteTotals(logs: logs, in: range.range, now: now, calendar: .jst)
        let projects = projectTotals.map {
            CLIReportOutput.ProjectItem(
                projectID: $0.projectID, name: $0.name, colorHex: $0.colorHex,
                seconds: CLIJSON.seconds($0.seconds)
            )
        }
        return CLIReportOutput(
            range: CLIRangeInfo(range, now: now),
            // ヘルプどおり、丸めたあとのプロジェクト別合計の和にする。
            totalSeconds: projects.reduce(0) { $0 + $1.seconds },
            projects: projects,
            notes: noteTotals.map { CLIReportOutput.NoteItem(note: $0.note, seconds: CLIJSON.seconds($0.seconds)) }
        )
    }

    /// オプショナルに対する #Predicate は SwiftData でトラップし得るため、
    /// TimerEngine と同じく全件取得してメモリ上で絞り込む。
    private static func openLogs(in context: ModelContext) throws -> [TimeLog] {
        try context.fetch(FetchDescriptor<TimeLog>()).filter { $0.endDate == nil }
    }
}
