import AppKit
import SwiftUI

/// ブロック上のマウス入力を AppKit で処理する。
struct TimelineBlockInteraction: NSViewRepresentable {
    let dragThreshold: CGFloat
    let resizeEdge: CGFloat
    let help: String
    let deleteTitle: String
    let onClick: () -> Void
    let onDrag: (CGPoint, CGSize) -> Void
    let onDragEnd: () -> Void
    let onDelete: () -> Void

    func makeNSView(context: Context) -> MouseView {
        MouseView()
    }

    func updateNSView(_ view: MouseView, context: Context) {
        let cursorChanged = view.interaction?.resizeEdge != resizeEdge
        view.interaction = self
        view.toolTip = help
        if cursorChanged { view.window?.invalidateCursorRects(for: view) }
    }

    final class MouseView: NSView {
        var interaction: TimelineBlockInteraction?
        private var press: (window: CGPoint, local: CGPoint)?
        private var didDrag = false

        override var isFlipped: Bool { true }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() {
            guard let edge = interaction?.resizeEdge else { return }
            let (left, remaining) = bounds.divided(atDistance: edge, from: .minXEdge)
            let (right, center) = remaining.divided(atDistance: edge, from: .maxXEdge)
            addCursorRect(center, cursor: .pointingHand)
            guard edge > 0 else { return }
            addCursorRect(left, cursor: .resizeLeftRight)
            addCursorRect(right, cursor: .resizeLeftRight)
        }

        override func mouseDown(with event: NSEvent) {
            didDrag = false
            if event.modifierFlags.contains(.control), let menu = menu(for: event) {
                press = nil
                NSMenu.popUpContextMenu(menu, with: event, for: self)
                return
            }
            let location = event.locationInWindow
            press = (location, convert(location, from: nil))
        }

        override func mouseDragged(with event: NSEvent) {
            guard let press, let interaction else { return }
            let location = event.locationInWindow
            let translation = CGSize(width: location.x - press.window.x, height: press.window.y - location.y)
            guard didDrag || abs(translation.width) + abs(translation.height) >= interaction.dragThreshold else {
                return
            }
            didDrag = true
            interaction.onDrag(press.local, translation)
        }

        override func mouseUp(with event: NSEvent) {
            guard press != nil, let interaction else { return }
            press = nil
            if didDrag {
                interaction.onDragEnd()
            } else if bounds.contains(convert(event.locationInWindow, from: nil)) {
                interaction.onClick()
            }
        }

        override func menu(for event: NSEvent) -> NSMenu? {
            guard let interaction else { return nil }
            let menu = NSMenu()
            let delete = NSMenuItem(title: interaction.deleteTitle, action: #selector(deleteBlock), keyEquivalent: "")
            delete.target = self
            menu.addItem(delete)
            return menu
        }

        @objc private func deleteBlock() { interaction?.onDelete() }
    }
}
