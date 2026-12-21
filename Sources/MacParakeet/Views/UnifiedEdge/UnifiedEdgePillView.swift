import AppKit
import MacParakeetCore
import MacParakeetViewModels
import SwiftUI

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
        return 68 + CGFloat(actionButtonCount) * 42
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

    /// True when the meeting tab container should be compact height (52pt).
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

// MARK: - Unified Edge Pill View

struct UnifiedEdgePillView: View {
    @Bindable var viewModel: UnifiedEdgePillViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var meetingContainerAnimation: Animation {
        if viewModel.meetingViewModel.state == .completing {
            return reduceMotion ? .easeInOut(duration: 0.4) : .easeInOut(duration: 0.85)
        }
        return reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.24, dampingFraction: 0.85)
    }

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            edgeSurface
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .animation(
            reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.24, dampingFraction: 0.85),
            value: viewModel.surfaceMode
        )
        .animation(
            reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.24, dampingFraction: 0.85),
            value: viewModel.isSlidOut
        )
        .animation(
            reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.24, dampingFraction: 0.85),
            value: viewModel.isMeetingControlsExpanded
        )
        .animation(
            meetingContainerAnimation,
            value: viewModel.isCompactMeetingContainer
        )
        .animation(
            reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.24, dampingFraction: 0.85),
            value: viewModel.isCompactMeetingMark
        )
        .animation(
            reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.24, dampingFraction: 0.85),
            value: viewModel.dictationViewModel?.pillStateKey
        )
    }

    @ViewBuilder
    private var edgeSurface: some View {
        if !viewModel.isSlidOut {
            hiddenEdgeTab
                .transition(.move(edge: .trailing).combined(with: .opacity))
        } else {
            expandedEdgeCapsule
                .transition(.move(edge: .trailing).combined(with: .opacity))
        }
    }

    /// Grammarly-style hidden right-edge tab: tucks nearly flush against the
    /// screen edge whenever not hovered, pulsing blue during dictation and red
    /// during meeting recording.
    private var hiddenEdgeTab: some View {
        ZStack(alignment: .trailing) {
            UnevenRoundedRectangle(
                topLeadingRadius: 7,
                bottomLeadingRadius: 7,
                bottomTrailingRadius: 0,
                topTrailingRadius: 0,
                style: .continuous
            )
            .fill(Color.black.opacity(0.86))
            .overlay(
                UnevenRoundedRectangle(
                    topLeadingRadius: 7,
                    bottomLeadingRadius: 7,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: 0,
                    style: .continuous
                )
                .strokeBorder(tuckedBorderColor, lineWidth: 0.75)
            )
            .frame(width: 10, height: 48)

            EdgeHandleAccentBar(appearance: viewModel.handleAppearance, height: 28)
                .padding(.trailing, 3)
        }
        .shadow(color: .black.opacity(0.35), radius: 6, x: -2, y: 2)
        .accessibilityLabel(tuckedAccessibilityLabel)
    }

    private var tuckedBorderColor: Color {
        switch viewModel.handleAppearance {
        case .idleOrange:
            return Color.white.opacity(0.24)
        case .dictationPulsingBlue:
            return Color(red: 0.24, green: 0.58, blue: 1.0).opacity(0.55)
        case .meetingPulsingRed:
            return Color(red: 1.0, green: 0.27, blue: 0.23).opacity(0.55)
        }
    }

    private var tuckedAccessibilityLabel: String {
        switch viewModel.handleAppearance {
        case .idleOrange:
            return "MacParakeet edge handle"
        case .dictationPulsingBlue:
            return "MacParakeet dictation active"
        case .meetingPulsingRed:
            return "MacParakeet meeting recording active"
        }
    }

    private var expandedEdgeCapsule: some View {
        HStack(spacing: 0) {
            if let dictationVM = viewModel.dictationViewModel {
                DictationEdgeContentView(viewModel: dictationVM)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                EdgeHandleAccentBar(appearance: viewModel.handleAppearance, height: 28)
                    .padding(.trailing, 5)
            } else if viewModel.surfaceMode == .meeting {
                if viewModel.isMeetingControlsExpanded {
                    MeetingEdgeActionsView(
                        viewModel: viewModel.meetingViewModel,
                        onOpenPanel: { viewModel.onOpenMeetingPanel?() },
                        onPauseToggle: { viewModel.onPauseToggleMeeting?() },
                        onStop: { viewModel.onStopMeeting?() }
                    )
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
                meetingAnchorColumn
                EdgeHandleAccentBar(
                    appearance: viewModel.handleAppearance,
                    height: viewModel.isCompactMeetingContainer ? 24 : 28
                )
                .padding(.trailing, 5)
            } else {
                idleExpandedOrbBar
            }
        }
        .background(capsuleShape.fill(Color.black.opacity(0.92)))
        .overlay(
            capsuleShape.strokeBorder(borderColor, lineWidth: 1)
        )
        .clipShape(capsuleShape)
        .shadow(color: .black.opacity(0.45), radius: 12, x: -4, y: 4)
    }

    private var capsuleShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 24,
            bottomLeadingRadius: 24,
            bottomTrailingRadius: 0,
            topTrailingRadius: 0,
            style: .continuous
        )
    }

    private var borderColor: Color {
        switch viewModel.handleAppearance {
        case .dictationPulsingBlue:
            return Color(red: 0.24, green: 0.58, blue: 1.0).opacity(0.48)
        case .meetingPulsingRed:
            return Color(red: 1.0, green: 0.27, blue: 0.23).opacity(0.48)
        case .idleOrange:
            return Color.white.opacity(0.24)
        }
    }

    // MARK: - Idle Expanded Orb Bar (Matching Circular Icons)

    /// Slides out from the right edge with circular icon buttons matching the
    /// size, shape, and minimalist hairline style of the Merkaba rosette.
    private var idleExpandedOrbBar: some View {
        HStack(spacing: 8) {
            if viewModel.showsDictationButton {
                EdgeCircularIconButton(
                    systemImage: "mic",
                    accessibilityLabel: "Start Dictation",
                    tooltip: "Start Dictation",
                    accentTint: Color.white.opacity(0.88)
                ) {
                    viewModel.onStartDictation?()
                }
            }

            if viewModel.showsMeetingButton {
                EdgeCircularIconButton(
                    systemImage: "waveform",
                    accessibilityLabel: "Record Meeting",
                    tooltip: "Record Meeting",
                    accentTint: DesignSystem.Colors.accent.opacity(0.92)
                ) {
                    viewModel.onStartMeeting?()
                }
            }

            // Signature Merkaba anchor icon (matching 34×34 circular footprint).
            // Dragging vertically moves the anchor; clicking opens MacParakeet.
            Button {
                viewModel.onOpenMainWindow?()
            } label: {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.04))
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75)
                        )
                    UnifiedMerkabaIconRepresentable(
                        meetingViewModel: viewModel.meetingViewModel,
                        revision: viewModel.meetingStateRevision,
                        isIdleDock: true,
                        onBindLiveGlow: { handler in
                            viewModel.onLiveMeetingAudioLevel = handler
                        }
                    )
                    .frame(width: 24, height: 24)
                }
                .frame(width: 34, height: 34)
                .contentShape(Circle())
            }
            .buttonStyle(EdgeOrbPressButtonStyle())
            .help("Open MacParakeet (drag vertically to move)")
            .accessibilityLabel("Open MacParakeet")

            EdgeHandleAccentBar(appearance: viewModel.handleAppearance, height: 24)
        }
        .padding(.leading, 10)
        .padding(.trailing, 5)
        .padding(.vertical, 9)
    }

    // MARK: - Meeting Anchor Column (Signature Merkaba Pill)

    private var meetingAnchorColumn: some View {
        let isCompactMark = viewModel.isCompactMeetingMark
        let isCompactContainer = viewModel.isCompactMeetingContainer
        return Button {
            viewModel.onOpenMeetingPanel?()
        } label: {
            ZStack(alignment: .bottomTrailing) {
                UnifiedMerkabaIconRepresentable(
                    meetingViewModel: viewModel.meetingViewModel,
                    revision: viewModel.meetingStateRevision,
                    isIdleDock: false,
                    onBindLiveGlow: { handler in
                        viewModel.onLiveMeetingAudioLevel = handler
                    }
                )
                .frame(width: isCompactMark ? 36 : 30, height: isCompactMark ? 36 : 74)
                .padding(.top, isCompactMark ? 0 : 6)

                if let warning = viewModel.meetingViewModel.mirroredVisibleSourceHealthWarning {
                    Image(systemName: warning.symbolName)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(healthColor(for: warning.severity))
                        .padding(3)
                        .background(Circle().fill(Color.black.opacity(0.92)))
                        .overlay(
                            Circle().strokeBorder(healthColor(for: warning.severity).opacity(0.75), lineWidth: 1)
                        )
                        .offset(x: 2, y: 2)
                }
            }
            .frame(
                width: 52,
                height: isCompactContainer ? 52 : 86,
                alignment: isCompactMark ? .center : .top
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Active meeting recording")
    }

    private func healthColor(for severity: MeetingSourceHealthSeverity) -> Color {
        switch severity {
        case .critical: return DesignSystem.Colors.errorRed
        case .warning: return DesignSystem.Colors.warningAmber
        case .good: return DesignSystem.Colors.successGreen
        case .neutral: return DesignSystem.Colors.textTertiary
        }
    }
}

// MARK: - Right-Edge Status Handle Bar

/// Vertical status lip on the right edge: steady orange when idle, pulsing blue
/// during active dictation, and pulsing red during active meeting recording.
private struct EdgeHandleAccentBar: View {
    let appearance: UnifiedEdgePillViewModel.HandleAppearance
    let height: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isPulsing: Bool {
        appearance != .idleOrange
    }

    private var baseColor: Color {
        switch appearance {
        case .idleOrange:
            return DesignSystem.Colors.accent
        case .dictationPulsingBlue:
            return Color(red: 0.24, green: 0.58, blue: 1.0)
        case .meetingPulsingRed:
            return Color(red: 1.0, green: 0.27, blue: 0.23)
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !isPulsing || reduceMotion)) { context in
            let pulse = pulseFactor(at: context.date)
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(baseColor.opacity(isPulsing ? (0.38 + 0.62 * pulse) : 0.90))
                .frame(width: 3, height: height)
                .shadow(
                    color: isPulsing ? baseColor.opacity(0.65 * pulse) : .clear,
                    radius: isPulsing ? 4 : 0,
                    x: 0,
                    y: 0
                )
        }
    }

    private func pulseFactor(at date: Date) -> Double {
        guard isPulsing, !reduceMotion else { return 1.0 }
        let phase = date.timeIntervalSinceReferenceDate * (.pi * 2.0 / 2.4)
        return 0.5 + 0.5 * sin(phase)
    }
}

