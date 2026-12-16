import AppKit
import SwiftUI

/// メインウィンドウの TabView がツールバーに描くタブにカーソルを設定する。
struct MainTabCursor: NSViewRepresentable {
    func makeNSView(context: Context) -> CursorView { CursorView() }

    func updateNSView(_ view: CursorView, context: Context) {}

    final class CursorView: NSView {
        private weak var tabView: NSView?
        private var cursorTrackingArea: NSTrackingArea?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            updateTrackingArea()
        }

        override func layout() {
            super.layout()
            updateTrackingArea()
        }

        override func cursorUpdate(with event: NSEvent) {
            NSCursor.pointingHand.set()
        }

        private func updateTrackingArea() {
            // このウィンドウのツールバー項目は TabView が作るタブのまとまりだけ。
            let items = window?.toolbar?.items ?? []
            let currentTabView = items.count == 1 ? items.first?.view : nil
            guard currentTabView !== tabView else { return }

            if let cursorTrackingArea { tabView?.removeTrackingArea(cursorTrackingArea) }
            tabView = currentTabView
            cursorTrackingArea = nil
            guard let currentTabView else { return }

            let area = NSTrackingArea(rect: .zero, options: [.cursorUpdate, .activeInKeyWindow, .inVisibleRect],
                                      owner: self, userInfo: nil)
            currentTabView.addTrackingArea(area)
            cursorTrackingArea = area
        }
    }
}
