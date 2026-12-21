import SwiftUI

// MARK: - Unified Edge Pill Metrics

enum UnifiedEdgePillMetrics {
    // Panel canvas & screen positioning
    static let panelWidth: CGFloat = 264
    static let panelHeight: CGFloat = 148
    static let verticalScreenMargin: CGFloat = 12
    static let defaultVerticalFraction: CGFloat = 0.5
    static let dragThresholdPoints: CGFloat = 4

    // Tucked (docked) right-edge handle
    static let tuckedTabWidth: CGFloat = 10
    static let tuckedTabHeight: CGFloat = 48
    static let tuckedTabCornerRadius: CGFloat = 7
    static let hairlineBorderWidth: CGFloat = 0.75
    static let tuckedHandleBarTrailingPadding: CGFloat = 3
    static let tuckedHitWidth: CGFloat = 18
    static let compactHitHeight: CGFloat = 64
    static let tuckedShadowRadius: CGFloat = 6
    static let tuckedShadowOffsetX: CGFloat = -2
    static let tuckedShadowOffsetY: CGFloat = 2

    // Expanded capsule chrome & status handle bar
    static let capsuleCornerRadius: CGFloat = 24
    static let capsuleBorderWidth: CGFloat = 1
    static let capsuleShadowRadius: CGFloat = 12
    static let capsuleShadowOffsetX: CGFloat = -4
    static let capsuleShadowOffsetY: CGFloat = 4
    static let handleBarWidth: CGFloat = 3
    static let handleBarCornerRadius: CGFloat = 1.5
    static let handleBarStandardHeight: CGFloat = 28
    static let handleBarCompactHeight: CGFloat = 24
    static let handleBarTrailingPadding: CGFloat = 5
    static let handleBarPulseShadowRadius: CGFloat = 4

    // Idle expanded orb bar
    static let idleOrbSize: CGFloat = 34
    static let idleOrbSpacing: CGFloat = 8
    static let idleMerkabaIconSize: CGFloat = 24
    static let idleBarLeadingPadding: CGFloat = 10
    static let idleBarVerticalPadding: CGFloat = 9
    static let idleBaseHitWidth: CGFloat = 68
    static let idleActionButtonHitStride: CGFloat = idleOrbSize + idleOrbSpacing
    static let orbIconScaleRatio: CGFloat = 0.41

    // Meeting anchor & slide-out actions
    static let meetingAnchorWidth: CGFloat = 52
    static let meetingTallHeight: CGFloat = 86
    static let meetingCompactHeight: CGFloat = 52
    static let meetingStemmedIconWidth: CGFloat = 30
    static let meetingStemmedIconHeight: CGFloat = 74
    static let meetingStemmedIconTopPadding: CGFloat = 6
    static let meetingCompactIconSize: CGFloat = 36
    static let meetingActionsWidth: CGFloat = 140
    static let meetingActionsButtonSize: CGFloat = 30
    static let meetingActionsSpacing: CGFloat = 8
    static let meetingActionsLeadingPadding: CGFloat = 14
    static let meetingActionsTrailingPadding: CGFloat = 4
    static let meetingActionsVerticalPadding: CGFloat = 10
    static let meetingExpandedHitWidth: CGFloat = 216
    static let meetingTallHitHeight: CGFloat = 104
    static let meetingAnchorTallHitWidth: CGFloat = 72
    static let meetingCompactHitWidth: CGFloat = 68
    static let meetingStatusDotSize: CGFloat = 6
    static let meetingStatusSpacing: CGFloat = 6
    static let healthBadgeIconSize: CGFloat = 9
    static let healthBadgePadding: CGFloat = 3
    static let healthBadgeBorderWidth: CGFloat = 1
    static let healthBadgeOffset: CGFloat = 2

