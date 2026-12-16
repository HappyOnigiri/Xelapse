import AppKit
import SwiftUI

extension View {
    /// 操作できるときだけ指カーソルを表示する。.disabled はこの修飾子の外側に適用する。
    func pointingHandCursor() -> some View {
        modifier(PointingHandCursor())
    }
}

private struct PointingHandCursor: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.pointerStyle(isEnabled ? .link : nil)
        } else {
            content.background {
                if isEnabled { PointingHandTrackingView() }
            }
        }
    }
}

/// macOS 14 用。操作対象の背景でカーソルだけを扱い、クリックは元のビューに渡す。
struct PointingHandTrackingView: NSViewRepresentable {
    func makeNSView(context: Context) -> CursorView { CursorView() }

    func updateNSView(_ view: CursorView, context: Context) {}

    final class CursorView: NSView {
        override init(frame: NSRect) {
            super.init(frame: frame)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.cursorUpdate, .activeInKeyWindow, .inVisibleRect],
                                           owner: self, userInfo: nil))
        }

        required init?(coder: NSCoder) { nil }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func cursorUpdate(with event: NSEvent) {
            NSCursor.pointingHand.set()
        }
    }
}
