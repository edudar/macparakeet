import AppKit

// MARK: - Positioning, Dragging, Multi-Monitor Following & Hit Geometry

extension UnifiedEdgePillController {
    func reposition(on targetScreen: NSScreen? = nil) {
        guard let panel else { return }
        guard let screen = targetScreen ?? preferredActiveScreen() else { return }
        let origin = Self.panelOrigin(for: screen.visibleFrame, verticalFraction: verticalFraction)
        currentScreenFrame = screen.frame
        panel.setFrameOrigin(origin)
    }

    /// Updates and persists the normalized vertical anchor position (0...1).
    func setVerticalFraction(_ fraction: CGFloat) {
        let clamped = Self.clampFraction(fraction)
        verticalFraction = clamped
        defaults.set(Double(clamped), forKey: Self.verticalFractionDefaultsKey)
        reposition()
    }

    // MARK: - Geometry Helpers (Testable)

    static func clampFraction(_ fraction: CGFloat) -> CGFloat {
        min(max(fraction, 0.0), 1.0)
    }

    static func panelOrigin(for visibleFrame: NSRect, verticalFraction: CGFloat) -> NSPoint {
        let minY = visibleFrame.minY + UnifiedEdgePillMetrics.verticalScreenMargin
        let maxY = max(
            minY,
            visibleFrame.maxY - UnifiedEdgePillMetrics.panelHeight - UnifiedEdgePillMetrics.verticalScreenMargin
        )
        let clamped = clampFraction(verticalFraction)
        let y = minY + (maxY - minY) * clamped
        let x = visibleFrame.maxX - UnifiedEdgePillMetrics.panelWidth
        return NSPoint(x: x, y: y)
    }

    static func verticalFraction(forOriginY originY: CGFloat, in visibleFrame: NSRect) -> CGFloat {
        let minY = visibleFrame.minY + UnifiedEdgePillMetrics.verticalScreenMargin
        let maxY = max(
            minY,
            visibleFrame.maxY - UnifiedEdgePillMetrics.panelHeight - UnifiedEdgePillMetrics.verticalScreenMargin
        )
        guard maxY > minY else { return UnifiedEdgePillMetrics.defaultVerticalFraction }
        return clampFraction((originY - minY) / (maxY - minY))
    }

    /// Computes the interactive hit/hover rect anchored to the right edge of the
    /// panel canvas so transparent padding passes clicks through to apps below.
    func currentActiveHitRect() -> NSRect {
        let width: CGFloat
        let height: CGFloat

        if !viewModel.isSlidOut {
            // Slightly wider than the visual sliver for effortless Fitts's-law
            // hover activation at the right screen edge in all modes.
            width = UnifiedEdgePillMetrics.tuckedHitWidth
            height = UnifiedEdgePillMetrics.compactHitHeight
        } else {
            switch viewModel.surfaceMode {
            case .idleDocked, .idleExpanded:
                width = viewModel.idleExpandedHitWidth
                height = UnifiedEdgePillMetrics.compactHitHeight
            case .dictation:
                if case .cancelled = viewModel.dictationViewModel?.state {
                    width = UnifiedEdgePillMetrics.dictationCancelledHitWidth
                    height = UnifiedEdgePillMetrics.compactHitHeight
                } else {
                    width = UnifiedEdgePillMetrics.dictationDrawerHitWidth
                    height = UnifiedEdgePillMetrics.dictationDrawerHitHeight
                }
            case .meeting:
                if viewModel.isMeetingControlsExpanded {
                    width = UnifiedEdgePillMetrics.meetingExpandedHitWidth
                    height = UnifiedEdgePillMetrics.meetingTallHitHeight
                } else if viewModel.isCompactMeetingContainer {
                    width = UnifiedEdgePillMetrics.meetingCompactHitWidth
                    height = UnifiedEdgePillMetrics.compactHitHeight
                } else {
                    width = UnifiedEdgePillMetrics.meetingAnchorTallHitWidth
                    height = UnifiedEdgePillMetrics.meetingTallHitHeight
                }
            }
        }

        return NSRect(
            x: UnifiedEdgePillMetrics.panelWidth - width,
            y: (UnifiedEdgePillMetrics.panelHeight - height) / 2,
            width: width,
            height: height
        )
    }

    // MARK: - Vertical Dragging & Hover

    func handleDragBegan(grabOffsetY: CGFloat = UnifiedEdgePillMetrics.panelHeight / 2) {
        cancelPendingInteractionTasks()
        dragGrabOffsetY = grabOffsetY
        viewModel.isDragging = true
    }