// MARK: - Circular Orb Icon Button

/// Circular button matching the 34×34 geometry and translucent hairline aesthetic
/// of the Merkaba rosette emblem.
private struct EdgeCircularIconButton: View {
    let systemImage: String
    let accessibilityLabel: String
    let tooltip: String
    let accentTint: Color
    var fillColor: Color = Color.white.opacity(0.05)
    var ringColor: Color = Color.white.opacity(0.20)
    var size: CGFloat = 34
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(fillColor)
                    .overlay(
                        Circle()
                            .strokeBorder(ringColor, lineWidth: 0.75)
                    )

                Image(systemName: systemImage)
                    .font(.system(size: size * 0.41, weight: .light))
                    .foregroundStyle(accentTint)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
        }
        .buttonStyle(EdgeOrbPressButtonStyle())
        .help(tooltip)
        .accessibilityLabel(accessibilityLabel)
    }
}

private struct EdgeOrbPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1.0)
            .brightness(configuration.isPressed ? 0.14 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Active Meeting Slide-Out Controls

private struct MeetingEdgeActionsView: View {
    @Bindable var viewModel: MeetingRecordingPillViewModel
    let onOpenPanel: () -> Void
    let onPauseToggle: () -> Void
    let onStop: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirmingStop = false
    @State private var stopCountdownProgress: CGFloat = 1.0
    @State private var revertStopTask: Task<Void, Never>?

    private static let confirmationDurationSeconds: Double = 3
    private static let buttonRowHeight: CGFloat = 30
    /// Always-dark surface error red (matches `DesignSystem.Colors.errorRed` dark
    /// variant) so "End now" stays legible on the dark edge capsule in Light Mode too.
    private static let confirmRed = Color(red: 0.97, green: 0.44, blue: 0.44)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(viewModel.isPaused ? Color.orange : Color.red)
                    .frame(width: 6, height: 6)

                Text(statusText)
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(1)

                Spacer(minLength: 0)
            }

            Group {
                if confirmingStop {
                    Button {
                        revertStopTask?.cancel()
                        revertStopTask = nil
                        confirmingStop = false
                        onStop()
                    } label: {
                        Text("End now")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Self.confirmRed)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(
                                Capsule()
                                    .fill(Color.white.opacity(0.08))
                                    .overlay(
                                        GeometryReader { geo in
                                            Capsule()
                                                .fill(Color.red.opacity(0.30))
                                                .frame(width: geo.size.width * stopCountdownProgress)
                                        }
                                        .clipShape(Capsule())
                                    )
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(Self.confirmRed.opacity(0.55), lineWidth: 0.75)
                                    )
                            )
                            .contentShape(Capsule())
                    }
                    .buttonStyle(EdgeOrbPressButtonStyle())
                    .help("End recording now")
                    .accessibilityLabel("Confirm ending recording")
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.92).combined(with: .opacity))
                } else {
                    HStack(spacing: 8) {
                        EdgeCircularIconButton(
                            systemImage: "sidebar.right",
                            accessibilityLabel: "Open meeting panel",
                            tooltip: "Open Meeting Panel",
                            accentTint: .white.opacity(0.90),
                            size: 30,
                            action: onOpenPanel
                        )

                        if viewModel.canTogglePause {
                            EdgeCircularIconButton(
                                systemImage: viewModel.isPaused ? "play" : "pause",
                                accessibilityLabel: viewModel.isPaused ? "Resume meeting recording" : "Pause meeting recording",
                                tooltip: viewModel.isPaused ? "Resume" : "Pause",
                                accentTint: .white.opacity(0.90),
                                size: 30,
                                action: onPauseToggle
                            )
                        }

                        EdgeCircularIconButton(
                            systemImage: "stop.fill",
                            accessibilityLabel: "End and transcribe meeting",
                            tooltip: "End & Transcribe",
                            accentTint: .white,
                            fillColor: Color.red.opacity(0.82),
                            ringColor: Color.red.opacity(0.95),
                            size: 30,
                            action: beginStopConfirmation
                        )
                    }
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.92).combined(with: .opacity))
                }
            }
            .frame(height: Self.buttonRowHeight)
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .padding(.vertical, 10)
        .frame(width: 140)
        .onDisappear {
            revertStopTask?.cancel()
            revertStopTask = nil
            confirmingStop = false
        }
    }

    private func beginStopConfirmation() {
        stopCountdownProgress = 1.0
        withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.25, dampingFraction: 0.8)) {
            confirmingStop = true
        }
        withAnimation(.linear(duration: Self.confirmationDurationSeconds)) {
            stopCountdownProgress = 0
        }
        revertStopTask?.cancel()
        revertStopTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.confirmationDurationSeconds))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                confirmingStop = false
            }
        }
    }

    private var statusText: String {
        switch viewModel.state {
        case .starting:
            return "Starting…"
        case .paused:
            return "Paused · \(viewModel.formattedElapsed)"
        case .recording:
            return viewModel.formattedElapsed
        default:
            return "Meeting"
        }
    }
}

