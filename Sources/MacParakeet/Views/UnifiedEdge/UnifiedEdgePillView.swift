import MacParakeetCore
import MacParakeetViewModels
import SwiftUI

// MARK: - Unified Edge Pill View

struct UnifiedEdgePillView: View {
    @Bindable var viewModel: UnifiedEdgePillViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var standardAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: UnifiedEdgePillAnimation.reduceMotionDuration)
            : .spring(
                response: UnifiedEdgePillAnimation.springResponse,
                dampingFraction: UnifiedEdgePillAnimation.springDamping
            )
    }

    private var meetingContainerAnimation: Animation {
        if viewModel.meetingViewModel.state == .completing {
            return .easeInOut(
                duration: reduceMotion
                    ? UnifiedEdgePillAnimation.meetingCollapseReduceMotionDuration
                    : UnifiedEdgePillAnimation.meetingCollapseDuration
            )
        }
        return standardAnimation
    }

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            edgeSurface
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .environment(\.colorScheme, .dark)
        .animation(standardAnimation, value: viewModel.surfaceMode)
        .animation(standardAnimation, value: viewModel.isSlidOut)
        .animation(standardAnimation, value: viewModel.isMeetingControlsExpanded)
        .animation(meetingContainerAnimation, value: viewModel.isCompactMeetingContainer)
        .animation(standardAnimation, value: viewModel.isCompactMeetingMark)
        .animation(standardAnimation, value: viewModel.dictationViewModel?.pillStateKey)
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
        let tabShape = UnevenRoundedRectangle(
            topLeadingRadius: UnifiedEdgePillMetrics.tuckedTabCornerRadius,
            bottomLeadingRadius: UnifiedEdgePillMetrics.tuckedTabCornerRadius,
            bottomTrailingRadius: 0,
            topTrailingRadius: 0,
            style: .continuous
        )
        return ZStack(alignment: .trailing) {
            tabShape
                .fill(UnifiedEdgePillPalette.tuckedSurface)
                .overlay(
                    tabShape
                        .strokeBorder(tuckedBorderColor, lineWidth: UnifiedEdgePillMetrics.hairlineBorderWidth)
                )
                .frame(
                    width: UnifiedEdgePillMetrics.tuckedTabWidth,
                    height: UnifiedEdgePillMetrics.tuckedTabHeight
                )

            EdgeHandleAccentBar(
                appearance: viewModel.handleAppearance,
                height: UnifiedEdgePillMetrics.handleBarStandardHeight
            )
            .padding(.trailing, UnifiedEdgePillMetrics.tuckedHandleBarTrailingPadding)
        }
        .shadow(
            color: UnifiedEdgePillPalette.tuckedShadow,
            radius: UnifiedEdgePillMetrics.tuckedShadowRadius,
            x: UnifiedEdgePillMetrics.tuckedShadowOffsetX,
            y: UnifiedEdgePillMetrics.tuckedShadowOffsetY
        )
        .accessibilityLabel(tuckedAccessibilityLabel)
    }

    private var tuckedBorderColor: Color {
        switch viewModel.handleAppearance {
        case .idleOrange:
            return UnifiedEdgePillPalette.idleBorder
        case .dictationPulsingBlue:
            return UnifiedEdgePillPalette.dictationBlue.opacity(UnifiedEdgePillPalette.tuckedActiveBorderOpacity)
        case .meetingPulsingRed:
            return UnifiedEdgePillPalette.meetingRed.opacity(UnifiedEdgePillPalette.tuckedActiveBorderOpacity)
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
                EdgeHandleAccentBar(
                    appearance: viewModel.handleAppearance,
                    height: UnifiedEdgePillMetrics.handleBarStandardHeight
                )
                .padding(.trailing, UnifiedEdgePillMetrics.handleBarTrailingPadding)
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
                    height: viewModel.isCompactMeetingContainer
                        ? UnifiedEdgePillMetrics.handleBarCompactHeight
                        : UnifiedEdgePillMetrics.handleBarStandardHeight
                )
                .padding(.trailing, UnifiedEdgePillMetrics.handleBarTrailingPadding)
            } else {
                idleExpandedOrbBar
            }
        }
        .background(capsuleShape.fill(UnifiedEdgePillPalette.capsuleSurface))
        .overlay(
            capsuleShape.strokeBorder(borderColor, lineWidth: UnifiedEdgePillMetrics.capsuleBorderWidth)
        )
        .clipShape(capsuleShape)
        .shadow(
            color: UnifiedEdgePillPalette.capsuleShadow,
            radius: UnifiedEdgePillMetrics.capsuleShadowRadius,
            x: UnifiedEdgePillMetrics.capsuleShadowOffsetX,
            y: UnifiedEdgePillMetrics.capsuleShadowOffsetY
        )
    }

    private var capsuleShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: UnifiedEdgePillMetrics.capsuleCornerRadius,
            bottomLeadingRadius: UnifiedEdgePillMetrics.capsuleCornerRadius,
            bottomTrailingRadius: 0,
            topTrailingRadius: 0,
            style: .continuous
        )
    }

    private var borderColor: Color {
        switch viewModel.handleAppearance {
        case .dictationPulsingBlue:
            return UnifiedEdgePillPalette.dictationBlue.opacity(UnifiedEdgePillPalette.capsuleActiveBorderOpacity)
        case .meetingPulsingRed:
            return UnifiedEdgePillPalette.meetingRed.opacity(UnifiedEdgePillPalette.capsuleActiveBorderOpacity)
        case .idleOrange:
            return UnifiedEdgePillPalette.idleBorder
        }
    }

    // MARK: - Idle Expanded Orb Bar (Matching Circular Icons)

    /// Slides out from the right edge with circular icon buttons matching the
    /// size, shape, and minimalist hairline style of the Merkaba rosette.
    private var idleExpandedOrbBar: some View {
        HStack(spacing: UnifiedEdgePillMetrics.idleOrbSpacing) {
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

            // Signature Merkaba anchor icon matching the circular orb footprint.
            // Dragging vertically moves the anchor; clicking opens MacParakeet.
            Button {
                viewModel.onOpenMainWindow?()
            } label: {
                ZStack {
                    Circle()
                        .fill(UnifiedEdgePillPalette.merkabaOrbFill)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    UnifiedEdgePillPalette.merkabaOrbRing,
                                    lineWidth: UnifiedEdgePillMetrics.hairlineBorderWidth
                                )
                        )
                    UnifiedMerkabaIconRepresentable(
                        meetingViewModel: viewModel.meetingViewModel,
                        revision: viewModel.meetingStateRevision,
                        isIdleDock: true
                    )
                    .frame(
                        width: UnifiedEdgePillMetrics.idleMerkabaIconSize,
                        height: UnifiedEdgePillMetrics.idleMerkabaIconSize
                    )
                }
                .frame(
                    width: UnifiedEdgePillMetrics.idleOrbSize,
                    height: UnifiedEdgePillMetrics.idleOrbSize
                )
                .contentShape(Circle())
            }
            .buttonStyle(EdgeOrbPressButtonStyle())
            .help("Open MacParakeet (drag vertically to move)")
            .accessibilityLabel("Open MacParakeet")

            EdgeHandleAccentBar(
                appearance: viewModel.handleAppearance,
                height: UnifiedEdgePillMetrics.handleBarCompactHeight
            )
        }
        .padding(.leading, UnifiedEdgePillMetrics.idleBarLeadingPadding)
        .padding(.trailing, UnifiedEdgePillMetrics.handleBarTrailingPadding)
        .padding(.vertical, UnifiedEdgePillMetrics.idleBarVerticalPadding)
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
                .frame(
                    width: isCompactMark
                        ? UnifiedEdgePillMetrics.meetingCompactIconSize
                        : UnifiedEdgePillMetrics.meetingStemmedIconWidth,
                    height: isCompactMark
                        ? UnifiedEdgePillMetrics.meetingCompactIconSize
                        : UnifiedEdgePillMetrics.meetingStemmedIconHeight
                )
                .padding(.top, isCompactMark ? 0 : UnifiedEdgePillMetrics.meetingStemmedIconTopPadding)

                if let warning = viewModel.meetingViewModel.mirroredVisibleSourceHealthWarning {
                    Image(systemName: warning.symbolName)
                        .font(.system(size: UnifiedEdgePillMetrics.healthBadgeIconSize, weight: .bold))
                        .foregroundStyle(healthColor(for: warning.severity))
                        .padding(UnifiedEdgePillMetrics.healthBadgePadding)
                        .background(Circle().fill(UnifiedEdgePillPalette.capsuleSurface))
                        .overlay(
                            Circle().strokeBorder(
                                healthColor(for: warning.severity).opacity(0.75),
                                lineWidth: UnifiedEdgePillMetrics.healthBadgeBorderWidth
                            )
                        )
                        .offset(
                            x: UnifiedEdgePillMetrics.healthBadgeOffset,
                            y: UnifiedEdgePillMetrics.healthBadgeOffset
                        )
                }
            }
            .frame(
                width: UnifiedEdgePillMetrics.meetingAnchorWidth,
                height: isCompactContainer
                    ? UnifiedEdgePillMetrics.meetingCompactHeight
                    : UnifiedEdgePillMetrics.meetingTallHeight,
                alignment: isCompactMark ? .center : .top
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(meetingAnchorAccessibilityLabel)
    }

    private var meetingAnchorAccessibilityLabel: String {
        switch viewModel.meetingViewModel.state {
        case .starting:
            return "Starting meeting recording"
        case .recording:
            return "Active meeting recording"
        case .paused:
            return "Meeting recording paused"
        case .completing, .transcribing:
            return "Transcribing meeting"
        case .completed:
            return "Meeting saved to Library"
        case .error:
            return "Meeting recording interrupted"
        case .idle:
            return "MacParakeet"
        }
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
