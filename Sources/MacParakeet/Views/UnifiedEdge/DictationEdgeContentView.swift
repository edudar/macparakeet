import MacParakeetViewModels
import SwiftUI

// MARK: - Active Dictation Slide-Out Content

struct DictationEdgeContentView: View {
    @Bindable var viewModel: DictationOverlayViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: UnifiedEdgePillMetrics.dictationContentSpacing) {
            switch viewModel.state {
            case .ready:
                HStack(spacing: UnifiedEdgePillMetrics.dictationContentSpacing) {
                    Image(systemName: "mic")
                        .font(.system(size: UnifiedEdgePillMetrics.iconFontSize, weight: .light))
                        .foregroundStyle(.cyan)
                    Text("Ready to dictate")
                        .font(.system(size: UnifiedEdgePillMetrics.bodyFontSize, weight: .medium))
                        .foregroundStyle(.white.opacity(0.92))
                }

            case .recording:
                HStack(spacing: UnifiedEdgePillMetrics.dictationContentSpacing) {
                    Circle()
                        .fill(Color.cyan)
                        .frame(
                            width: UnifiedEdgePillMetrics.dictationStatusDotSize,
                            height: UnifiedEdgePillMetrics.dictationStatusDotSize
                        )

                    Text(viewModel.formattedElapsed)
                        .font(.system(size: UnifiedEdgePillMetrics.statusFontSize, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.92))

                    DictationEdgeLevelMeter(viewModel: viewModel)

                    Spacer(minLength: UnifiedEdgePillMetrics.dictationTrailingMinSpacing)

                    if viewModel.recordingMode == .persistent {
                        EdgeCircularIconButton(
                            systemImage: "xmark",
                            accessibilityLabel: "Cancel dictation",
                            tooltip: "Cancel",
                            accentTint: .white.opacity(0.85),
                            size: UnifiedEdgePillMetrics.dictationActionButtonSize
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
                            size: UnifiedEdgePillMetrics.dictationActionButtonSize
                        ) {
                            viewModel.onStop?()
                        }
                    }
                }

                if !viewModel.liveTranscript.isEmpty {
                    DictationEdgeLiveTranscriptView(transcript: viewModel.liveTranscript)
                } else if viewModel.sessionKind == .command {
                    Text(viewModel.commandPromptText)
                        .font(.system(size: UnifiedEdgePillMetrics.statusFontSize))
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                }

            case .processing:
                HStack(spacing: UnifiedEdgePillMetrics.dictationContentSpacing) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.cyan)
                    Text(processingLabel)
                        .font(.system(size: UnifiedEdgePillMetrics.statusFontSize, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                }

            case .formatting:
                HStack(spacing: UnifiedEdgePillMetrics.dictationContentSpacing) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(DesignSystem.Colors.accent)
                    Text("Polishing…")
                        .font(.system(size: UnifiedEdgePillMetrics.statusFontSize, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                }

            case .cancelled:
                DictationEdgeUndoButton(viewModel: viewModel)

            case .success:
                HStack(spacing: UnifiedEdgePillMetrics.dictationCompactRowSpacing) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: UnifiedEdgePillMetrics.iconFontSize, weight: .semibold))
                        .foregroundStyle(DesignSystem.Colors.successGreen)
                    Text("Pasted")
                        .font(.system(size: UnifiedEdgePillMetrics.bodyFontSize, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.94))
                }

            case .noSpeech:
                HStack(spacing: UnifiedEdgePillMetrics.dictationCompactRowSpacing) {
                    Image(systemName: "leaf")
                        .font(.system(size: UnifiedEdgePillMetrics.bodyFontSize, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                    Text("No speech detected")
                        .font(.system(size: UnifiedEdgePillMetrics.statusFontSize, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }

            case .error(let message):
                HStack(spacing: UnifiedEdgePillMetrics.dictationCompactRowSpacing) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: UnifiedEdgePillMetrics.bodyFontSize, weight: .semibold))
                        .foregroundStyle(DesignSystem.Colors.warningAmber)
                    Text(message)
                        .font(.system(size: UnifiedEdgePillMetrics.statusFontSize, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(UnifiedEdgePillMetrics.dictationErrorLineLimit)
                    Spacer(minLength: UnifiedEdgePillMetrics.dictationTrailingMinSpacing)
                    Button {
                        viewModel.onDismiss?()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: UnifiedEdgePillMetrics.dismissIconFontSize, weight: .bold))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .buttonStyle(.plain)
                    .help("Dismiss")
                    .accessibilityLabel("Dismiss error")
                }
            }
        }
        .padding(.horizontal, UnifiedEdgePillMetrics.dictationDrawerHorizontalPadding)
        .padding(.vertical, UnifiedEdgePillMetrics.dictationDrawerVerticalPadding)
        .frame(
            width: isCancelled
                ? UnifiedEdgePillMetrics.dictationCancelledDrawerWidth
                : UnifiedEdgePillMetrics.dictationDrawerWidth,
            alignment: .leading
        )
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

