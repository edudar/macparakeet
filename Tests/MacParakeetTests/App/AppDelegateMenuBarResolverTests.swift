import XCTest
@testable import MacParakeet

@MainActor
final class AppDelegateMenuBarResolverTests: XCTestCase {
    func testResolveMenuBarStatePrioritizesMeetingRecording() {
        let state = AppDelegate.resolveMenuBarState(
            isMeetingRecordingActive: true,
            dictationMenuBarPreference: .processing,
            isTranscribing: true
        )
        XCTAssertEqual(state, .recording)
    }

    func testResolveMenuBarStatePrioritizesDictationRecordingOverTranscribing() {
        let state = AppDelegate.resolveMenuBarState(
            isMeetingRecordingActive: false,
            dictationMenuBarPreference: .recording,
            isTranscribing: true
        )
        XCTAssertEqual(state, .recording)
    }

    func testResolveMenuBarStateUsesDictationProcessingWhenPreferred() {
        let state = AppDelegate.resolveMenuBarState(
            isMeetingRecordingActive: false,
            dictationMenuBarPreference: .processing,
            isTranscribing: false
        )
        XCTAssertEqual(state, .processing)
    }

    func testResolveMenuBarStateUsesProcessingWhenOnlyTranscribing() {
        let state = AppDelegate.resolveMenuBarState(
            isMeetingRecordingActive: false,
            dictationMenuBarPreference: nil,
            isTranscribing: true
        )
        XCTAssertEqual(state, .processing)
    }

    func testResolveMenuBarStateFallsBackToIdle() {
        let state = AppDelegate.resolveMenuBarState(
            isMeetingRecordingActive: false,
            dictationMenuBarPreference: nil,
            isTranscribing: false
        )
        XCTAssertEqual(state, .idle)
    }
}

@MainActor
final class AppWindowCoordinatorActivationPolicyTests: XCTestCase {
    func testMenuBarOnlyModeKeepsDockWhilePrimaryWindowIsVisible() {
        XCTAssertEqual(
            AppWindowCoordinator.activationPolicy(
                menuBarOnlyMode: true,
                hasVisiblePrimaryWindow: true
            ),
            .regular
        )
    }

    func testMenuBarOnlyModeHidesDockWhenNoPrimaryWindowIsVisible() {
        XCTAssertEqual(
            AppWindowCoordinator.activationPolicy(
                menuBarOnlyMode: true,
                hasVisiblePrimaryWindow: false
            ),
            .accessory
        )
    }

    func testDockRemainsAvailableWhenMenuBarOnlyModeIsDisabled() {
        XCTAssertEqual(
            AppWindowCoordinator.activationPolicy(
                menuBarOnlyMode: false,
                hasVisiblePrimaryWindow: false
            ),
            .regular
        )
    }
}

@MainActor
final class AppDelegateFloatingPillVisibilityResolverTests: XCTestCase {
    func testUnifiedModeShowsPersistentPillWhenEitherToggleIsEnabled() {
        let bothOn = AppDelegate.resolveFloatingPillVisibility(
            style: .unified,
            showIdlePill: true,
            showMeetingRecordingPill: true
        )
        XCTAssertEqual(
            bothOn,
            .init(
                showsUnifiedDictationButton: true,
                showsUnifiedMeetingButton: true,
                showUnifiedPersistent: true,
                hideUnifiedOnlyIfIdle: false,
                showStandardIdlePill: false
            )
        )

        let dictationOnly = AppDelegate.resolveFloatingPillVisibility(
            style: .unified,
            showIdlePill: true,
            showMeetingRecordingPill: false
        )
        XCTAssertEqual(
            dictationOnly,
            .init(
                showsUnifiedDictationButton: true,
                showsUnifiedMeetingButton: false,
                showUnifiedPersistent: true,
                hideUnifiedOnlyIfIdle: false,
                showStandardIdlePill: false
            )
        )

        let meetingOnly = AppDelegate.resolveFloatingPillVisibility(
            style: .unified,
            showIdlePill: false,
            showMeetingRecordingPill: true
        )
        XCTAssertEqual(
            meetingOnly,
            .init(
                showsUnifiedDictationButton: false,
                showsUnifiedMeetingButton: true,
                showUnifiedPersistent: true,
                hideUnifiedOnlyIfIdle: false,
                showStandardIdlePill: false
            )
        )
    }

    func testUnifiedModeHidesPillWhenBothTogglesAreOffWithoutInterruptingActiveSession() {
        let bothOff = AppDelegate.resolveFloatingPillVisibility(
            style: .unified,
            showIdlePill: false,
            showMeetingRecordingPill: false
        )
        XCTAssertEqual(
            bothOff,
            .init(
                showsUnifiedDictationButton: false,
                showsUnifiedMeetingButton: false,
                showUnifiedPersistent: false,
                hideUnifiedOnlyIfIdle: true,
                showStandardIdlePill: false
            )
        )
    }

    func testStandardModeHidesUnifiedPillAndFollowsShowIdlePillForDictation() {
        let dictationOn = AppDelegate.resolveFloatingPillVisibility(
            style: .standard,
            showIdlePill: true,
            showMeetingRecordingPill: false
        )
        XCTAssertEqual(
            dictationOn,
            .init(
                showsUnifiedDictationButton: true,
                showsUnifiedMeetingButton: false,
                showUnifiedPersistent: false,
                hideUnifiedOnlyIfIdle: false,
                showStandardIdlePill: true
            )
        )

        let dictationOff = AppDelegate.resolveFloatingPillVisibility(
            style: .standard,
            showIdlePill: false,
            showMeetingRecordingPill: true
        )
        XCTAssertEqual(
            dictationOff,
            .init(
                showsUnifiedDictationButton: false,
                showsUnifiedMeetingButton: true,
                showUnifiedPersistent: false,
                hideUnifiedOnlyIfIdle: false,
                showStandardIdlePill: false
            )
        )
    }
}
