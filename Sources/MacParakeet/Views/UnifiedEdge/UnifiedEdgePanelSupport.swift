import AppKit

// MARK: - Clickable Draggable Non-Activating Edge Panel

/// Non-activating NSPanel that still accepts SwiftUI button clicks and supports
/// smooth vertical dragging (plus horizontal monitor snapping) without firing
/// accidental button clicks on drag release.
final class ClickableEdgePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    var onDragBegan: ((_ grabOffsetY: CGFloat) -> Void)?
    var onDragMoved: ((_ mouseScreenLocation: NSPoint) -> Void)?
    var onDragEnded: (() -> Void)?

    private var dragStartMouseLocation: NSPoint?
    private var dragStartOriginY: CGFloat = 0
    private var isDragging = false

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            dragStartMouseLocation = NSEvent.mouseLocation
            dragStartOriginY = frame.origin.y
            isDragging = false
            super.sendEvent(event)

        case .leftMouseDragged:
            guard let startMouse = dragStartMouseLocation else {
                super.sendEvent(event)
                return
            }
            let currentMouse = NSEvent.mouseLocation
            let deltaY = currentMouse.y - startMouse.y
            let deltaX = currentMouse.x - startMouse.x
            if !isDragging, hypot(deltaX, deltaY) > UnifiedEdgePillMetrics.dragThresholdPoints {
                isDragging = true
                // Release any SwiftUI button press outside the panel bounds so buttons
                // don't stay visually stuck pressed after a drag swallows mouseUp.
                if let cancelEvent = NSEvent.mouseEvent(
                    with: .leftMouseUp,
                    location: NSPoint(x: -1000, y: -1000),
                    modifierFlags: event.modifierFlags,
                    timestamp: event.timestamp,
                    windowNumber: windowNumber,
                    context: nil,
                    eventNumber: event.eventNumber,
                    clickCount: 1,
                    pressure: 0
                ) {
                    super.sendEvent(cancelEvent)
                }
                onDragBegan?(startMouse.y - dragStartOriginY)
            }
            if isDragging {
                onDragMoved?(currentMouse)
                return
            }
            super.sendEvent(event)

        case .leftMouseUp:
            let wasDragging = isDragging
            dragStartMouseLocation = nil
            isDragging = false
            if wasDragging {
                onDragEnded?()
                // Swallow mouseUp so releasing a vertical drag never triggers a button click.
                return
            }
            super.sendEvent(event)

        default:
            super.sendEvent(event)
        }
    }
}

// MARK: - Container & Hover Tracking Views

/// Routes clicks only inside the currently visible edge pill/drawer region;
/// transparent padding outside the pill passes clicks straight through to apps below.
final class EdgePillContainerView: NSView {
    var activeHitRectProvider: (() -> NSRect)?
    var onRightClick: ((NSEvent) -> Void)?

    override var isOpaque: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let rect = activeHitRectProvider?(), rect.contains(point) else {
            return nil
        }
        return super.hitTest(point)
    }

    override func rightMouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let rect = activeHitRectProvider?(), rect.contains(point) else { return }
        onRightClick?(event)
    }
}

/// Uses NSTrackingArea with `.activeAlways` because SwiftUI `.onHover` does not
/// fire reliably on non-activating NSPanel windows.
final class EdgePillHoverTrackingView: NSView {
    var activeHitRectProvider: (() -> NSRect)?
    var onHoverChanged: ((Bool) -> Void)?

    private var isInsideActiveRect = false

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self
        ))
    }

    override func mouseMoved(with event: NSEvent) {
        updateHover(for: convert(event.locationInWindow, from: nil))
    }

    override func mouseEntered(with event: NSEvent) {
        updateHover(for: convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) {
        if isInsideActiveRect {
            isInsideActiveRect = false
            onHoverChanged?(false)
        }
    }

    // Pass all clicks through to SwiftUI content below.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func syncHoverState(isInside: Bool) {
        isInsideActiveRect = isInside
    }

    private func updateHover(for point: NSPoint) {
        let inside = activeHitRectProvider?().contains(point) ?? false
        if inside != isInsideActiveRect {
            isInsideActiveRect = inside
            onHoverChanged?(inside)
        }
    }
}

// MARK: - Context Menu Delegate

final class EdgePillMenuDelegate: NSObject {
    let onAction: (String) -> Void

    init(onAction: @escaping (String) -> Void) {
        self.onAction = onAction
    }

    @objc func menuAction(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        onAction(key)
    }
}
