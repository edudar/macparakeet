import MacParakeetViewModels
import SwiftUI

// MARK: - Active Meeting Slide-Out Controls

struct MeetingEdgeActionsView: View {
    @Bindable var viewModel: MeetingRecordingPillViewModel
    let onOpenPanel: () -> Void
    let onPauseToggle: () -> Void
    let onStop: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirmingStop = false
    @State private var stopCountdownProgress: CGFloat = 1.0
    @State private var revertStopTask: Task<Void, Never>?

    private var confirmationTransition: AnyTransition {
        reduceMotion
            ? .opacity
            : .scale(scale: UnifiedEdgePillAnimation.confirmationTransitionScale).combined(with: .opacity)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: UnifiedEdgePillMetrics.meetingActionsSpacing) {
            HStack(spacing: UnifiedEdgePillMetrics.meetingStatusSpacing) {
                Circle()
                    .fill(viewModel.isPaused ? Color.orange : Color.red)
                    .frame(
                        width: UnifiedEdgePillMetrics.meetingStatusDotSize,
                        height: UnifiedEdgePillMetrics.meetingStatusDotSize
                    )

                Text(statusText)
                    .font(.system(size: UnifiedEdgePillMetrics.statusFontSize, weight: .medium).monospacedDigit())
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
                            .font(.system(size: UnifiedEdgePillMetrics.statusFontSize, weight: .semibold))
                            .foregroundStyle(DesignSystem.Colors.errorRed)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(
                                Capsule()
                                    .fill(UnifiedEdgePillPalette.confirmationTrackFill)
                                    .overlay(
                                        GeometryReader { geo in
                                            Capsule()
                                                .fill(UnifiedEdgePillPalette.stopConfirmDrainFill)
                                                .frame(
                                                    width: geo.size.width * (reduceMotion ? 1.0 : stopCountdownProgress)
                                                )
                                        }
                                        .clipShape(Capsule())
                                    )
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(
                                                DesignSystem.Colors.errorRed.opacity(
                                                    UnifiedEdgePillPalette.confirmationBorderOpacity
                                                ),
                                                lineWidth: UnifiedEdgePillMetrics.hairlineBorderWidth
                                            )
                                    )
                            )
                            .contentShape(Capsule())
                    }
                    .buttonStyle(EdgeOrbPressButtonStyle())
                    .help("End recording now")
                    .accessibilityLabel("Confirm ending recording")
                    .transition(confirmationTransition)
                    .onAppear {
                        stopCountdownProgress = 1.0
                        guard !reduceMotion else { return }
                        withAnimation(.linear(duration: UnifiedEdgePillMetrics.meetingStopConfirmDuration)) {
                            stopCountdownProgress = 0
                        }
                    }
                } else {
                    HStack(spacing: UnifiedEdgePillMetrics.meetingActionsSpacing) {
                        EdgeCircularIconButton(
                            systemImage: "sidebar.right",
                            accessibilityLabel: "Open meeting panel",
                            tooltip: "Open Meeting Panel",
                            accentTint: .white.opacity(0.90),
                            size: UnifiedEdgePillMetrics.meetingActionsButtonSize,
                            action: onOpenPanel
                        )

                        if viewModel.canTogglePause {
                            EdgeCircularIconButton(
                                systemImage: viewModel.isPaused ? "play" : "pause",
                                accessibilityLabel: viewModel.isPaused ? "Resume meeting recording" : "Pause meeting recording",
                                tooltip: viewModel.isPaused ? "Resume" : "Pause",
                                accentTint: .white.opacity(0.90),
                                size: UnifiedEdgePillMetrics.meetingActionsButtonSize,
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
                            size: UnifiedEdgePillMetrics.meetingActionsButtonSize,
                            action: beginStopConfirmation
                        )
                    }
                    .transition(confirmationTransition)
                }
            }
            .frame(height: UnifiedEdgePillMetrics.confirmationButtonHeight)
        }
        .padding(.leading, UnifiedEdgePillMetrics.meetingActionsLeadingPadding)
        .padding(.trailing, UnifiedEdgePillMetrics.meetingActionsTrailingPadding)
        .padding(.vertical, UnifiedEdgePillMetrics.meetingActionsVerticalPadding)
        .frame(width: UnifiedEdgePillMetrics.meetingActionsWidth)
        .onDisappear {
            revertStopTask?.cancel()
            revertStopTask = nil
            confirmingStop = false
        }
    }

    private func beginStopConfirmation() {
        stopCountdownProgress = 1.0
        withAnimation(
            reduceMotion
                ? .easeOut(duration: UnifiedEdgePillAnimation.reduceMotionDuration)
                : .spring(
                    response: UnifiedEdgePillAnimation.confirmationTransitionResponse,
                    dampingFraction: UnifiedEdgePillAnimation.confirmationTransitionDamping
                )
        ) {
            confirmingStop = true
        }
        revertStopTask?.cancel()
        revertStopTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(UnifiedEdgePillMetrics.meetingStopConfirmDuration))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: UnifiedEdgePillAnimation.confirmationRevertFadeDuration)) {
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