// MARK: - Active Dictation Slide-Out Content

private struct DictationEdgeContentView: View {
    @Bindable var viewModel: DictationOverlayViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch viewModel.state {
            case .ready:
                HStack(spacing: 8) {
                    Image(systemName: "mic")
                        .font(.system(size: 13, weight: .light))
                        .foregroundStyle(.cyan)
                    Text("Ready to dictate")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.92))
                }

            case .recording:
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color.cyan)
                        .frame(width: 7, height: 7)

                    Text(viewModel.formattedElapsed)
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.92))

                    DictationEdgeLevelMeter(viewModel: viewModel)

                    Spacer(minLength: 4)

                    if viewModel.recordingMode == .persistent {
                        EdgeCircularIconButton(
                            systemImage: "xmark",
                            accessibilityLabel: "Cancel dictation",
                            tooltip: "Cancel",
                            accentTint: .white.opacity(0.85),
                            size: 26
                        ) {
                            viewModel.onCancel?()
                        }

                        EdgeCircularIconButton(
                            systemImage: "stop.fill",
                            accessibilityLabel: "Stop and paste dictation",
                            tooltip: "Stop & Paste",
                            accentTint: .white,
                            fillColor: Color.cyan.opacity(0.78),
                            ringColor: Color.cyan.opacity(0.95),
                            size: 26
                        ) {
                            viewModel.onStop?()
                        }
                    }
                }

                if !viewModel.liveTranscript.isEmpty {
                    DictationEdgeLiveTranscriptView(transcript: viewModel.liveTranscript)
                }

            case .processing:
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.cyan)
                    Text(processingLabel)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                }

            case .formatting:
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(DesignSystem.Colors.accent)
                    Text("Polishing…")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                }

            case .cancelled:
                DictationEdgeUndoButton(viewModel: viewModel)

            case .success:
                HStack(spacing: 7) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(DesignSystem.Colors.successGreen)
                    Text("Pasted")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.94))
                }

            case .noSpeech:
                HStack(spacing: 7) {
                    Image(systemName: "leaf")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                    Text("No speech detected")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }

            case .error(let message):
                HStack(spacing: 7) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DesignSystem.Colors.warningAmber)
                    Text(message)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button {
                        viewModel.onDismiss?()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(width: isCancelled ? 140 : 236, alignment: .leading)
    }

    private var isCancelled: Bool {
        if case .cancelled = viewModel.state { return true }
        return false
    }

    private var processingLabel: String {
        if let message = viewModel.visibleProcessingMessage {
            return message
        }
        switch viewModel.processingLoadCaption {
        case .preparing, .preparingExtended:
            return "Preparing speech model…"
        case .optimizing, .optimizingExtended:
            return "Optimizing model…"
        case .failed:
            return "Model load failed"
        case nil:
            return "Transcribing…"
        }
    }
}

