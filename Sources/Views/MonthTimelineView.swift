import AppKit
import SwiftData
import SwiftUI

/// 1 か月分の記録を「行＝日付・横軸＝時刻」のタイムラインで表示し、
/// ブロックの横ドラッグで移動・左右端でリサイズして編集する画面。
/// 横軸は稼働の有無に関わらず 0〜24 時で固定、行は当月の全日を表示する。
/// 同じ日に時間が重なる記録は複数レーン（行）に分けて表示する。
/// - ブロック中央の横ドラッグ: 開始・終了を一緒に移動。
/// - ブロック左右端の横ドラッグ: 開始/終了のみリサイズ。端の判定幅は最大 8pt で、
///   狭いブロックでは「開始端・中央・終了端」の 3 等分まで縮めて必ずリサイズできるようにする。
/// - タップ: 編集ポップオーバーを開く。
/// - 計測中（`endDate == nil`）のログは読み取り専用（移動・リサイズ・タップすべて無効）。
struct MonthTimelineView: View {
    /// 表示対象の月（その月の 1 日 0:00）。当月の全日を行として描画するために使う。
    let month: Date
    let logs: [TimeLog]
    let projects: [Project]
    let activeSessions: [ActiveSession]
    @Binding var popoverLog: TimeLog?
    let onAddLog: (Project, Date, Date) -> Void

    init(
        month: Date, logs: [TimeLog], projects: [Project],
        activeSessions: [ActiveSession],
        pointsPerHour: Binding<CGFloat>,
        popoverLog: Binding<TimeLog?>,
        onAddLog: @escaping (Project, Date, Date) -> Void
    ) {
        self.month = month
        self.logs = logs
        self.projects = projects
        self.activeSessions = activeSessions
        self._pointsPerHour = pointsPerHour
        self._popoverLog = popoverLog
        self.onAddLog = onAddLog
    }

