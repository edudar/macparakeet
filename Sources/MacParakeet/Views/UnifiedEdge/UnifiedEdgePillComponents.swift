import AppKit
import MacParakeetViewModels
import SwiftUI

// MARK: - Right-Edge Status Handle Bar

/// Vertical status lip on the right edge: steady orange when idle, pulsing blue
/// during active dictation, and pulsing red during active meeting recording.
struct EdgeHandleAccentBar: View {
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
            return UnifiedEdgePillPalette.dictationBlue
        case .meetingPulsingRed:
            return UnifiedEdgePillPalette.meetingRed
        }
    }

    var body: some View {
        TimelineView(
            .animation(
                minimumInterval: 1.0 / UnifiedEdgePillAnimation.handlePulseFrameRate,
                paused: !isPulsing || reduceMotion
            )
        ) { context in
            let pulse = pulseFactor(at: context.date)
            let fillOpacity = isPulsing
                ? (UnifiedEdgePillAnimation.handlePulseMinOpacity
                    + UnifiedEdgePillAnimation.handlePulseOpacityRange * pulse)
                : UnifiedEdgePillAnimation.handleIdleOpacity
            RoundedRectangle(cornerRadius: UnifiedEdgePillMetrics.handleBarCornerRadius, style: .continuous)
                .fill(baseColor.opacity(fillOpacity))
                .frame(width: UnifiedEdgePillMetrics.handleBarWidth, height: height)
                .shadow(
                    color: isPulsing
                        ? baseColor.opacity(UnifiedEdgePillAnimation.handlePulseShadowOpacity * pulse)
                        : .clear,
                    radius: isPulsing ? UnifiedEdgePillMetrics.handleBarPulseShadowRadius : 0,
                    x: 0,
                    y: 0
                )
        }
    }

    private func pulseFactor(at date: Date) -> Double {
        guard isPulsing, !reduceMotion else { return 1.0 }
        let phase = date.timeIntervalSinceReferenceDate
            * (.pi * 2.0 / UnifiedEdgePillAnimation.handlePulsePeriodSeconds)
        return 0.5 + 0.5 * sin(phase)
    }
}

// MARK: - Circular Orb Icon Button

/// Circular button matching the orb geometry and translucent hairline aesthetic
/// of the Merkaba rosette emblem.
struct EdgeCircularIconButton: View {
    let systemImage: String
    let accessibilityLabel: String
    let tooltip: String
    let accentTint: Color
    var fillColor: Color = UnifiedEdgePillPalette.orbDefaultFill
    var ringColor: Color = UnifiedEdgePillPalette.orbDefaultRing
    var size: CGFloat = UnifiedEdgePillMetrics.idleOrbSize
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(fillColor)
                    .overlay(
                        Circle()
                            .strokeBorder(ringColor, lineWidth: UnifiedEdgePillMetrics.hairlineBorderWidth)
                    )

                Image(systemName: systemImage)
                    .font(.system(size: size * UnifiedEdgePillMetrics.orbIconScaleRatio, weight: .light))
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

struct EdgeOrbPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? UnifiedEdgePillAnimation.orbPressScale : 1.0)
            .brightness(configuration.isPressed ? UnifiedEdgePillAnimation.orbPressBrightness : 0)
            .animation(.easeOut(duration: UnifiedEdgePillAnimation.orbPressDuration), value: configuration.isPressed)
    }
}

// MARK: - Merkaba Pill Icon Bridge

/// Reuses MacParakeet's Core Animation `MerkabaPillIconView` inside the unified
/// edge pill so the meeting rosette, pause dim, collapse, Metatron bloom, and
/// saved checkmark match the signature meeting pill with ~0 SwiftUI CPU overhead.
struct UnifiedMerkabaIconRepresentable: NSViewRepresentable {
    @Bindable var meetingViewModel: MeetingRecordingPillViewModel
    let revision: Int
    let isIdleDock: Bool
    var onBindLiveGlow: ((@escaping (Float) -> Void) -> Void)?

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
        if !isIdleDock {
            onBindLiveGlow? { [weak view] level in
                view?.setLiveGlow(level: level)
            }
        }
        applyState(to: view, coordinator: context.coordinator)
        return view
    }

    func updateNSView(_ nsView: MerkabaPillIconView, context: Context) {
        _ = revision
        if !isIdleDock {
            onBindLiveGlow? { [weak nsView] level in
                nsView?.setLiveGlow(level: level)
            }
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
            iconView.alphaValue = UnifiedEdgePillMetrics.merkabaIdleDockAlpha
            iconView.configure(showStem: false)
            iconView.update(isAnimating: false, audioLevel: UnifiedEdgePillMetrics.merkabaIdleAudioLevel)
            return
        }

        switch state {
        case .starting:
            coordinator.completionScheduled = false
            iconView.alphaValue = UnifiedEdgePillMetrics.merkabaDimmedAlpha
            iconView.configure(showStem: true)
            iconView.update(isAnimating: false, audioLevel: 0)
        case .recording:
            coordinator.completionScheduled = false
            iconView.alphaValue = 1.0
            iconView.configure(showStem: true)
            iconView.update(isAnimating: !reduceMotion, audioLevel: 0)
        case .paused:
            iconView.alphaValue = UnifiedEdgePillMetrics.merkabaDimmedAlpha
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
            iconView.alphaValue = UnifiedEdgePillMetrics.merkabaInactiveAlpha
            iconView.configure(showStem: false)
            iconView.update(isAnimating: false, audioLevel: UnifiedEdgePillMetrics.merkabaIdleAudioLevel)
        }
    }
}