    func handleDragMoved(mouseScreenLocation: NSPoint) {
        guard let panel else { return }
        // Allow snapping to another monitor's right edge if dragged across displays.
        let targetScreen = NSScreen.screens.first { $0.frame.contains(mouseScreenLocation) }
            ?? preferredActiveScreen()
        guard let screen = targetScreen else { return }

        let origin = computeDragOrigin(
            mouseScreenLocation: mouseScreenLocation,
            targetScreenFrame: screen.frame,
            targetVisibleFrame: screen.visibleFrame
        )
        panel.setFrameOrigin(origin)
    }

    func computeDragOrigin(
        mouseScreenLocation: NSPoint,
        targetScreenFrame: NSRect,
        targetVisibleFrame: NSRect
    ) -> NSPoint {
        let minY = targetVisibleFrame.minY + UnifiedEdgePillMetrics.verticalScreenMargin
        let maxY = max(
            minY,
            targetVisibleFrame.maxY - UnifiedEdgePillMetrics.panelHeight - UnifiedEdgePillMetrics.verticalScreenMargin
        )
        if currentScreenFrame != targetScreenFrame {
            // Re-center around the cursor vertically when crossing onto a new display
            // and keep that rebased grab offset for subsequent moves on that display.
            dragGrabOffsetY = UnifiedEdgePillMetrics.panelHeight / 2
            currentScreenFrame = targetScreenFrame
        }
        let candidateY = min(max(mouseScreenLocation.y - dragGrabOffsetY, minY), maxY)
        verticalFraction = Self.verticalFraction(forOriginY: candidateY, in: targetVisibleFrame)
        return NSPoint(
            x: targetVisibleFrame.maxX - UnifiedEdgePillMetrics.panelWidth,
            y: candidateY
        )
    }

    func handleDragEnded() {
        viewModel.isDragging = false
        defaults.set(Double(verticalFraction), forKey: Self.verticalFractionDefaultsKey)
        if let panel {
            let localPoint = panel.convertPoint(fromScreen: NSEvent.mouseLocation)
            syncHoverAfterDrag(isPointerInsideHitRect: currentActiveHitRect().contains(localPoint))
        }
    }

    func syncHoverAfterDrag(isPointerInsideHitRect: Bool) {
        hoverTrackingView?.syncHoverState(isInside: isPointerInsideHitRect)
        if !isPointerInsideHitRect {
            viewModel.isHovered = false
        }
    }

    func handleHoverChanged(_ hovering: Bool) {
        collapseHoverTask?.cancel()
        collapseHoverTask = nil

        if hovering {
            if !viewModel.isHovered {
                viewModel.isHovered = true
            }
        } else {
            collapseHoverTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: UnifiedEdgePillAnimation.collapseGraceDuration)
                guard !Task.isCancelled, let self else { return }
                guard !self.viewModel.isDragging else { return }
                self.viewModel.isHovered = false
            }
        }
    }

    // MARK: - Multi-Monitor Following

    func followActiveMonitorIfNeeded(immediate: Bool) {
        guard panel != nil, !viewModel.isDragging, !viewModel.isHovered else { return }
        guard NSScreen.screens.count > 1 else { return }

        let mouseLocation = NSEvent.mouseLocation
        if let currentScreenFrame, currentScreenFrame.contains(mouseLocation) {
            screenFollowTask?.cancel()
            screenFollowTask = nil
            return
        }

        guard let targetScreen = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) }) else {
            return
        }

        if immediate {
            screenFollowTask?.cancel()
            screenFollowTask = nil
            reposition(on: targetScreen)
            return
        }

        guard screenFollowTask == nil else { return }
        let targetFrame = targetScreen.frame
        screenFollowTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: UnifiedEdgePillAnimation.screenFollowDwellDuration)
            guard !Task.isCancelled, let self else { return }
            self.screenFollowTask = nil
            guard !self.viewModel.isDragging, !self.viewModel.isHovered else { return }
            let latestMouse = NSEvent.mouseLocation
            guard targetFrame.contains(latestMouse),
                let latestScreen = NSScreen.screens.first(where: { $0.frame == targetFrame })
            else { return }
            self.reposition(on: latestScreen)
        }
    }

    private func preferredActiveScreen() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        if let mouseScreen = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) }) {
            return mouseScreen
        }
        return NSScreen.main ?? NSScreen.screens.first
    }
}