/// Draining countdown capsule button for dictation cancel Undo, matching the
/// meeting tab's "End now" confirmation button style.
private struct DictationEdgeUndoButton: View {
    @Bindable var viewModel: DictationOverlayViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var countdownProgress: CGFloat = 1.0

    private static let buttonHeight: CGFloat = 30

    private var currentFraction: CGFloat {
        let duration = max(viewModel.cancelCountdownDuration, 1.0)
        return min(max(CGFloat(viewModel.cancelTimeRemaining / duration), 0), 1)
    }

    var body: some View {
        Button {
            viewModel.onUndo?()
        } label: {
            Text("Undo")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.cyan)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    Capsule()
                        .fill(Color.white.opacity(0.08))
                        .overlay(
                            GeometryReader { geo in
                                Capsule()
                                    .fill(Color.cyan.opacity(0.28))
                                    .frame(
                                        width: geo.size.width * (reduceMotion ? currentFraction : countdownProgress)
                                    )
                            }
                            .clipShape(Capsule())
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(Color.cyan.opacity(0.55), lineWidth: 0.75)
                        )
                )
                .contentShape(Capsule())
        }
        .buttonStyle(EdgeOrbPressButtonStyle())
        .frame(height: Self.buttonHeight)
        .help("Undo cancel")
        .accessibilityLabel("Undo cancel dictation, \(Int(ceil(viewModel.cancelTimeRemaining))) seconds remaining")
        .onAppear {
            countdownProgress = currentFraction
            guard !reduceMotion, viewModel.cancelTimeRemaining > 0 else { return }
            withAnimation(.linear(duration: viewModel.cancelTimeRemaining)) {
                countdownProgress = 0
            }
        }
    }
}

