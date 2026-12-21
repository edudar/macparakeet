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
    var onOpenMeetingApp: (() -> Void)?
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

    /// True when the meeting Merkaba icon is actually mounted in the view hierarchy
    /// (needed so completion flourish callbacks aren't awaited while tucked away).
    var isMeetingFaceMounted: Bool {
        surfaceMode == .meeting && isSlidOut
    }

    /// The pill tucks into its slim right-edge handle when the pointer moves away
    /// across idle, recording, and processing states, but stays slid out for
    /// actionable transient dictation states (`.cancelled` Undo and `.error`) so
    /// users can see and act on them without hovering first.
    var isSlidOut: Bool {
        if isHovered || isDragging {
            return true
        }
        if surfaceMode == .dictation, let state = dictationViewModel?.state {
            switch state {
            case .cancelled, .error:
                return true
            default:
                return false
            }
        }
        return false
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
