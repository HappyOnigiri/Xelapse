import AppKit
import SwiftData
import SwiftUI

/// 各操作領域を時刻とレーンに対応する位置にレイアウトする。
struct TimelineTrackLayout: Layout {
    struct Origin: LayoutValueKey {
        static let defaultValue = CGPoint.zero
    }

    let size: CGSize

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            let origin = subview[Origin.self]
            subview.place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                          anchor: .topLeading, proposal: .unspecified)
        }
    }
}

// MARK: - 座標変換・表示範囲

extension MonthTimelineView {
    func effectiveEnd(of log: TimeLog) -> Date {
        if let end = log.endDate { return end }
        let dayEnd = dayStart(of: log.startDate).addingTimeInterval(24 * 3600)
        return min(Date(), dayEnd)
    }

    func dayStart(of date: Date) -> Date {
        Calendar.current.startOfDay(for: date)
    }

    func hourOffset(of date: Date, dayStart: Date) -> Double {
        let hours = date.timeIntervalSince(dayStart) / 3600
        return min(24, max(0, hours))
    }

    func xPos(_ date: Date, dayStart: Date) -> CGFloat {
        CGFloat(hourOffset(of: date, dayStart: dayStart) - Double(rangeStartHour)) * pointsPerHour
    }

    func xForHour(_ hour: Int) -> CGFloat {
        CGFloat(hour - rangeStartHour) * pointsPerHour
    }

    var rangeStartHour: Int { 0 }
    var rangeEndHour: Int { 24 }

    var trackWidth: CGFloat {
        CGFloat(rangeEndHour - rangeStartHour) * pointsPerHour
    }
}

// MARK: - 重なりレイアウト（日ごと・貪欲レーン割り当て）

extension MonthTimelineView {
    struct LaidOut {
        let log: TimeLog
        let lane: Int
    }

    struct DayRow {
        let day: Date
        let items: [LaidOut]
        let laneCount: Int
    }

    /// 当月の全日（1 日〜末日）を 0:00 の Date で昇順に並べたもの。
    var monthDays: [Date] {
        let calendar = Calendar.current
        let start = dayStart(of: month)
        guard let range = calendar.range(of: .day, in: .month, for: start) else { return [] }
        return range.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: start) }
    }

    /// 当月の全日を行として返す。稼働がない日も空行として表示する（各日内は重なりをレーン割り当て）。
    var dayRows: [DayRow] {
        let grouped = Dictionary(grouping: logs) { dayStart(of: $0.startDate) }
        return monthDays.map { day in
            laidOut(day: day, logs: grouped[day] ?? [])
        }
    }

    /// 各日付行の上端 Y（コンテンツ座標空間）。ヘッダ＋行間＋各行高さから解析的に算出する。
    var rowYStarts: [CGFloat] {
        var result: [CGFloat] = []
        var top = headerHeight + rowSpacing
        for row in dayRows {
            result.append(top)
            top += CGFloat(row.laneCount) * laneHeight + rowSpacing
        }
        return result
    }

    /// 指定 Y がどの日付行に属するか（上下端はクランプ）。差分用なので共通オフセット誤差は相殺される。
    func rowIndex(atY posY: CGFloat) -> Int {
        let starts = rowYStarts
        guard !starts.isEmpty else { return 0 }
        var idx = 0
        for (index, start) in starts.enumerated() where posY >= start { idx = index }
        return idx
    }

    /// 1 日分の記録を、空いている最初のレーンへ貪欲に割り当てる。
    private func laidOut(day: Date, logs dayLogs: [TimeLog]) -> DayRow {
        let sorted = dayLogs.sorted { $0.startDate < $1.startDate }
        var laneEnds: [Date] = []
        var items: [LaidOut] = []
        for log in sorted {
            if let lane = laneEnds.firstIndex(where: { $0 <= log.startDate }) {
                laneEnds[lane] = effectiveEnd(of: log)
                items.append(LaidOut(log: log, lane: lane))
            } else {
                laneEnds.append(effectiveEnd(of: log))
                items.append(LaidOut(log: log, lane: laneEnds.count - 1))
            }
        }
        return DayRow(day: day, items: items, laneCount: max(1, laneEnds.count))
    }

    // MARK: - 空欄の右クリックメニュー（1 時間ごとのセグメント）

    @ViewBuilder
    func hourSegments(row: DayRow, rowHeight: CGFloat) -> some View {
        ForEach(rangeStartHour..<rangeEndHour, id: \.self) { hour in
            Color.clear
                .frame(width: pointsPerHour, height: rowHeight)
                .contentShape(Rectangle())
                .contextMenu {
                    Section("追加") {
                        ForEach(projects) { project in
                            Button {
                                let cal = Calendar.current
                                let start = cal.date(bySettingHour: hour, minute: 0, second: 0, of: row.day)!
                                let end = start.addingTimeInterval(3600)
                                onAddLog(project, start, end)
                            } label: {
                                Label(project.name, systemImage: "circle.fill")
                                    .foregroundStyle(project.color)
                            }
                        }
                    }
                }
                .layoutValue(key: TimelineTrackLayout.Origin.self, value: CGPoint(x: xForHour(hour), y: 0))
        }
    }
    // MARK: - アクティブ時間背景

    func activeBackground(for day: Date, height: CGFloat) -> some View {
        let dayBegin = dayStart(of: day)
        let dayEnd = dayBegin.addingTimeInterval(24 * 3600)
        let sessions = activeSessions.filter { session in
            let end = session.endDate ?? Date()
            return session.startDate < dayEnd && end > dayBegin
        }
        return ForEach(sessions, id: \.id) { session in
            let clippedStart = max(session.startDate, dayBegin)
            let clippedEnd = min(session.endDate ?? Date(), dayEnd)
            let posX = xPos(clippedStart, dayStart: dayBegin)
            let width = CGFloat(clippedEnd.timeIntervalSince(clippedStart) / 3600) * pointsPerHour
            RoundedRectangle(cornerRadius: 3)
                .fill(activeHighlightColor)
                .frame(width: max(0, width), height: height)
                .offset(x: posX)
                .allowsHitTesting(false)
        }
    }

    // MARK: - ヘルパー

    func blockHelp(log: TimeLog, start: Date, end: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("j:mm")
        let name = log.project?.name ?? L10n.string("（不明）", locale: locale)
        var text: String
        if log.isRunning {
            text = String(
                format: L10n.string("timeline.running_help", locale: locale), locale: locale,
                name, formatter.string(from: start)
            )
        } else {
            let duration = DurationFormatter.string(from: end.timeIntervalSince(start), locale: locale)
            text = String(
                format: L10n.string("timeline.completed_help", locale: locale), locale: locale,
                name, formatter.string(from: start), formatter.string(from: end), duration
            )
        }
        if !log.notes.isEmpty {
            text += "\n" + log.notes.joined(separator: ", ")
        }
        return text
    }

    static func dayLabel(for date: Date, locale: Locale = .current) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("MMMEd")
        return formatter.string(from: date)
    }

    // MARK: - 現在時刻マーカー

    func nowMarker(height: CGFloat) -> some View {
        let markerX = xPos(now, dayStart: dayStart(of: now))
        return Rectangle()
            .fill(Color.red)
            .frame(width: 1.5, height: height)
            .offset(x: markerX - 0.25)
            .allowsHitTesting(false)
    }
}

