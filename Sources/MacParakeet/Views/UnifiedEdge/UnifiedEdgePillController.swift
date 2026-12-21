import AppKit
import MacParakeetCore
import MacParakeetViewModels
import SwiftUI

// MARK: - Unified Edge Pill Controller

/// Persistent Grammarly-style right-edge floating surface that unifies dictation
/// and meeting recording on top of MacParakeet's signature meeting pill.
/// - Tucks into a slim right-edge tab when idle and slides out on hover.
/// - Supports vertical dragging along the right edge (persisted as a screen-height fraction).
/// - Follows the user across monitors automatically (and when dragged across screens).
@MainActor
final class UnifiedEdgePillController {
    static let verticalFractionDefaultsKey = "macparakeet.unifiedEdgePill.verticalFraction"

    let viewModel: UnifiedEdgePillViewModel
    let defaults: UserDefaults

    var panel: ClickableEdgePanel?
    private var hostingView: NSHostingView<UnifiedEdgePillView>?
    weak var hoverTrackingView: EdgePillHoverTrackingView?
    private var screenParametersObserver: NSObjectProtocol?
    private var activeAppObserver: NSObjectProtocol?
    private var globalMouseMonitor: Any?
    var collapseHoverTask: Task<Void, Never>?
    var screenFollowTask: Task<Void, Never>?
    private(set) var isTemporarilyHiddenForQuit = false
    private(set) var wantsPersistentVisibility = false

    /// Frame of the monitor the pill is currently anchored to.
    var currentScreenFrame: NSRect?
    /// Normalized vertical position along the active monitor's visible height (0 = bottom, 1 = top).
    var verticalFraction: CGFloat
    /// Vertical offset from panel origin to cursor captured when a drag starts
    /// (re-centered when crossing onto another display).
    var dragGrabOffsetY: CGFloat = UnifiedEdgePillMetrics.panelHeight / 2

    /// Testable hook for verifying `resignKeyWindow()` forwarding.
    var testHook_resignKeyWindowCount = 0

    var isPanelVisible: Bool {
        panel?.isVisible ?? false
    }

    var isMeetingFaceVisible: Bool {
        isPanelVisible && viewModel.isMeetingFaceMounted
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
            self.verticalFraction = UnifiedEdgePillMetrics.defaultVerticalFraction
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
        cancelPendingInteractionTasks()
        viewModel.isHovered = false
        teardownPanel()
    }

    /// Temporarily detach the edge window during quit alerts or termination so it
    /// cannot linger as a non-interactive ghost window across Spaces.
    func dismissForQuit() {
        isTemporarilyHiddenForQuit = true
        cancelPendingInteractionTasks()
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

    // MARK: - Internal Adapter Hooks

    func attachDictation(_ overlayViewModel: DictationOverlayViewModel) {
        viewModel.dictationViewModel = overlayViewModel
        if !isTemporarilyHiddenForQuit {
            ensurePanelVisible()
            reposition()
        }
    }

    func detachDictation(_ overlayViewModel: DictationOverlayViewModel) {
        guard viewModel.dictationViewModel === overlayViewModel else { return }
        viewModel.dictationViewModel = nil
        teardownPanelIfNotPersistentAndIdle()
    }

    func attachMeeting() {
        viewModel.isMeetingActive = true
        viewModel.meetingStateRevision &+= 1
        if !isTemporarilyHiddenForQuit {
            ensurePanelVisible()
            reposition()
        }
    }

    func detachMeeting(preserveForQuit: Bool) {
        if preserveForQuit && isTemporarilyHiddenForQuit {
            return
        }
        viewModel.isMeetingActive = false
        viewModel.meetingStateRevision &+= 1
        teardownPanelIfNotPersistentAndIdle()
    }

    func refreshMeetingState() {
        viewModel.meetingStateRevision &+= 1
    }

    func updateLiveMeetingAudioLevel(_ level: Float) {
        viewModel.onLiveMeetingAudioLevel?(level)
    }

    // MARK: - Panel Lifecycle

    private func teardownPanelIfNotPersistentAndIdle() {
        guard !wantsPersistentVisibility,
              viewModel.dictationViewModel == nil,
              !viewModel.isMeetingActive else { return }
        cancelPendingInteractionTasks()
        viewModel.isHovered = false
        teardownPanel()
    }

    func cancelPendingInteractionTasks() {
        collapseHoverTask?.cancel()
        collapseHoverTask = nil
        screenFollowTask?.cancel()
        screenFollowTask = nil
    }

    private func ensurePanelVisible() {
        // Headless XCTest workers have no NSApplication; skip AppKit window
        // creation there while keeping all view-model and adapter transitions testable.
        guard NSApp != nil else { return }
        if let panel {
            panel.orderFront(nil)
            return
        }

        let contentRect = NSRect(
            x: 0,
            y: 0,
            width: UnifiedEdgePillMetrics.panelWidth,
            height: UnifiedEdgePillMetrics.panelHeight
        )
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
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = container
        panel.onDragBegan = { [weak self] grabOffsetY in
            self?.handleDragBegan(grabOffsetY: grabOffsetY)
        }
        panel.onDragMoved = { [weak self] mouseLocation in
            self?.handleDragMoved(mouseScreenLocation: mouseLocation)
        }
        panel.onDragEnded = { [weak self] in
            self?.handleDragEnded()
        }

        self.panel = panel
        self.hostingView = hosting
        self.hoverTrackingView = tracker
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
        removeGlobalMouseMonitor()
        panel?.orderOut(nil)
        panel = nil
        hostingView = nil
        hoverTrackingView = nil
        currentScreenFrame = nil
    }

    private func installObserversIfNeeded() {
        if screenParametersObserver == nil {
            screenParametersObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.updateGlobalMouseMonitorForCurrentScreens()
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

        updateGlobalMouseMonitorForCurrentScreens()
    }

    private func updateGlobalMouseMonitorForCurrentScreens() {
        guard NSScreen.screens.count > 1 else {
            removeGlobalMouseMonitor()
            return
        }
        guard globalMouseMonitor == nil else { return }
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDown]
        ) { [weak self] event in
            let immediate = event.type == .leftMouseDown
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self?.followActiveMonitorIfNeeded(immediate: immediate)
                }
            } else {
                Task { @MainActor [weak self] in
                    self?.followActiveMonitorIfNeeded(immediate: immediate)
                }
            }
        }
    }

    private func removeGlobalMouseMonitor() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
    }
}