    @Environment(\.modelContext) var context
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.locale) var locale

    var activeHighlightColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.12)
            : Color.yellow.opacity(0.18)
    }

    /// 1 時間あたりの幅（pt）。横ドラッグの分解能に直結する。
    @Binding var pointsPerHour: CGFloat
    @State private var zoomAnchor: CGFloat = 48
    @State private var isPinching: Bool = false
    @State private var scrollWheelMonitor: Any?

    static let minPointsPerHour: CGFloat = 12
    static let maxPointsPerHour: CGFloat = 480

    static func clampedZoom(_ value: CGFloat) -> CGFloat {
        min(maxPointsPerHour, max(minPointsPerHour, value))
    }

    /// 日付ラベル用の左余白。
    let dayGutter: CGFloat = 96
    /// 1 レーン（1 行）の高さ。
    let laneHeight: CGFloat = 28
    /// レーン間の余白。
    let laneGap: CGFloat = 4
    /// 通常ブロックの視認性とヒット領域を確保する最小幅。実時刻を示す点線プレビューには適用しない。
    /// 3 等分しても開始端・中央・終了端それぞれに 6pt 残る幅にしている。
    let minBlockWidth: CGFloat = 18
    /// 左右端のリサイズ判定に使う幅（pt）の上限。狭いブロックではブロック幅の 1/3 まで縮む。
    let resizeEdgeWidth: CGFloat = 8
    /// ドラッグとみなす最小移動量（pt）。
    let dragThreshold: CGFloat = 4
    /// 確定時のスナップ単位（分）。
    @AppStorage(AppSettingsKey.timelineSnapMinutes)
    var snapMinutes: Int = AppSettingsDefault.timelineSnapMinutes
    @AppStorage(AppSettingsKey.dimBlocksWithoutNotes)
    var dimBlocksWithoutNotes: Bool = AppSettingsDefault.dimBlocksWithoutNotes
    /// リサイズ時の最小計測時間。
    var minDuration: TimeInterval { TimeInterval(snapMinutes * 60) }

    /// 現在時刻マーカーの更新用（60 秒ごと）。
    @State var now = Date()

    @State var dragLogID: UUID?
    @State var dragMode: DragMode = .move
    @State var dragOrigStart: Date = .distantPast
    @State var dragOrigEnd: Date = .distantPast
    @State var dragStart: Date = .distantPast
    @State var dragEnd: Date = .distantPast
    @State var dragDayDelta: Int = 0

    enum DragMode {
        case move, resizeStart, resizeEnd
    }

    /// ヘッダ（時刻目盛り）の高さ。縦方向の行 Y 算出に使う。
    let headerHeight: CGFloat = 14
    /// VStack の行間。縦方向の行 Y 算出に使う（body の spacing と一致させる）。
    let rowSpacing: CGFloat = 10
    /// コンテンツ外周の余白。
    let contentPadding: CGFloat = 12

    private let nowTimer = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    var body: some View {
        ScrollView([.horizontal, .vertical]) {
            LazyVStack(alignment: .leading, spacing: rowSpacing, pinnedViews: [.sectionHeaders]) {
                Section {
                    ForEach(dayRows, id: \.day) { row in
                        dayRow(row)
                    }
                } header: {
                    header
                }
            }
            .padding(contentPadding)
        }
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { value in
                    guard dragLogID == nil else { return }
                    isPinching = true
                    pointsPerHour = Self.clampedZoom(zoomAnchor * value.magnification)
                }
                .onEnded { value in
                    guard dragLogID == nil else { return }
                    pointsPerHour = Self.clampedZoom(zoomAnchor * value.magnification)
                    zoomAnchor = pointsPerHour
                    isPinching = false
                }
        )
        .onAppear {
            if let old = scrollWheelMonitor { NSEvent.removeMonitor(old) }
            scrollWheelMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
                guard event.modifierFlags.contains(.command) else { return event }
                guard !isPinching, dragLogID == nil else { return event }
                guard event.window == NSApp.keyWindow else { return event }
                let sensitivity: CGFloat = event.hasPreciseScrollingDeltas ? 0.005 : 0.05
                let delta = event.scrollingDeltaY * sensitivity
                pointsPerHour = Self.clampedZoom(pointsPerHour * (1 + delta))
                zoomAnchor = pointsPerHour
                return nil
            }
        }
        .onDisappear {
            if let monitor = scrollWheelMonitor {
                NSEvent.removeMonitor(monitor)
                scrollWheelMonitor = nil
            }
        }
        .onReceive(nowTimer) { now = $0 }
        .onChange(of: pointsPerHour) { _, newValue in
            if !isPinching { zoomAnchor = newValue }
        }
    }

    // MARK: - ヘッダ（時刻目盛り）

    private var header: some View {
        let isCurrentMonth = Calendar.current.isDate(month, equalTo: Date(), toGranularity: .month)
        return ZStack(alignment: .topLeading) {
            ForEach(rangeStartHour...rangeEndHour, id: \.self) { hour in
                Text(String(format: "%02d", hour))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .offset(x: dayGutter + xForHour(hour) - 6)
            }
            if isCurrentMonth {
                Rectangle()
                    .fill(Color.red)
                    .frame(width: 1.5, height: 14)
                    .offset(x: dayGutter + xPos(now, dayStart: dayStart(of: now)) - 0.25)
            }
        }
        .frame(width: dayGutter + trackWidth, height: 14, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - 1 日分の行

    private func dayRow(_ row: DayRow) -> some View {
        let rowHeight = CGFloat(row.laneCount) * laneHeight
        // ドラッグ中のブロックを含む行は、はみ出しても他行の上に描くため最前面へ。
        let isDraggingRow = row.items.contains { $0.log.id == dragLogID }
        let isToday = Calendar.current.isDateInToday(row.day)
        let blocks = row.items.map { positionedBlock($0, day: row.day) }
        return HStack(alignment: .top, spacing: 0) {
            Text(MonthTimelineView.dayLabel(for: row.day, locale: locale))
                .font(.callout)
                .fontWeight(isToday ? .bold : .regular)
                .frame(width: dayGutter, height: laneHeight, alignment: .leading)

            TimelineTrackLayout(size: CGSize(width: trackWidth, height: rowHeight)) {
                ForEach(blocks, id: \.item.log.id) { block in
                    blockView(block)
                }
            }
            .background(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    activeBackground(for: row.day, height: rowHeight)
                    gridlines(height: rowHeight)
                }
                .allowsHitTesting(false)
            }
            .overlay(alignment: .topLeading) {
                if isToday {
                    nowMarker(height: rowHeight)
                }
            }
            .overlay { rowInteraction(blocks, day: row.day) }
        }
        .zIndex(isDraggingRow ? 1 : 0)
    }

    private func gridlines(height: CGFloat) -> some View {
        ForEach(rangeStartHour...rangeEndHour, id: \.self) { hour in
            Rectangle()
                .fill(Color.secondary.opacity(0.12))
                .frame(width: 1, height: height)
                .offset(x: xForHour(hour))
        }
    }

}

