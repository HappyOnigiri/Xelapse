import AppKit
import SwiftUI

/// 同じ行の記録と空欄でマウス入力を取り合わないよう、行の座標から操作対象を決める。
struct TimelineRowInteraction: NSViewRepresentable {
    struct Block {
        let id: UUID
        let frame: CGRect
        let resizeEdge: CGFloat
        let help: String
        let edit: ((NSPopover) -> NSViewController)?
        let drag: (CGPoint, CGSize) -> Void
        let endDrag: () -> Void
        let delete: () -> Void
    }

    struct ProjectOption {
        let title: String
        let color: NSColor
        let add: (CGFloat) -> Void
    }

    private struct Press {
        let block: Block
        let window: CGPoint
        let local: CGPoint
    }

    let blocks: [Block]
    let dragThreshold: CGFloat
    let deleteTitle: String
    let addTitle: String
    let projects: [ProjectOption]

    func makeNSView(context: Context) -> MouseView { MouseView() }

    func updateNSView(_ view: MouseView, context: Context) {
        let geometryChanged = view.interaction?.blocks.map(\.frame) != blocks.map(\.frame)
        let helpChanged = view.interaction?.blocks.map(\.help) != blocks.map(\.help)
        view.interaction = self
        view.closeEditorIfAnchorChanged()
        if geometryChanged || helpChanged { view.updateToolTips() }
        if geometryChanged { view.window?.invalidateCursorRects(for: view) }
    }

    static func dismantleNSView(_ view: MouseView, coordinator: ()) {
        view.editorPopover?.close()
    }

    final class MouseView: NSView, NSViewToolTipOwner {
        var interaction: TimelineRowInteraction?
        var editorPopover: NSPopover?
        private var editorBlock: (id: UUID, frame: CGRect)?
        private var press: Press?
        private var didDrag = false

        override var isFlipped: Bool { true }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        private func block(at point: CGPoint) -> Block? {
            interaction?.blocks.last { $0.frame.contains(point) }
        }

        func closeEditorIfAnchorChanged() {
            guard let editorBlock, editorPopover?.isShown == true else { return }
            let currentBlock = interaction?.blocks.first { $0.id == editorBlock.id }
            if currentBlock?.frame != editorBlock.frame || currentBlock?.edit == nil {
                editorPopover?.close()
            }
        }

        func updateToolTips() {
            removeAllToolTips()
            for block in interaction?.blocks ?? [] {
                addToolTip(block.frame, owner: self, userData: nil)
            }
        }

        func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: CGPoint,
                  userData data: UnsafeMutableRawPointer?) -> String {
            block(at: point)?.help ?? ""
        }

        override func resetCursorRects() {
            for block in interaction?.blocks ?? [] where block.edit != nil {
                let (left, remaining) = block.frame.divided(atDistance: block.resizeEdge, from: .minXEdge)
                let (right, center) = remaining.divided(atDistance: block.resizeEdge, from: .maxXEdge)
                addCursorRect(center, cursor: .pointingHand)
                addCursorRect(left, cursor: .resizeLeftRight)
                addCursorRect(right, cursor: .resizeLeftRight)
            }
        }

        override func mouseDown(with event: NSEvent) {
            press = nil
            didDrag = false
            if event.modifierFlags.contains(.control) {
                if let menu = menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: self) }
                return
            }

            let location = event.locationInWindow
            let point = convert(location, from: nil)
            guard let block = block(at: point), block.edit != nil else { return }
            let local = CGPoint(x: point.x - block.frame.minX, y: point.y - block.frame.minY)
            press = Press(block: block, window: location, local: local)
        }

        override func mouseDragged(with event: NSEvent) {
            guard let press, let interaction else { return }
            let location = event.locationInWindow
            let translation = CGSize(width: location.x - press.window.x, height: press.window.y - location.y)
            guard didDrag || abs(translation.width) + abs(translation.height) >= interaction.dragThreshold else {
                return
            }
            didDrag = true
            press.block.drag(press.local, translation)
        }

        override func mouseUp(with event: NSEvent) {
            guard let press else { return }
            self.press = nil
            if didDrag {
                press.block.endDrag()
                return
            }
            let point = convert(event.locationInWindow, from: nil)
            guard window != nil, let block = block(at: point), block.id == press.block.id,
                  let edit = block.edit else { return }
            let popover = editorPopover ?? NSPopover()
            popover.close()
            popover.behavior = .transient
            let controller = edit(popover)
            popover.contentViewController = controller
            popover.contentSize = controller.view.fittingSize
            editorPopover = popover
            editorBlock = (block.id, block.frame)

            // クリックの X とブロックの下端を、ヒット判定と同じ行の座標で渡す。
            let anchor = CGRect(x: point.x - 0.5, y: block.frame.maxY - 1, width: 1, height: 1)
            popover.show(relativeTo: anchor, of: self, preferredEdge: .maxY)
        }

        override func menu(for event: NSEvent) -> NSMenu? {
            guard let interaction else { return nil }
            let point = convert(event.locationInWindow, from: nil)
            guard bounds.contains(point) else { return nil }
            let menu = NSMenu()
            if let block = block(at: point), block.edit != nil {
                menu.addItem(menuItem(interaction.deleteTitle, action: block.delete))
            } else {
                guard !interaction.projects.isEmpty else { return nil }
                let heading = NSMenuItem(title: interaction.addTitle, action: nil, keyEquivalent: "")
                menu.addItem(heading)
                for project in interaction.projects {
                    let item = menuItem(project.title) { project.add(point.x) }
                    item.image = NSImage(systemSymbolName: "circle.fill", accessibilityDescription: nil)?
                        .withSymbolConfiguration(.init(paletteColors: [project.color]))
                    menu.addItem(item)
                }
            }
            return menu
        }

        private func menuItem(_ title: String, action: @escaping () -> Void) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: #selector(runMenuAction(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = action
            return item
        }

        @objc private func runMenuAction(_ item: NSMenuItem) {
            (item.representedObject as? () -> Void)?()
        }
    }
}
