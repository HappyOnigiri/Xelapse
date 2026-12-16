import AppKit
import SwiftData
import SwiftUI
import Testing
@testable import TimeTracker

@MainActor
struct MonthTimelineInteractionTests {
    @Test
    func clickAnchorsEditorToTheClickedBlock() throws {
        let calendar = Calendar.current
        let month = try #require(calendar.date(from: DateComponents(year: 2026, month: 7, day: 1)))
        let start = try #require(calendar.date(bySettingHour: 2, minute: 0, second: 0, of: month))
        let end = start.addingTimeInterval(3600)
        let store = try ModelContainer(
            for: Project.self, TimeLog.self, WorkNote.self, ActiveSession.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let project = Project(name: "Timeline click")
        let log = TimeLog(project: project, startDate: start, endDate: end)
        store.mainContext.insert(project)
        store.mainContext.insert(log)
        try store.mainContext.save()

        let pointsPerHour: CGFloat = 48
        let content = MonthTimelineView(
            month: month, logs: [log], projects: [project], activeSessions: [],
            pointsPerHour: .constant(pointsPerHour),
            onAddLog: { _, _, _ in }
        )
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 720, height: 460),
            styleMask: .borderless, backing: .buffered, defer: false
        )
        let host = NSHostingView(rootView: content.modelContainer(store))
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let horizontal = content.contentPadding + content.dayGutter + content.xPos(start, dayStart: month)
        let vertical = content.contentPadding + content.headerHeight + content.rowSpacing
        let point = CGPoint(
            x: horizontal + pointsPerHour / 4,
            y: host.bounds.height - vertical - (content.laneHeight - content.laneGap) / 2
        )
        let receiver = try #require(host.hitTest(point) as? TimelineRowInteraction.MouseView)
        let popover = RecordingPopover()
        receiver.editorPopover = popover
        let down = try mouseEvent(.leftMouseDown, at: point, in: window)
        receiver.mouseDown(with: down)
        receiver.mouseUp(with: try mouseEvent(.leftMouseUp, at: point, in: window))
        try expectAnchor(popover, at: CGPoint(x: point.x, y: point.y - (content.laneHeight - content.laneGap) / 2))

        try expectMenu([L10n.string("削除", locale: .current)], at: point, from: receiver, in: window)
        let blankPoint = CGPoint(x: horizontal + 2 * pointsPerHour, y: point.y)
        #expect(host.hitTest(blankPoint) === receiver)
        try expectMenu([L10n.string("追加", locale: .current), project.name], at: blankPoint, from: receiver, in: window)

        let destination = CGPoint(x: point.x + pointsPerHour, y: point.y - content.laneHeight - content.rowSpacing)
        popover.anchorInWindow = nil
        try drag(receiver, from: down, to: destination, in: window)
        let nextDay = try #require(calendar.date(byAdding: .day, value: 1, to: start))
        #expect(log.startDate == nextDay.addingTimeInterval(3600))
        #expect(log.endDate == nextDay.addingTimeInterval(7200))
        #expect(popover.anchorInWindow == nil)
    }

    private final class RecordingPopover: NSPopover {
        var anchorInWindow: CGRect?
        var edge: NSRectEdge?

        override func show(relativeTo rect: NSRect, of view: NSView, preferredEdge: NSRectEdge) {
            anchorInWindow = view.convert(rect, to: nil)
            edge = preferredEdge
        }
    }

    private func expectAnchor(_ popover: RecordingPopover, at point: CGPoint) throws {
        let anchor = try #require(popover.anchorInWindow)
        #expect(anchor.width == 1 && anchor.height == 1)
        #expect(abs(anchor.midX - point.x) < 0.5)
        #expect(abs(anchor.minY - point.y) < 0.5)
        #expect(popover.edge == .maxY)
        #expect(popover.contentSize.width == 300 && popover.contentSize.height > 0)
    }

    private func expectMenu(
        _ labels: [String], at point: CGPoint, from receiver: TimelineRowInteraction.MouseView, in window: NSWindow
    ) throws {
        let click = try mouseEvent(.rightMouseDown, at: point, in: window)
        #expect(receiver.menu(for: click)?.items.map(\.title) == labels)
    }

    private func drag(
        _ receiver: TimelineRowInteraction.MouseView, from down: NSEvent, to destination: CGPoint, in window: NSWindow
    ) throws {
        receiver.mouseDown(with: down)
        receiver.mouseDragged(with: try mouseEvent(.leftMouseDragged, at: destination, in: window))
        receiver.mouseUp(with: try mouseEvent(.leftMouseUp, at: destination, in: window))
    }

    private func mouseEvent(_ type: NSEvent.EventType, at point: CGPoint, in window: NSWindow) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 0
        ))
    }
}
