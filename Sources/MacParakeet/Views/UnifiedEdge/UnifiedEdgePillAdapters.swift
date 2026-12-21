import MacParakeetViewModels

// MARK: - Coordinator Adapter Factories

extension UnifiedEdgePillController {
    func makeDictationOverlayAdapter(
        for overlayViewModel: DictationOverlayViewModel
    ) -> any DictationOverlayControlling {
        UnifiedDictationOverlayAdapter(controller: self, overlayViewModel: overlayViewModel)
    }

    func makeMeetingPillAdapter() -> any MeetingRecordingPillControlling {
        UnifiedMeetingPillAdapter(controller: self)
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