// MARK: - スナッププレビュー

extension MonthTimelineView {
    struct SnapPreviewGeometry {
        let localX: CGFloat
        let width: CGFloat
    }

    static func snapPreviewGeometry(
        blockX: CGFloat,
        startX: CGFloat,
        endX: CGFloat
    ) -> SnapPreviewGeometry {
        SnapPreviewGeometry(
            localX: startX - blockX,
            width: max(0, endX - startX)
        )
    }

    @ViewBuilder
    func snapPreview(
        localX: CGFloat, width: CGFloat,
        snappedStart: Date, snappedEnd: Date
    ) -> some View {
        let blockH = laneHeight - laneGap

        // overlay の暗黙スタックは子同士を中央揃えで合成するため、Group のままだと
        // ラベルより狭い点線枠が (ラベル幅 - 点線幅) / 2 だけ右へ押し出される。
        // 明示的な topLeading の ZStack で重ねて防ぐ。
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 5)
                .stroke(Color.accentColor.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                .frame(width: width, height: blockH)
                .offset(x: localX)

            let label = "\(snapTimeString(snappedStart))–\(snapTimeString(snappedEnd))"
            Text(label)
                .font(.caption2.monospacedDigit().bold())
                .foregroundStyle(Color.accentColor)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 3))
                .fixedSize()
                .offset(x: localX, y: -blockH + 2)
        }
        .allowsHitTesting(false)
    }

    private func snapTimeString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("j:mm")
        return formatter.string(from: date)
    }
}

// MARK: - 斜線ハッチングパターン

struct HatchPattern: Shape {
    var spacing: CGFloat = 6

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let count = Int((rect.width + rect.height) / spacing)
        for idx in 0...count {
            let xPos = rect.minX + CGFloat(idx) * spacing
            path.move(to: CGPoint(x: xPos, y: rect.minY))
            path.addLine(to: CGPoint(x: xPos - rect.height, y: rect.maxY))
        }
        return path
    }
}

// MARK: - カーソル

extension View {
    /// ホバー中だけ指定の NSCursor を表示する（離脱時に元へ戻す）。
    func pointerCursor(_ cursor: NSCursor) -> some View {
        onHover { inside in
            if inside {
                cursor.push()
            } else {
                NSCursor.pop()
            }
        }
    }
}