// MARK: - ブロック描画

extension MonthTimelineView {
    private struct PositionedBlock {
        let item: LaidOut
        let start: Date
        let end: Date
        let frame: CGRect
        let isDragging: Bool
    }

    private func positionedBlock(_ item: LaidOut, day: Date) -> PositionedBlock {
        let log = item.log
        let isDragging = dragLogID == log.id
        let start = isDragging ? dragStart : log.startDate
        let end = isDragging ? dragEnd : effectiveEnd(of: log)

        let anchorDay = isDragging ? dayStart(of: start) : day
        let offsetX = xPos(start, dayStart: anchorDay)
        let width = max(minBlockWidth, CGFloat(end.timeIntervalSince(start) / 3600) * pointsPerHour)
        let baseOffsetY = CGFloat(item.lane) * laneHeight
        let offsetY = (isDragging && dragMode == .move) ? baseOffsetY + rowYDelta(for: day) : baseOffsetY
        let frame = CGRect(x: offsetX, y: offsetY, width: width, height: laneHeight - laneGap)
        return PositionedBlock(item: item, start: start, end: end, frame: frame, isDragging: isDragging)
    }

    private func blockView(_ block: PositionedBlock) -> some View {
        let log = block.item.log
        let content = blockContent(log: log, width: block.frame.width)
            .frame(width: block.frame.width, height: block.frame.height, alignment: .leading)

        return Group {
            if log.isRunning {
                content
            } else {
                content
                    .overlay(alignment: .topLeading) {
                        dragSnapOverlay(isDragging: block.isDragging, blockX: block.frame.minX)
                    }
                    .blockPopover(
                        isPresented: Binding(
                            get: { popoverLog?.id == log.id },
                            set: { if !$0 && popoverLog?.id == log.id { popoverLog = nil } }
                        ),
                        log: log, projects: projects,
                        onSave: { proj, newStart, newEnd, newNotes in
                            TimeLogEditing.update(log, project: proj, start: newStart, end: newEnd,
                                                  notes: newNotes, in: context)
                        },
                        onDelete: { TimeLogEditing.delete($0, in: context) }
                    )
            }
        }
        .layoutValue(key: TimelineTrackLayout.Origin.self, value: block.frame.origin)
        .zIndex(block.isDragging ? 1 : 0)
    }

