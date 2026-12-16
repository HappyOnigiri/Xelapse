import AppKit
import SwiftUI
import Testing
@testable import TimeTracker

@MainActor
struct PointingHandCursorTests {
    @Test
    func legacyTrackingFollowsButtonBoundsWithoutInterceptingClicks() throws {
        let hostedView = NSHostingView(rootView:
            Button("Action") {}
                .frame(width: 96, height: 28)
                .background { PointingHandTrackingView() }
        )
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 96, height: 28),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = hostedView
        hostedView.layoutSubtreeIfNeeded()

        let cursorView = try #require(trackingView(in: hostedView))
        let area = try #require(cursorView.trackingAreas.first)
        #expect(area.options.contains([.cursorUpdate, .inVisibleRect]))
        #expect(cursorView.visibleRect.size == CGSize(width: 96, height: 28))
        #expect(cursorView.hitTest(NSPoint(x: 48, y: 14)) == nil)
    }

    private func trackingView(in view: NSView) -> PointingHandTrackingView.CursorView? {
        if let cursorView = view as? PointingHandTrackingView.CursorView { return cursorView }
        return view.subviews.lazy.compactMap { trackingView(in: $0) }.first
    }
}