// MARK: - Dictation Undo Countdown Button

/// Draining countdown capsule button for dictation cancel Undo, matching the
/// meeting tab's "End now" confirmation button style.
private struct DictationEdgeUndoButton: View {
    @Bindable var viewModel: DictationOverlayViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var countdownProgress: CGFloat = 1.0

    private var currentFraction: CGFloat {
        let duration = max(viewModel.cancelCountdownDuration, UnifiedEdgePillMetrics.minCancelCountdownDuration)
        return min(max(CGFloat(viewModel.cancelTimeRemaining / duration), 0), 1)
    }

    var body: some View {
        Button {
            viewModel.onUndo?()
        } label: {
            Text("Undo")
                .font(.system(size: UnifiedEdgePillMetrics.statusFontSize, weight: .semibold))
                .foregroundStyle(.cyan)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    Capsule()
                        .fill(UnifiedEdgePillPalette.confirmationTrackFill)
                        .overlay(
                            GeometryReader { geo in
                                Capsule()
                                    .fill(UnifiedEdgePillPalette.undoConfirmDrainFill)
                                    .frame(
                                        width: geo.size.width * (reduceMotion ? currentFraction : countdownProgress)
                                    )
                            }
                            .clipShape(Capsule())
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    Color.cyan.opacity(UnifiedEdgePillPalette.confirmationBorderOpacity),
                                    lineWidth: UnifiedEdgePillMetrics.hairlineBorderWidth
                                )
                        )
                )
                .contentShape(Capsule())
        }
        .buttonStyle(EdgeOrbPressButtonStyle())
        .frame(height: UnifiedEdgePillMetrics.confirmationButtonHeight)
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

// MARK: - Live Transcript Ticker & Audio Level Meter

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
                        .font(.system(size: UnifiedEdgePillMetrics.statusFontSize))
                        .foregroundStyle(.white.opacity(0.88))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Color.clear
                        .frame(height: UnifiedEdgePillMetrics.dictationLiveTranscriptAnchorHeight)
                        .id(Self.bottomAnchorID)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: UnifiedEdgePillMetrics.dictationLiveTranscriptMaxHeight, alignment: .leading)
            .mask(
                VStack(spacing: 0) {
                    LinearGradient(
                        colors: [.clear, .black],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: UnifiedEdgePillMetrics.dictationLiveTranscriptFadeHeight)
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
                    withAnimation(.easeOut(duration: UnifiedEdgePillAnimation.liveTranscriptScrollDuration)) {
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
        HStack(spacing: UnifiedEdgePillMetrics.dictationLevelMeterBarSpacing) {
            ForEach(UnifiedEdgePillMetrics.dictationLevelMeterBarWeights.indices, id: \.self) { idx in
                let scale = barHeight(index: idx, level: CGFloat(viewModel.audioLevel))
                Capsule()
                    .fill(Color.cyan.opacity(0.92))
                    .frame(width: UnifiedEdgePillMetrics.dictationLevelMeterBarWidth, height: scale)
            }
        }
        .frame(height: UnifiedEdgePillMetrics.dictationLevelMeterHeight)
        .animation(.easeOut(duration: UnifiedEdgePillAnimation.levelMeterDuration), value: viewModel.audioLevel)
    }

    private func barHeight(index: Int, level: CGFloat) -> CGFloat {
        let clamped = min(max(level, UnifiedEdgePillMetrics.dictationLevelMeterMinLevel), 1.0)
        return max(
            UnifiedEdgePillMetrics.dictationLevelMeterMinBarHeight,
            UnifiedEdgePillMetrics.dictationLevelMeterHeight
                * clamped
                * UnifiedEdgePillMetrics.dictationLevelMeterBarWeights[index]
        )
    }
}