    // Dictation slide-out drawer
    static let dictationDrawerWidth: CGFloat = 236
    static let dictationCancelledDrawerWidth: CGFloat = 140
    static let dictationDrawerHorizontalPadding: CGFloat = 14
    static let dictationDrawerVerticalPadding: CGFloat = 12
    static let dictationContentSpacing: CGFloat = 8
    static let dictationCompactRowSpacing: CGFloat = 7
    static let dictationTrailingMinSpacing: CGFloat = 4
    static let dictationActionButtonSize: CGFloat = 26
    static let dictationStatusDotSize: CGFloat = 7
    static let dictationDrawerHitWidth: CGFloat = 254
    static let dictationDrawerHitHeight: CGFloat = 124
    static let dictationCancelledHitWidth: CGFloat = 156
    static let dictationLiveTranscriptMaxHeight: CGFloat = 42
    static let dictationLiveTranscriptFadeHeight: CGFloat = 6
    static let dictationLiveTranscriptAnchorHeight: CGFloat = 1
    static let dictationErrorLineLimit: Int = 2
    static let dictationLevelMeterBarWidth: CGFloat = 2.5
    static let dictationLevelMeterBarSpacing: CGFloat = 2.5
    static let dictationLevelMeterHeight: CGFloat = 16
    static let dictationLevelMeterMinBarHeight: CGFloat = 4
    static let dictationLevelMeterMinLevel: CGFloat = 0.08
    static let dictationLevelMeterBarWeights: [CGFloat] = [0.55, 0.85, 1.0, 0.8, 0.5]

    // Confirmation / Undo buttons & typography
    static let confirmationButtonHeight: CGFloat = 30
    static let meetingStopConfirmDuration: Double = 3.0
    static let minCancelCountdownDuration: Double = 1.0
    static let statusFontSize: CGFloat = 11
    static let bodyFontSize: CGFloat = 12
    static let iconFontSize: CGFloat = 13
    static let dismissIconFontSize: CGFloat = 9
    static let contextMenuSymbolPointSize: CGFloat = 13

    // Merkaba icon states
    static let merkabaIdleDockAlpha: CGFloat = 0.88
    static let merkabaDimmedAlpha: CGFloat = 0.45
    static let merkabaInactiveAlpha: CGFloat = 0.90
    static let merkabaIdleAudioLevel: Float = 0.15
}

// MARK: - Unified Edge Pill Animation

enum UnifiedEdgePillAnimation {
    static let springResponse: Double = 0.24
    static let springDamping: Double = 0.85
    static let reduceMotionDuration: Double = 0.14
    static let meetingCollapseDuration: Double = 0.85
    static let meetingCollapseReduceMotionDuration: Double = 0.4
    static let confirmationTransitionResponse: Double = 0.25
    static let confirmationTransitionDamping: Double = 0.8
    static let confirmationTransitionScale: CGFloat = 0.92
    static let confirmationRevertFadeDuration: Double = 0.2
    static let handlePulsePeriodSeconds: Double = 2.4
    static let handlePulseFrameRate: Double = 20.0
    static let handlePulseMinOpacity: Double = 0.38
    static let handlePulseOpacityRange: Double = 0.62
    static let handleIdleOpacity: Double = 0.90
    static let handlePulseShadowOpacity: Double = 0.65
    static let orbPressDuration: Double = 0.12
    static let orbPressScale: CGFloat = 0.92
    static let orbPressBrightness: Double = 0.14
    static let levelMeterDuration: Double = 0.08
    static let liveTranscriptScrollDuration: Double = 0.14
    static let collapseGraceDuration: Duration = .milliseconds(220)
    static let screenFollowDwellDuration: Duration = .milliseconds(160)
}

// MARK: - Unified Edge Pill Palette

enum UnifiedEdgePillPalette {
    static let dictationBlue = Color(red: 0.24, green: 0.58, blue: 1.0)
    static let meetingRed = Color(red: 1.0, green: 0.27, blue: 0.23)
    /// Always-dark surface error red (matches `DesignSystem.Colors.errorRed` dark
    /// variant) so "End now" stays legible on the dark edge capsule in Light Mode too.
    static let confirmRed = Color(red: 0.97, green: 0.44, blue: 0.44)

    static let tuckedSurface = Color.black.opacity(0.86)
    static let capsuleSurface = Color.black.opacity(0.92)
    static let idleBorder = Color.white.opacity(0.24)
    static let tuckedActiveBorderOpacity: Double = 0.55
    static let capsuleActiveBorderOpacity: Double = 0.48
    static let tuckedShadow = Color.black.opacity(0.35)
    static let capsuleShadow = Color.black.opacity(0.45)

    static let orbDefaultFill = Color.white.opacity(0.05)
    static let orbDefaultRing = Color.white.opacity(0.20)
    static let merkabaOrbFill = Color.white.opacity(0.04)
    static let merkabaOrbRing = Color.white.opacity(0.18)

    static let confirmationTrackFill = Color.white.opacity(0.08)
    static let confirmationBorderOpacity: Double = 0.55
    static let stopConfirmDrainFill = Color.red.opacity(0.30)
    static let undoConfirmDrainFill = Color.cyan.opacity(0.28)
}
