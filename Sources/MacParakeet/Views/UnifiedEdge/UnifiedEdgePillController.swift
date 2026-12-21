import AppKit
import MacParakeetCore
import MacParakeetViewModels
import SwiftUI

// MARK: - Clickable Draggable Non-Activating Edge Panel

/// Non-activating NSPanel that still accepts SwiftUI button clicks and supports
/// smooth vertical dragging (plus horizontal monitor snapping) without firing
/// accidental button clicks on drag release.
private final class ClickableEdgePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    var onDragBegan: (() -> Void)?
    var onDragMoved: ((_ mouseScreenLocation: NSPoint, _ deltaY: CGFloat, _ startOriginY: CGFloat) -> Void)?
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
            if !isDragging, hypot(deltaX, deltaY) > 4 {
                isDragging = true
                onDragBegan?()
            }
            if isDragging {
                onDragMoved?(currentMouse, deltaY, dragStartOriginY)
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
private final class EdgePillContainerView: NSView {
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
private final class EdgePillHoverTrackingView: NSView {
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

    private func updateHover(for point: NSPoint) {
        let inside = activeHitRectProvider?().contains(point) ?? false
        if inside != isInsideActiveRect {
            isInsideActiveRect = inside
            onHoverChanged?(inside)
        }
    }
}

// MARK: - Context Menu Delegate

private final class EdgePillMenuDelegate: NSObject {
    let onAction: (String) -> Void

    init(onAction: @escaping (String) -> Void) {
        self.onAction = onAction
    }

    @objc func menuAction(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        onAction(key)
    }
}

// MARK: - Unified Edge Pill Controller

/// Persistent Grammarly-style right-edge floating surface that unifies dictation
/// and meeting recording on top of MacParakeet's signature meeting pill.
/// - Tucks into a slim right-edge tab when idle and slides out on hover.
/// - Supports vertical dragging along the right edge (persisted as a screen-height fraction).
/// - Follows the user across monitors automatically (and when dragged across screens).
@MainActor
final class UnifiedEdgePillController {
    private static let panelWidth: CGFloat = 264
    private static let panelHeight: CGFloat = 148
    private static let verticalMargin: CGFloat = 12
    private static let collapseGraceDuration: Duration = .milliseconds(220)
    private static let screenFollowDwellDuration: Duration = .milliseconds(160)
    static let verticalFractionDefaultsKey = "macparakeet.unifiedEdgePill.verticalFraction"

    let viewModel: UnifiedEdgePillViewModel

    private let defaults: UserDefaults
    private var panel: ClickableEdgePanel?
    private var hostingView: NSHostingView<UnifiedEdgePillView>?
    private var screenParametersObserver: NSObjectProtocol?
    private var activeAppObserver: NSObjectProtocol?
    private var globalMouseMonitor: Any?
    private var collapseHoverTask: Task<Void, Never>?
    private var screenFollowTask: Task<Void, Never>?
    private(set) var isTemporarilyHiddenForQuit = false
    private(set) var wantsPersistentVisibility = false

    /// Frame of the monitor the pill is currently anchored to.
    private(set) var currentScreenFrame: NSRect?
    /// Normalized vertical position along the active monitor's visible height (0 = bottom, 1 = top).
    private(set) var verticalFraction: CGFloat

    /// Testable hook for verifying `resignKeyWindow()` forwarding.
    var testHook_resignKeyWindowCount = 0

    var isPanelVisible: Bool {
        panel?.isVisible ?? false
    }

    init(
        meetingViewModel: MeetingRecordingPillViewModel,
        defaults: UserDefaults = .standard
    ) {
        self.viewModel = UnifiedEdgePillViewModel(meetingViewModel: meetingViewModel)
        self.defaults = defaults
        if let stored = defaults.object(forKey: Self.verticalFractionDefaultsKey) as? Double {
            self.verticalFraction = Self.clampFraction(CGFloat(stored))
        } else {
            self.verticalFraction = 0.5
        }
    }

    func updateIdleButtonVisibility(showsDictation: Bool, showsMeeting: Bool) {
        viewModel.showsDictationButton = showsDictation
        viewModel.showsMeetingButton = showsMeeting
    }

    func showPersistent() {
        wantsPersistentVisibility = true
        guard !isTemporarilyHiddenForQuit else { return }
        ensurePanelVisible()
    }

    func hidePersistent(onlyIfIdle: Bool = false) {
        wantsPersistentVisibility = false
        if onlyIfIdle, viewModel.dictationViewModel != nil || viewModel.isMeetingActive {
            return
        }
        collapseHoverTask?.cancel()
        collapseHoverTask = nil
        screenFollowTask?.cancel()
        screenFollowTask = nil
        viewModel.isHovered = false
        teardownPanel()
    }

    /// Temporarily detach the edge window during quit alerts or termination so it
    /// cannot linger as a non-interactive ghost window across Spaces.
    func dismissForQuit() {
        isTemporarilyHiddenForQuit = true
        collapseHoverTask?.cancel()
        collapseHoverTask = nil
        screenFollowTask?.cancel()
        screenFollowTask = nil
        viewModel.isHovered = false
        panel?.orderOut(nil)
    }

    func restoreAfterQuit() {
        isTemporarilyHiddenForQuit = false
        if wantsPersistentVisibility || viewModel.dictationViewModel != nil || viewModel.isMeetingActive {
            ensurePanelVisible()
        }
    }

    func resignKeyWindow() {
        testHook_resignKeyWindowCount += 1
        panel?.resignKey()
    }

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
        let minY = visibleFrame.minY + verticalMargin
        let maxY = max(minY, visibleFrame.maxY - panelHeight - verticalMargin)
        let clamped = clampFraction(verticalFraction)
        let y = minY + (maxY - minY) * clamped
        let x = visibleFrame.maxX - panelWidth
        return NSPoint(x: x, y: y)
    }

    static func verticalFraction(forOriginY originY: CGFloat, in visibleFrame: NSRect) -> CGFloat {
        let minY = visibleFrame.minY + verticalMargin
        let maxY = max(minY, visibleFrame.maxY - panelHeight - verticalMargin)
        guard maxY > minY else { return 0.5 }
        return clampFraction((originY - minY) / (maxY - minY))
    }

    // MARK: - Coordinator Adapters

    func makeDictationOverlayAdapter(
        for overlayViewModel: DictationOverlayViewModel
    ) -> any DictationOverlayControlling {
        UnifiedDictationOverlayAdapter(controller: self, overlayViewModel: overlayViewModel)
    }

    func makeMeetingPillAdapter() -> any MeetingRecordingPillControlling {
        UnifiedMeetingPillAdapter(controller: self)
    }

    // MARK: - Internal Adapter Hooks

    fileprivate func attachDictation(_ overlayViewModel: DictationOverlayViewModel) {
        viewModel.dictationViewModel = overlayViewModel
        if !isTemporarilyHiddenForQuit {
            ensurePanelVisible()
            reposition()
        }
    }

    fileprivate func detachDictation(_ overlayViewModel: DictationOverlayViewModel) {
        guard viewModel.dictationViewModel === overlayViewModel else { return }
        viewModel.dictationViewModel = nil
        teardownPanelIfNotPersistentAndIdle()
    }

    fileprivate func attachMeeting() {
        viewModel.isMeetingActive = true
        viewModel.meetingStateRevision &+= 1
        if !isTemporarilyHiddenForQuit {
            ensurePanelVisible()
            reposition()
        }
    }

    fileprivate func detachMeeting(preserveForQuit: Bool) {
        if preserveForQuit && isTemporarilyHiddenForQuit {
            return
        }
        viewModel.isMeetingActive = false
        viewModel.meetingStateRevision &+= 1
        teardownPanelIfNotPersistentAndIdle()
    }

    private func teardownPanelIfNotPersistentAndIdle() {
        guard !wantsPersistentVisibility,
              viewModel.dictationViewModel == nil,
              !viewModel.isMeetingActive else { return }
        collapseHoverTask?.cancel()
        collapseHoverTask = nil
        screenFollowTask?.cancel()
        screenFollowTask = nil
        viewModel.isHovered = false
        teardownPanel()
    }

    fileprivate func refreshMeetingState() {
        viewModel.meetingStateRevision &+= 1
    }

    fileprivate func updateLiveMeetingAudioLevel(_ level: Float) {
        viewModel.onLiveMeetingAudioLevel?(level)
    }

    // MARK: - Panel Lifecycle

    private func ensurePanelVisible() {
        // Headless XCTest workers have no NSApplication; skip AppKit window
        // creation there while keeping all view-model and adapter transitions testable.
        guard NSApp != nil else { return }
        if let panel {
            panel.orderFront(nil)
            return
        }

        let contentRect = NSRect(x: 0, y: 0, width: Self.panelWidth, height: Self.panelHeight)
        let container = EdgePillContainerView(frame: contentRect)
        container.autoresizingMask = [.width, .height]
        container.activeHitRectProvider = { [weak self] in
            self?.currentActiveHitRect() ?? .zero
        }
        container.onRightClick = { [weak self] event in
            self?.showContextMenu(with: event)
        }

        let hosting = NSHostingView(rootView: UnifiedEdgePillView(viewModel: viewModel))
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)

        let tracker = EdgePillHoverTrackingView(frame: container.bounds)
        tracker.autoresizingMask = [.width, .height]
        tracker.activeHitRectProvider = { [weak self] in
            self?.currentActiveHitRect() ?? .zero
        }
        tracker.onHoverChanged = { [weak self] hovering in
            self?.handleHoverChanged(hovering)
        }
        container.addSubview(tracker)

        let panel = ClickableEdgePanel(
            contentRect: contentRect,
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = container
        panel.onDragBegan = { [weak self] in
            self?.handleDragBegan()
        }
        panel.onDragMoved = { [weak self] mouseLocation, deltaY, startOriginY in
            self?.handleDragMoved(mouseScreenLocation: mouseLocation, deltaY: deltaY, startOriginY: startOriginY)
        }
        panel.onDragEnded = { [weak self] in
            self?.handleDragEnded()
        }

        self.panel = panel
        self.hostingView = hosting
        reposition()
        installObserversIfNeeded()
        panel.orderFront(nil)
    }

    private func teardownPanel() {
        if let screenParametersObserver {
            NotificationCenter.default.removeObserver(screenParametersObserver)
            self.screenParametersObserver = nil
        }
        if let activeAppObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(activeAppObserver)
            self.activeAppObserver = nil
        }
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        panel?.orderOut(nil)
        panel = nil
        hostingView = nil
        currentScreenFrame = nil
    }

    // MARK: - Vertical Dragging & Multi-Monitor Following

    private func handleDragBegan() {
        screenFollowTask?.cancel()
        screenFollowTask = nil
        collapseHoverTask?.cancel()
        collapseHoverTask = nil
        viewModel.isDragging = true
    }

    private func handleDragMoved(mouseScreenLocation: NSPoint, deltaY: CGFloat, startOriginY: CGFloat) {
        guard let panel else { return }
        // Allow snapping to another monitor's right edge if dragged across displays.
        let targetScreen = NSScreen.screens.first { $0.frame.contains(mouseScreenLocation) }
            ?? preferredActiveScreen()
        guard let screen = targetScreen else { return }

        let visibleFrame = screen.visibleFrame
        let minY = visibleFrame.minY + Self.verticalMargin
        let maxY = max(minY, visibleFrame.maxY - Self.panelHeight - Self.verticalMargin)
        let candidateY: CGFloat
        if currentScreenFrame == screen.frame {
            candidateY = min(max(startOriginY + deltaY, minY), maxY)
        } else {
            // Re-center around the cursor vertically when crossing onto a new display.
            candidateY = min(max(mouseScreenLocation.y - Self.panelHeight / 2, minY), maxY)
        }

        currentScreenFrame = screen.frame
        verticalFraction = Self.verticalFraction(forOriginY: candidateY, in: visibleFrame)
        panel.setFrameOrigin(NSPoint(x: visibleFrame.maxX - Self.panelWidth, y: candidateY))
    }

    private func handleDragEnded() {
        viewModel.isDragging = false
        defaults.set(Double(verticalFraction), forKey: Self.verticalFractionDefaultsKey)
    }

    private func installObserversIfNeeded() {
        if screenParametersObserver == nil {
            screenParametersObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.reposition()
                }
            }
        }

        if activeAppObserver == nil {
            activeAppObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.followActiveMonitorIfNeeded(immediate: true)
                }
            }
        }

        if globalMouseMonitor == nil {
            globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.mouseMoved, .leftMouseDown]
            ) { [weak self] event in
                let immediate = event.type == .leftMouseDown
                Task { @MainActor [weak self] in
                    self?.followActiveMonitorIfNeeded(immediate: immediate)
                }
            }
        }
    }

    private func followActiveMonitorIfNeeded(immediate: Bool) {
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
            try? await Task.sleep(for: Self.screenFollowDwellDuration)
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

    private func handleHoverChanged(_ hovering: Bool) {
        collapseHoverTask?.cancel()
        collapseHoverTask = nil

        if hovering {
            if !viewModel.isHovered {
                viewModel.isHovered = true
            }
        } else {
            collapseHoverTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: Self.collapseGraceDuration)
                guard !Task.isCancelled, let self else { return }
                guard !self.viewModel.isDragging else { return }
                self.viewModel.isHovered = false
            }
        }
    }

    /// Computes the interactive hit/hover rect anchored to the right edge of the
    /// panel canvas so transparent padding passes clicks through to apps below.
    func currentActiveHitRect() -> NSRect {
        let width: CGFloat
        let height: CGFloat

        if !viewModel.isSlidOut {
            // Slightly wider than the 10pt visual sliver (18×64) for effortless
            // Fitts's-law hover activation at the right screen edge in all modes.
            width = 18
            height = 64
        } else {
            switch viewModel.surfaceMode {
            case .idleDocked, .idleExpanded:
                width = viewModel.idleExpandedHitWidth
                height = 64
            case .dictation:
                if case .cancelled = viewModel.dictationViewModel?.state {
                    width = 156
                    height = 64
                } else {
                    width = 254
                    height = 124
                }
            case .meeting:
                if viewModel.isMeetingControlsExpanded {
                    width = 216
                    height = 104
                } else if viewModel.isCompactMeetingContainer {
                    width = 68
                    height = 64
                } else {
                    width = 72
                    height = 104
                }
            }
        }

        return NSRect(
            x: Self.panelWidth - width,
            y: (Self.panelHeight - height) / 2,
            width: width,
            height: height
        )
    }

    // MARK: - Context Menu

    private func showContextMenu(with event: NSEvent) {
        guard let contentView = panel?.contentView else { return }

        let menu = NSMenu()
        let delegate = EdgePillMenuDelegate { [weak self] action in
            Task { @MainActor [weak self] in
                self?.handleMenuAction(action)
            }
        }

        switch viewModel.surfaceMode {
        case .meeting:
            addMeetingMenuItems(to: menu, target: delegate)
        case .dictation:
            addDictationMenuItems(to: menu, target: delegate)
        case .idleDocked, .idleExpanded:
            addIdleMenuItems(to: menu, target: delegate)
        }

        objc_setAssociatedObject(menu, "delegate", delegate, .OBJC_ASSOCIATION_RETAIN)
        NSMenu.popUpContextMenu(menu, with: event, for: contentView)
    }

    private func addIdleMenuItems(to menu: NSMenu, target: EdgePillMenuDelegate) {
        if viewModel.showsDictationButton {
            menu.addItem(makeMenuItem(title: "Start Dictation", symbol: "mic", actionKey: "dictate", target: target))
        }
        if viewModel.showsMeetingButton {
            menu.addItem(makeMenuItem(title: "Record Meeting", symbol: "waveform", actionKey: "meeting", target: target))
        }
        if viewModel.hasAnyIdleActionButton {
            menu.addItem(.separator())
        }
        menu.addItem(makeMenuItem(title: "Open MacParakeet", symbol: "bird", actionKey: "openApp", target: target))
    }

    private func addDictationMenuItems(to menu: NSMenu, target: EdgePillMenuDelegate) {
        menu.addItem(makeMenuItem(title: "Stop & Paste", symbol: "stop.fill", actionKey: "stopDictation", target: target))
        menu.addItem(makeMenuItem(title: "Cancel Dictation", symbol: "xmark.circle", actionKey: "cancelDictation", target: target))
        menu.addItem(.separator())
        menu.addItem(makeMenuItem(title: "Open MacParakeet", symbol: "bird", actionKey: "openApp", target: target))
    }

    private func addMeetingMenuItems(to menu: NSMenu, target: EdgePillMenuDelegate) {
        let vm = viewModel.meetingViewModel
        let isPaused = vm.isPaused
        let headerTitle = vm.state == .starting
            ? "Starting audio capture…"
            : (isPaused ? "Paused — \(vm.formattedElapsed)" : "Listening — \(vm.formattedElapsed)")
        let header = NSMenuItem(title: headerTitle, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        if vm.canTogglePause {
            menu.addItem(makeMenuItem(
                title: isPaused ? "Resume Recording" : "Pause Recording",
                symbol: isPaused ? "play.fill" : "pause.fill",
                actionKey: "pauseMeeting",
                target: target
            ))
        }
        if vm.state == .starting || vm.state == .recording || vm.state == .paused {
            menu.addItem(makeMenuItem(title: "End & Transcribe", symbol: "leaf.fill", actionKey: "stopMeeting", target: target))
            menu.addItem(makeMenuItem(title: "Open Meeting Panel", symbol: "sidebar.right", actionKey: "openMeetingPanel", target: target))
            menu.addItem(.separator())
            let discard = makeMenuItem(title: "Discard Recording", symbol: "xmark.circle", actionKey: "cancelMeeting", target: target)
            discard.attributedTitle = NSAttributedString(
                string: "Discard Recording",
                attributes: [.foregroundColor: NSColor.systemRed]
            )
            menu.addItem(discard)
        } else {
            menu.addItem(makeMenuItem(title: "Open MacParakeet", symbol: "bird", actionKey: "openApp", target: target))
        }
    }

    private func makeMenuItem(
        title: String,
        symbol: String,
        actionKey: String,
        target: EdgePillMenuDelegate
    ) -> NSMenuItem {
        let item = NSMenuItem(
            title: title,
            action: #selector(EdgePillMenuDelegate.menuAction(_:)),
            keyEquivalent: ""
        )
        item.representedObject = actionKey
        item.target = target
        if let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) {
            item.image = image.withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
            item.image?.isTemplate = true
        }
        return item
    }

    private func handleMenuAction(_ key: String) {
        switch key {
        case "dictate":
            viewModel.onStartDictation?()
        case "meeting":
            viewModel.onStartMeeting?()
        case "stopDictation":
            viewModel.dictationViewModel?.onStop?()
        case "cancelDictation":
            viewModel.dictationViewModel?.onCancel?()
        case "pauseMeeting":
            viewModel.onPauseToggleMeeting?()
        case "stopMeeting":
            viewModel.onStopMeeting?()
        case "openMeetingPanel":
            viewModel.onOpenMeetingPanel?()
        case "cancelMeeting":
            viewModel.onCancelMeeting?()
        case "openApp":
            viewModel.onOpenMainWindow?()
        default:
            break
        }
    }
}