/// Auto-scrolling live dictation ticker that keeps the newest spoken words
/// pinned in view instead of truncating at the first two lines.
private struct DictationEdgeLiveTranscriptView: View {
    let transcript: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let bottomAnchorID = "liveTranscriptBottom"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(transcript)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.88))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Color.clear
                        .frame(height: 1)
                        .id(Self.bottomAnchorID)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: 42, alignment: .leading)
            .mask(
                VStack(spacing: 0) {
                    LinearGradient(
                        colors: [.clear, .black],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 6)
                    Color.black
                }
            )
            .onAppear {
                proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
            }
            .onChange(of: transcript) { _, _ in
                if reduceMotion {
                    proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
                } else {
                    withAnimation(.easeOut(duration: 0.14)) {
                        proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
                    }
                }
            }
        }
    }
}

/// Isolated leaf so 20 Hz `audioLevel` updates never invalidate the parent drawer.
private struct DictationEdgeLevelMeter: View {
    @Bindable var viewModel: DictationOverlayViewModel

    var body: some View {
        HStack(spacing: 2.5) {
            ForEach(0..<5, id: \.self) { idx in
                let scale = barHeight(index: idx, level: CGFloat(viewModel.audioLevel))
                Capsule()
                    .fill(Color.cyan.opacity(0.92))
                    .frame(width: 2.5, height: scale)
            }
        }
        .frame(height: 16)
        .animation(.easeOut(duration: 0.08), value: viewModel.audioLevel)
    }

