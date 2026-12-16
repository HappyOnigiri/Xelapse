import AppKit
import SwiftUI
import Testing
@testable import TimeTracker

@MainActor
struct MainTabCursorTests {
    @available(macOS 26.0, *)
    @Test
    func tracksNativeToolbarTabItem() async throws {
        let content = TabView {
            Text("Page A").tabItem { Label("Tab A", systemImage: "calendar") }
            Text("Page B").tabItem { Label("Tab B", systemImage: "star") }
        }
        .background { MainTabCursor().frame(width: 0, height: 0) }

        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 720, height: 460),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.contentViewController = NSHostingController(rootView: content)
        window.contentView?.layoutSubtreeIfNeeded()
        // SwiftUI がホストウィンドウへツールバー項目を追加するまで待つ。
        for _ in 0..<20 where window.toolbar?.items.isEmpty != false {
            try await Task.sleep(for: .milliseconds(10))
        }
        let toolbarView = try #require(window.toolbar?.items.first?.view)
        window.contentView?.layoutSubtreeIfNeeded()
        #expect(toolbarView.trackingAreas.contains { $0.owner is MainTabCursor.CursorView })
    }
}