// MARK: - Coordinator Adapters

@MainActor
private final class UnifiedDictationOverlayAdapter: DictationOverlayControlling {
    private weak var controller: UnifiedEdgePillController?
    private let overlayViewModel: DictationOverlayViewModel

    init(controller: UnifiedEdgePillController, overlayViewModel: DictationOverlayViewModel) {
        self.controller = controller
        self.overlayViewModel = overlayViewModel
    }

    func show() {
        controller?.attachDictation(overlayViewModel)
    }

    func hide() {
        controller?.detachDictation(overlayViewModel)
    }

    func resignKeyWindow() {
        controller?.resignKeyWindow()
    }

    func reposition() {
        controller?.reposition()
    }
}

@MainActor
private final class UnifiedMeetingPillAdapter: MeetingRecordingPillControlling {
    private weak var controller: UnifiedEdgePillController?

    var onClick: (() -> Void)? {
        didSet { controller?.viewModel.onOpenMeetingPanel = onClick }
    }
    var onStopRecording: (() -> Void)? {
        didSet { controller?.viewModel.onStopMeeting = onStopRecording }
    }
    var onOpenApp: (() -> Void)? {
        didSet {
            if let onOpenApp {
                controller?.viewModel.onOpenMeetingPanel = onOpenApp
            }
        }
    }
    var onCancelRecording: (() -> Void)? {
        didSet { controller?.viewModel.onCancelMeeting = onCancelRecording }
    }
    var onPauseToggle: (() -> Void)? {
        didSet { controller?.viewModel.onPauseToggleMeeting = onPauseToggle }
    }

    var isVisible: Bool {
        controller?.isPanelVisible ?? false
    }

    init(controller: UnifiedEdgePillController) {
        self.controller = controller
    }

    func show() {
        controller?.attachMeeting()
    }

    func hide(preserveFrameForNextShow: Bool) {
        controller?.detachMeeting(preserveForQuit: preserveFrameForNextShow)
    }

    func updateLiveAudioLevel(_ level: Float) {
        controller?.updateLiveMeetingAudioLevel(level)
    }

    func refreshState() {
        controller?.refreshMeetingState()
    }
}