    private func rowInteraction(_ blocks: [PositionedBlock], day: Date) -> TimelineRowInteraction {
        TimelineRowInteraction(
            blocks: blocks.map { block in
                let log = block.item.log
                let width = block.frame.width
                return TimelineRowInteraction.Block(
                    id: log.id,
                    frame: block.frame,
                    resizeEdge: Self.resizeEdgeInset(blockWidth: width, edgeWidth: resizeEdgeWidth),
                    help: blockHelp(log: log, start: block.start, end: block.end),
                    edit: log.isRunning ? nil : { popoverLog = log },
                    drag: { origin, translation in
                        updateBlockDrag(block.item, day: day, width: width, origin: origin, translation: translation)
                    },
                    endDrag: { commitDrag(for: log) },
                    delete: { TimeLogEditing.delete(log, in: context) }
                )
            },
            dragThreshold: dragThreshold,
            deleteTitle: L10n.string("削除", locale: locale),
            addTitle: L10n.string("追加", locale: locale),
            projects: projects.map { project in
                TimelineRowInteraction.ProjectOption(title: project.name, color: NSColor(project.color)) { offsetX in
                    let hour = rangeStartHour + Int(offsetX / pointsPerHour)
                    guard hour < rangeEndHour,
                          let start = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: day)
                    else { return }
                    onAddLog(project, start, start.addingTimeInterval(3600))
                }
            }
        )
    }

    @ViewBuilder
    func dragSnapOverlay(isDragging: Bool, blockX: CGFloat) -> some View {
        if isDragging {
            let snapped = snappedDragTimes()
            let snapAnchor = dayStart(of: snapped.start)
            let snapX = xPos(snapped.start, dayStart: snapAnchor)
            let snapEndX = xPos(snapped.end, dayStart: snapAnchor)
            let preview = Self.snapPreviewGeometry(
                blockX: blockX, startX: snapX, endX: snapEndX
            )
            snapPreview(
                localX: preview.localX, width: preview.width,
                snappedStart: snapped.start, snappedEnd: snapped.end
            )
        }
    }

    @ViewBuilder
    func blockContent(log: TimeLog, width: CGFloat) -> some View {
        let hasNotes = !log.notes.isEmpty
        let dim = dimBlocksWithoutNotes && !hasNotes && !log.isRunning
        let strokeColor: Color = log.isRunning ? .green
            : dim ? .orange
            : hasNotes ? .white.opacity(0.7) : .white.opacity(0.4)
        let strokeWidth: CGFloat = log.isRunning ? 1.5 : dim ? 1.0 : hasNotes ? 1.0 : 0.5
        let fillOpacity: Double = log.isRunning ? 0.25 : dim ? 0.5 : 0.85
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 5)
                .fill((log.project?.color ?? .gray).opacity(fillOpacity))
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(strokeColor, lineWidth: strokeWidth)
                )

            if dim {
                HatchPattern()
                    .stroke(Color.orange.opacity(0.3), lineWidth: 0.5)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
            }

            if width > 36 {
                Text(
                    log.isRunning
                        ? L10n.string("計測中", locale: locale)
                        : (log.project?.name ?? L10n.string("（不明）", locale: locale))
                )
                    .font(.caption2.bold())
                    .lineLimit(1)
                    .foregroundStyle(log.isRunning ? Color.green : Color.white)
                    .padding(.horizontal, 5)
            }
        }
    }
}

// MARK: - ドラッグ

extension MonthTimelineView {
    func updateBlockDrag(_ item: LaidOut, day: Date, width: CGFloat, origin: CGPoint, translation: CGSize) {
        let log = item.log
        if dragLogID != log.id {
            dragLogID = log.id
            dragMode = modeForStart(startX: origin.x, width: width)
            dragOrigStart = log.startDate
            dragOrigEnd = effectiveEnd(of: log)
        }
        if dragMode == .move, let row = dayRows.firstIndex(where: { $0.day == day }) {
            let startY = rowYStarts[row] + CGFloat(item.lane) * laneHeight + origin.y
            dragDayDelta = rowIndex(atY: startY + translation.height) - row
        } else {
            dragDayDelta = 0
        }
        applyDrag(translationWidth: translation.width, dayDelta: dragDayDelta)
    }

    func rowYDelta(for day: Date) -> CGFloat {
        guard dragDayDelta != 0 else { return 0 }
        let starts = rowYStarts
        guard let origIndex = dayRows.firstIndex(where: { $0.day == day }) else { return 0 }
        let target = min(max(0, origIndex + dragDayDelta), starts.count - 1)
        return starts[target] - starts[origIndex]
    }
}
