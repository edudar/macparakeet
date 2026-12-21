import CoreGraphics
import MacParakeetViewModels
import Observation

// MARK: - Unified Edge Pill View Model

@MainActor
@Observable
final class UnifiedEdgePillViewModel {
    enum SurfaceMode: Equatable {
        case idleDocked
        case idleExpanded
        case dictation
        case meeting
    }

    enum HandleAppearance: Equatable {
        case idleOrange
        case dictationPulsingBlue
        case meetingPulsingRed
    }

    var isHovered: Bool = false
    var isDragging: Bool = false
    var showsDictationButton: Bool = true
    var showsMeetingButton: Bool = true
    var dictationViewModel: DictationOverlayViewModel?
    let meetingViewModel: MeetingRecordingPillViewModel
    var isMeetingActive: Bool = false
    var meetingStateRevision: Int = 0

    /// Direct CALayer glow channel (~30 fps) so meeting speech reactivity never
    /// triggers SwiftUI body invalidation.
    @ObservationIgnored var onLiveMeetingAudioLevel: ((Float) -> Void)?

    var onStartDictation: (() -> Void)?
    var onStartMeeting: (() -> Void)?
    var onOpenMeetingPanel: (() -> Void)?
    var onStopMeeting: (() -> Void)?
    var onPauseToggleMeeting: (() -> Void)?
    var onCancelMeeting: (() -> Void)?
    var onOpenMainWindow: (() -> Void)?

    init(meetingViewModel: MeetingRecordingPillViewModel) {
        self.meetingViewModel = meetingViewModel
    }

    var hasAnyIdleActionButton: Bool {
        showsDictationButton || showsMeetingButton
    }

    var idleExpandedHitWidth: CGFloat {
        let actionButtonCount = (showsDictationButton ? 1 : 0) + (showsMeetingButton ? 1 : 0)
        return UnifiedEdgePillMetrics.idleBaseHitWidth
            + CGFloat(actionButtonCount) * UnifiedEdgePillMetrics.idleActionButtonHitStride
    }

    var surfaceMode: SurfaceMode {
        if dictationViewModel != nil {
            return .dictation
        }
        if isMeetingActive || (showsMeetingButton && meetingViewModel.state != .idle) {
            return .meeting
        }
        return (isHovered || isDragging) ? .idleExpanded : .idleDocked
    }

    var isMeetingControlsExpanded: Bool {
        guard surfaceMode == .meeting, isSlidOut else { return false }
        switch meetingViewModel.state {
        case .starting, .recording, .paused:
            return true
        case .idle, .completing, .transcribing, .completed, .error:
            return false
        }
    }

    /// True when the meeting mark renders as a compact square (Metatron bloom,
    /// saved checkmark, idle, or error) rather than the tall stemmed flower.
    var isCompactMeetingMark: Bool {
        switch meetingViewModel.state {
        case .transcribing, .completed, .idle, .error:
            return true
        case .starting, .recording, .paused, .completing:
            return false
        }
    }

    /// True when the meeting tab container should be compact height.
    /// Flips immediately on `.completing` so the tab shrinks smoothly in sync
    /// with the collapsing flower and retracting stem rather than waiting for
    /// `.transcribing`.
    var isCompactMeetingContainer: Bool {
        switch meetingViewModel.state {
        case .completing, .transcribing, .completed, .idle, .error:
            return true
        case .starting, .recording, .paused:
            return false
        }
    }

    /// The pill always tucks into its slim right-edge handle when the pointer
    /// moves away—including while dictation or meeting recording is active.
    var isSlidOut: Bool {
        isHovered || isDragging
    }

    /// Only pulse blue/red while actively recording; once Stop is pressed
    /// (processing, completing, transcribing, completed, paused, etc.), return
    /// immediately to the steady idle orange handle.
    var handleAppearance: HandleAppearance {
        switch surfaceMode {
        case .dictation:
            if case .recording = dictationViewModel?.state {
                return .dictationPulsingBlue
            }
            return .idleOrange
        case .meeting:
            switch meetingViewModel.state {
            case .starting, .recording:
                return .meetingPulsingRed
            case .idle, .paused, .completing, .transcribing, .completed, .error:
                return .idleOrange
            }
        case .idleDocked, .idleExpanded:
            return .idleOrange
        }
    }
}