    private func barHeight(index: Int, level: CGFloat) -> CGFloat {
        let weights: [CGFloat] = [0.55, 0.85, 1.0, 0.8, 0.5]
        let clamped = min(max(level, 0.08), 1.0)
        return max(4, 16 * clamped * weights[index])
    }
}

// MARK: - Merkaba Pill Icon Bridge

/// Reuses MacParakeet's Core Animation `MerkabaPillIconView` inside the unified
/// edge pill so the meeting rosette, pause dim, collapse, Metatron bloom, and
/// saved checkmark match the signature meeting pill with ~0 SwiftUI CPU overhead.
private struct UnifiedMerkabaIconRepresentable: NSViewRepresentable {
    @Bindable var meetingViewModel: MeetingRecordingPillViewModel
    let revision: Int
    let isIdleDock: Bool
    let onBindLiveGlow: (@escaping (Float) -> Void) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    final class Coordinator {
        var lastState: MeetingRecordingPillViewModel.PillState?
        var lastIdleDock: Bool?
        var lastReduceMotion: Bool?
        var completionScheduled = false
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> MerkabaPillIconView {
        let view = MerkabaPillIconView()
        view.configure(showStem: !isIdleDock)
        onBindLiveGlow { [weak view] level in
            view?.setLiveGlow(level: level)
        }
        applyState(to: view, coordinator: context.coordinator)
        return view
    }

    func updateNSView(_ nsView: MerkabaPillIconView, context: Context) {
        _ = revision
        onBindLiveGlow { [weak nsView] level in
            nsView?.setLiveGlow(level: level)
        }
        applyState(to: nsView, coordinator: context.coordinator)
    }

    private func applyState(to iconView: MerkabaPillIconView, coordinator: Coordinator) {
        let state = meetingViewModel.state
        if coordinator.lastState == state,
            coordinator.lastIdleDock == isIdleDock,
            coordinator.lastReduceMotion == reduceMotion
        {
            return
        }
        coordinator.lastState = state
        coordinator.lastIdleDock = isIdleDock
        coordinator.lastReduceMotion = reduceMotion

        if isIdleDock {
            coordinator.completionScheduled = false
            iconView.alphaValue = 0.88
            iconView.configure(showStem: false)
            iconView.update(isAnimating: false, audioLevel: 0.15)
            return
        }

        switch state {
        case .starting:
            coordinator.completionScheduled = false
            iconView.alphaValue = 0.45
            iconView.configure(showStem: true)
            iconView.update(isAnimating: false, audioLevel: 0)
        case .recording:
            coordinator.completionScheduled = false
            iconView.alphaValue = 1.0
            iconView.configure(showStem: true)
            iconView.update(isAnimating: !reduceMotion, audioLevel: 0)
        case .paused:
            iconView.alphaValue = 0.45
            iconView.configure(showStem: true)
            iconView.update(isAnimating: false, audioLevel: 0)
        case .completing:
            iconView.alphaValue = 1.0
            iconView.configure(showStem: true)
            if !coordinator.completionScheduled {
                coordinator.completionScheduled = true
                iconView.playCompletion(reduceMotion: reduceMotion) { [weak meetingViewModel] in
                    meetingViewModel?.onCompletionAnimationFinished?()
                }
            }
        case .transcribing:
            iconView.alphaValue = 1.0
            iconView.configure(showStem: false)
            iconView.showMetatron(animated: !reduceMotion)
        case .completed:
            iconView.alphaValue = 1.0
            iconView.configure(showStem: false)
            iconView.showCheckmark(animated: !reduceMotion)
        case .idle, .error:
            coordinator.completionScheduled = false
            iconView.alphaValue = 0.9
            iconView.configure(showStem: false)
            iconView.update(isAnimating: false, audioLevel: 0.15)
        }
    }
}
