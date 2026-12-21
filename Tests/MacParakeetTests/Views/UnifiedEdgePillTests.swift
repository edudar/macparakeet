import XCTest
@testable import MacParakeet
import MacParakeetCore
import MacParakeetViewModels

@MainActor
final class UnifiedEdgePillTests: XCTestCase {
    private func makeIsolatedDefaults(function: String = #function) -> UserDefaults {
        let suiteName = "macparakeet.tests.UnifiedEdgePillTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        addTeardownBlock {
            defaults.removePersistentDomain(forName: suiteName)
        }
        return defaults
    }

    func testIdleHoverTransitionsBetweenDockedAndExpanded() {
        let meetingVM = MeetingRecordingPillViewModel()
        let controller = UnifiedEdgePillController(
            meetingViewModel: meetingVM,
            defaults: makeIsolatedDefaults()
        )

        XCTAssertEqual(controller.viewModel.surfaceMode, .idleDocked)
        XCTAssertFalse(controller.viewModel.isSlidOut)

        let dockedRect = controller.currentActiveHitRect()
        XCTAssertGreaterThan(dockedRect.width, 0)
        XCTAssertGreaterThan(dockedRect.height, 0)
        XCTAssertEqual(dockedRect.maxX, UnifiedEdgePillMetrics.panelWidth, accuracy: 0.001)

        controller.viewModel.isHovered = true

        XCTAssertEqual(controller.viewModel.surfaceMode, .idleExpanded)
        XCTAssertTrue(controller.viewModel.isSlidOut)
        let expandedRect = controller.currentActiveHitRect()
        XCTAssertGreaterThan(expandedRect.width, dockedRect.width)
        XCTAssertEqual(expandedRect.height, dockedRect.height)
        XCTAssertEqual(expandedRect.maxX, UnifiedEdgePillMetrics.panelWidth, accuracy: 0.001)
        XCTAssertLessThanOrEqual(expandedRect.width, UnifiedEdgePillMetrics.panelWidth)

        controller.viewModel.isHovered = false
        XCTAssertEqual(controller.viewModel.surfaceMode, .idleDocked)
    }

    func testDraggingKeepsSurfaceExpandedWithoutHover() {
        let meetingVM = MeetingRecordingPillViewModel()
        let controller = UnifiedEdgePillController(
            meetingViewModel: meetingVM,
            defaults: makeIsolatedDefaults()
        )

        XCTAssertEqual(controller.viewModel.surfaceMode, .idleDocked)

        controller.viewModel.isDragging = true
        XCTAssertEqual(controller.viewModel.surfaceMode, .idleExpanded)
        XCTAssertTrue(controller.viewModel.isSlidOut)

        controller.viewModel.isDragging = false
        XCTAssertEqual(controller.viewModel.surfaceMode, .idleDocked)
    }

    func testVerticalFractionClampingGeometryAndPersistence() {
        let defaults = makeIsolatedDefaults()
        let meetingVM = MeetingRecordingPillViewModel()
        let controller = UnifiedEdgePillController(
            meetingViewModel: meetingVM,
            defaults: defaults
        )

        XCTAssertEqual(controller.verticalFraction, 0.5, accuracy: 0.0001)
        XCTAssertEqual(UnifiedEdgePillController.clampFraction(-0.4), 0.0, accuracy: 0.0001)
        XCTAssertEqual(UnifiedEdgePillController.clampFraction(1.6), 1.0, accuracy: 0.0001)

        let visibleFrame = NSRect(x: 0, y: 40, width: 1728, height: 1040)
        let bottomOrigin = UnifiedEdgePillController.panelOrigin(for: visibleFrame, verticalFraction: 0.0)
        let topOrigin = UnifiedEdgePillController.panelOrigin(for: visibleFrame, verticalFraction: 1.0)
        let midOrigin = UnifiedEdgePillController.panelOrigin(for: visibleFrame, verticalFraction: 0.72)

        // Anchored flush to the right edge of the visible frame and kept inside its vertical bounds.
        XCTAssertEqual(bottomOrigin.x + UnifiedEdgePillMetrics.panelWidth, visibleFrame.maxX, accuracy: 0.001)
        XCTAssertEqual(bottomOrigin.x, topOrigin.x, accuracy: 0.001)
        XCTAssertGreaterThanOrEqual(bottomOrigin.y, visibleFrame.minY)
        XCTAssertLessThanOrEqual(topOrigin.y + UnifiedEdgePillMetrics.panelHeight, visibleFrame.maxY)
        XCTAssertLessThan(bottomOrigin.y, midOrigin.y)
        XCTAssertLessThan(midOrigin.y, topOrigin.y)
        XCTAssertEqual(
            UnifiedEdgePillController.verticalFraction(forOriginY: midOrigin.y, in: visibleFrame),
            0.72,
            accuracy: 0.0001
        )

        controller.setVerticalFraction(0.82)
        XCTAssertEqual(controller.verticalFraction, 0.82, accuracy: 0.0001)

        // Clamps out-of-range values when persisting.
        controller.setVerticalFraction(2.5)
        XCTAssertEqual(controller.verticalFraction, 1.0, accuracy: 0.0001)

        controller.setVerticalFraction(0.28)
        let restored = UnifiedEdgePillController(
            meetingViewModel: MeetingRecordingPillViewModel(),
            defaults: defaults
        )
        XCTAssertEqual(restored.verticalFraction, 0.28, accuracy: 0.0001)
    }

    func testDictationAdapterAttachesAndReturnsToIdleDockedWithoutHiding() {
        let meetingVM = MeetingRecordingPillViewModel()
        let controller = UnifiedEdgePillController(
            meetingViewModel: meetingVM,
            defaults: makeIsolatedDefaults()
        )
        let dictationVM = DictationOverlayViewModel()
        let adapter = controller.makeDictationOverlayAdapter(for: dictationVM)

        XCTAssertEqual(controller.viewModel.handleAppearance, .idleOrange)

        dictationVM.state = .recording
        adapter.show()
        XCTAssertEqual(controller.viewModel.surfaceMode, .dictation)
        XCTAssertEqual(controller.viewModel.handleAppearance, .dictationPulsingBlue)
        XCTAssertTrue(controller.viewModel.dictationViewModel === dictationVM)
        // Tucked away when not hovered, even while dictation is active.
        XCTAssertFalse(controller.viewModel.isSlidOut)
        let tuckedRect = controller.currentActiveHitRect()

        controller.viewModel.isHovered = true
        XCTAssertTrue(controller.viewModel.isSlidOut)
        let recordingRect = controller.currentActiveHitRect()
        XCTAssertGreaterThan(recordingRect.width, tuckedRect.width)
        XCTAssertGreaterThan(recordingRect.height, tuckedRect.height)

        // Cancelling shrinks the drawer to match the compact Undo button.
        dictationVM.state = .cancelled(timeRemaining: 5)
        XCTAssertEqual(controller.viewModel.handleAppearance, .idleOrange)
        let cancelledRect = controller.currentActiveHitRect()
        XCTAssertLessThan(cancelledRect.width, recordingRect.width)
        XCTAssertGreaterThan(cancelledRect.width, tuckedRect.width)
        XCTAssertLessThan(cancelledRect.height, recordingRect.height)

        // Pressing stop transitions to processing/success and stops pulsing blue.
        dictationVM.state = .processing
        XCTAssertEqual(controller.viewModel.handleAppearance, .idleOrange)

        adapter.resignKeyWindow()
        XCTAssertEqual(controller.testHook_resignKeyWindowCount, 1)

        controller.viewModel.isHovered = false
        adapter.hide()
        XCTAssertNil(controller.viewModel.dictationViewModel)
        XCTAssertEqual(controller.viewModel.surfaceMode, .idleDocked)
        XCTAssertEqual(controller.viewModel.handleAppearance, .idleOrange)
    }

    func testMeetingAdapterAttachesTracksLiveGlowAndReturnsToIdleDockedWhenDone() {
        let meetingVM = MeetingRecordingPillViewModel()
        let controller = UnifiedEdgePillController(
            meetingViewModel: meetingVM,
            defaults: makeIsolatedDefaults()
        )
        let adapter = controller.makeMeetingPillAdapter()

        var receivedGlow: Float?
        controller.viewModel.onLiveMeetingAudioLevel = { level in
            receivedGlow = level
        }

        meetingVM.state = .recording
        adapter.show()
        XCTAssertEqual(controller.viewModel.surfaceMode, .meeting)
        XCTAssertEqual(controller.viewModel.handleAppearance, .meetingPulsingRed)
        XCTAssertFalse(controller.viewModel.isCompactMeetingMark)
        XCTAssertFalse(controller.viewModel.isCompactMeetingContainer)
        // Tucked away when not hovered, even while a meeting is recording.
        XCTAssertFalse(controller.viewModel.isSlidOut)
        XCTAssertFalse(controller.viewModel.isMeetingControlsExpanded)
        let tuckedRect = controller.currentActiveHitRect()

        controller.viewModel.isHovered = true
        XCTAssertTrue(controller.viewModel.isSlidOut)
        XCTAssertTrue(controller.viewModel.isMeetingControlsExpanded)
        let expandedRect = controller.currentActiveHitRect()
        XCTAssertGreaterThan(expandedRect.width, tuckedRect.width)
        XCTAssertGreaterThan(expandedRect.height, tuckedRect.height)

        adapter.updateLiveAudioLevel(0.65)
        XCTAssertEqual(receivedGlow ?? -1, 0.65, accuracy: 0.001)

        let revisionBefore = controller.viewModel.meetingStateRevision
        adapter.refreshState()
        XCTAssertEqual(controller.viewModel.meetingStateRevision, revisionBefore + 1)

        // Pressing stop transitions into completing/transcribing/completed:
        // stops pulsing red and shrinks the container immediately in sync with
        // the collapsing flower while keeping the stemmed mark for the collapse.
        meetingVM.state = .completing
        XCTAssertEqual(controller.viewModel.handleAppearance, .idleOrange)
        XCTAssertFalse(controller.viewModel.isMeetingControlsExpanded)
        XCTAssertFalse(controller.viewModel.isCompactMeetingMark)
        XCTAssertTrue(controller.viewModel.isCompactMeetingContainer)
        let completingRect = controller.currentActiveHitRect()
        XCTAssertLessThan(completingRect.width, expandedRect.width)
        XCTAssertLessThan(completingRect.height, expandedRect.height)
        XCTAssertGreaterThan(completingRect.width, tuckedRect.width)

        meetingVM.state = .transcribing
        XCTAssertEqual(controller.viewModel.handleAppearance, .idleOrange)
        XCTAssertTrue(controller.viewModel.isCompactMeetingMark)
        XCTAssertTrue(controller.viewModel.isCompactMeetingContainer)
        XCTAssertEqual(controller.currentActiveHitRect(), completingRect)

        // When the meeting finishes, hiding the meeting adapter detaches meeting
        // state and returns to the persistent docked edge surface.
        controller.viewModel.isHovered = false
        meetingVM.state = .idle
        adapter.hide()
        XCTAssertFalse(controller.viewModel.isMeetingActive)
        XCTAssertEqual(controller.viewModel.surfaceMode, .idleDocked)
        XCTAssertEqual(controller.viewModel.handleAppearance, .idleOrange)
    }

    func testFloatingPillStyleDefaultsPersistsAndPostsNotification() {
        let defaults = makeIsolatedDefaults()
        XCTAssertEqual(FloatingPillStyle.current(defaults: defaults), .standard)

        let settings = SettingsViewModel(defaults: defaults)
        XCTAssertEqual(settings.floatingPillStyle, .standard)

        let notificationExpectation = expectation(
            forNotification: .macParakeetFloatingPillStyleDidChange,
            object: nil
        )
        settings.floatingPillStyle = .unified
        wait(for: [notificationExpectation], timeout: 1.0)

        XCTAssertEqual(FloatingPillStyle.current(defaults: defaults), .unified)
        let reloaded = SettingsViewModel(defaults: defaults)
        XCTAssertEqual(reloaded.floatingPillStyle, .unified)
    }

    func testFloatingPillStyleIsIndexedInSettingsSearch() {
        let unifiedMatches = SettingsSearchIndex.matches("unified pill")
        XCTAssertTrue(unifiedMatches.contains(where: { $0.id == "system.appearance.floatingPills" }))

        let standardMatches = SettingsSearchIndex.matches("standard pill")
        XCTAssertTrue(standardMatches.contains(where: { $0.id == "system.appearance.floatingPills" }))
    }

    func testUnifiedIdleButtonVisibilityAdjustsHitWidthAndMeetingSurface() {
        let meetingVM = MeetingRecordingPillViewModel()
        let controller = UnifiedEdgePillController(
            meetingViewModel: meetingVM,
            defaults: makeIsolatedDefaults()
        )
        let tuckedWidth = controller.currentActiveHitRect().width
        controller.viewModel.isHovered = true

        let twoButtonsWidth = controller.currentActiveHitRect().width

        // Hide dictation button only -> 1 action orb + Merkaba orb
        controller.updateIdleButtonVisibility(showsDictation: false, showsMeeting: true)
        XCTAssertTrue(controller.viewModel.hasAnyIdleActionButton)
        let meetingOnlyWidth = controller.currentActiveHitRect().width
        XCTAssertLessThan(meetingOnlyWidth, twoButtonsWidth)

        // Hide meeting button only -> same width as dictation-only
        controller.updateIdleButtonVisibility(showsDictation: true, showsMeeting: false)
        XCTAssertTrue(controller.viewModel.hasAnyIdleActionButton)
        let dictationOnlyWidth = controller.currentActiveHitRect().width
        XCTAssertEqual(dictationOnlyWidth, meetingOnlyWidth)

        // When floating meeting controls are off, shared meetingVM state alone
        // should not hijack the unified pill into meeting mode.
        meetingVM.state = .recording
        XCTAssertEqual(controller.viewModel.surfaceMode, .idleExpanded)

        // Hide both -> no idle action buttons (pill stays hidden when idle).
        controller.updateIdleButtonVisibility(showsDictation: false, showsMeeting: false)
        XCTAssertFalse(controller.viewModel.hasAnyIdleActionButton)
        let noButtonsWidth = controller.currentActiveHitRect().width
        XCTAssertLessThan(noButtonsWidth, dictationOnlyWidth)
        XCTAssertGreaterThan(noButtonsWidth, tuckedWidth)
    }

    func testHidePersistentOnlyIfIdlePreservesActiveSessionsAndClearsPersistence() {
        let meetingVM = MeetingRecordingPillViewModel()
        let controller = UnifiedEdgePillController(
            meetingViewModel: meetingVM,
            defaults: makeIsolatedDefaults()
        )
        let dictationVM = DictationOverlayViewModel()
        let dictationAdapter = controller.makeDictationOverlayAdapter(for: dictationVM)

        controller.showPersistent()
        XCTAssertTrue(controller.wantsPersistentVisibility)

        dictationVM.state = .recording
        dictationAdapter.show()
        controller.viewModel.isHovered = true

        // Turning off both toggles mid-dictation clears persistence without tearing down dictation.
        controller.hidePersistent(onlyIfIdle: true)
        XCTAssertFalse(controller.wantsPersistentVisibility)
        XCTAssertEqual(controller.viewModel.surfaceMode, .dictation)
        XCTAssertTrue(controller.viewModel.isHovered)

        // Detaching dictation once finished resets hover and returns to non-persistent idle.
        dictationAdapter.hide()
        XCTAssertNil(controller.viewModel.dictationViewModel)
        XCTAssertFalse(controller.viewModel.isHovered)
        XCTAssertFalse(controller.wantsPersistentVisibility)
    }

    func testMeetingHideWithPreserveFrameDetachesUnlessHiddenForQuit() {
        let meetingVM = MeetingRecordingPillViewModel()
        let controller = UnifiedEdgePillController(
            meetingViewModel: meetingVM,
            defaults: makeIsolatedDefaults()
        )
        let meetingAdapter = controller.makeMeetingPillAdapter()

        meetingVM.state = .recording
        meetingAdapter.show()
        XCTAssertTrue(controller.viewModel.isMeetingActive)

        // Turning off "Show floating meeting controls" mid-meeting calls
        // hide(preserveFrameForNextShow: true) while NOT in a quit alert.
        meetingAdapter.hide(preserveFrameForNextShow: true)
        XCTAssertFalse(controller.viewModel.isMeetingActive)
        XCTAssertFalse(controller.isTemporarilyHiddenForQuit)

        // During a quit alert, dismissForQuit() sets isTemporarilyHiddenForQuit
        // so hide(preserveFrameForNextShow: true) preserves active meeting state.
        meetingAdapter.show()
        XCTAssertTrue(controller.viewModel.isMeetingActive)
        controller.dismissForQuit()
        XCTAssertTrue(controller.isTemporarilyHiddenForQuit)
        meetingAdapter.hide(preserveFrameForNextShow: true)
        XCTAssertTrue(controller.viewModel.isMeetingActive)

        controller.restoreAfterQuit()
        XCTAssertFalse(controller.isTemporarilyHiddenForQuit)
        XCTAssertTrue(controller.viewModel.isMeetingActive)
    }

    func testRestoreAfterQuitClearsFlagEvenWhenUnifiedPillIsNotPersistent() {
        let meetingVM = MeetingRecordingPillViewModel()
        let controller = UnifiedEdgePillController(
            meetingViewModel: meetingVM,
            defaults: makeIsolatedDefaults()
        )

        // Simulates cancelling a quit alert while in Standard mode (unified pill
        // is neither persistent nor active) and later switching to Unified mode.
        XCTAssertFalse(controller.wantsPersistentVisibility)
        controller.dismissForQuit()
        XCTAssertTrue(controller.isTemporarilyHiddenForQuit)

        controller.restoreAfterQuit()
        XCTAssertFalse(controller.isTemporarilyHiddenForQuit)
        XCTAssertFalse(controller.wantsPersistentVisibility)

        controller.showPersistent()
        XCTAssertTrue(controller.wantsPersistentVisibility)
        XCTAssertFalse(controller.isTemporarilyHiddenForQuit)
    }

    func testCrossMonitorDragRebasesGrabOffsetWithoutJumpingBack() {
        let controller = UnifiedEdgePillController(
            meetingViewModel: MeetingRecordingPillViewModel(),
            defaults: makeIsolatedDefaults()
        )
        let display1 = NSRect(x: 0, y: 0, width: 1728, height: 1117)
        let display2 = NSRect(x: 1728, y: 200, width: 2560, height: 1440)
        controller.currentScreenFrame = display1

        controller.handleDragBegan(grabOffsetY: 20)
        let origin1 = controller.computeDragOrigin(
            mouseScreenLocation: NSPoint(x: 1700, y: 520),
            targetScreenFrame: display1,
            targetVisibleFrame: display1
        )
        XCTAssertEqual(origin1.y, 500, accuracy: 0.001)

        // First move onto display 2 re-centers around cursor vertically.
        let origin2First = controller.computeDragOrigin(
            mouseScreenLocation: NSPoint(x: 2000, y: 900),
            targetScreenFrame: display2,
            targetVisibleFrame: display2
        )
        let expectedCenteredY = 900 - UnifiedEdgePillMetrics.panelHeight / 2
        XCTAssertEqual(origin2First.y, expectedCenteredY, accuracy: 0.001)
        XCTAssertEqual(origin2First.x + UnifiedEdgePillMetrics.panelWidth, display2.maxX, accuracy: 0.001)

        // Second move on display 2 must continue smoothly from the rebased offset,
        // not jump back using display 1's grab offset.
        let origin2Second = controller.computeDragOrigin(
            mouseScreenLocation: NSPoint(x: 2000, y: 910),
            targetScreenFrame: display2,
            targetVisibleFrame: display2
        )
        XCTAssertEqual(origin2Second.y, expectedCenteredY + 10, accuracy: 0.001)
    }

    func testDragEndClearsHoverWhenPointerReleasedOutsideHitRect() {
        let controller = UnifiedEdgePillController(
            meetingViewModel: MeetingRecordingPillViewModel(),
            defaults: makeIsolatedDefaults()
        )
        controller.viewModel.isHovered = true
        controller.handleDragBegan()
        XCTAssertTrue(controller.viewModel.isDragging)

        controller.viewModel.isDragging = false
        controller.syncHoverAfterDrag(isPointerInsideHitRect: false)
        XCTAssertFalse(controller.viewModel.isHovered)
        XCTAssertEqual(controller.viewModel.surfaceMode, .idleDocked)

        controller.viewModel.isHovered = true
        controller.syncHoverAfterDrag(isPointerInsideHitRect: true)
        XCTAssertTrue(controller.viewModel.isHovered)
    }

    func testMeetingFaceMountedTracksSlideOutAndAdapterKeepsOnClickDistinctFromOnOpenApp() {
        let meetingVM = MeetingRecordingPillViewModel()
        let controller = UnifiedEdgePillController(
            meetingViewModel: meetingVM,
            defaults: makeIsolatedDefaults()
        )
        let adapter = controller.makeMeetingPillAdapter()

        var panelClicks = 0
        var appOpens = 0
        adapter.onClick = { panelClicks += 1 }
        adapter.onOpenApp = { appOpens += 1 }

        controller.viewModel.onOpenMeetingPanel?()
        controller.viewModel.onOpenMeetingApp?()
        XCTAssertEqual(panelClicks, 1)
        XCTAssertEqual(appOpens, 1)

        meetingVM.state = .recording
        adapter.show()
        XCTAssertFalse(controller.viewModel.isMeetingFaceMounted)

        controller.viewModel.isHovered = true
        XCTAssertTrue(controller.viewModel.isMeetingFaceMounted)
    }

    func testActionableDictationStatesAutoSlideOutWithoutHover() {
        let controller = UnifiedEdgePillController(
            meetingViewModel: MeetingRecordingPillViewModel(),
            defaults: makeIsolatedDefaults()
        )
        let dictationVM = DictationOverlayViewModel()
        let adapter = controller.makeDictationOverlayAdapter(for: dictationVM)

        dictationVM.state = .recording
        adapter.show()
        XCTAssertFalse(controller.viewModel.isSlidOut)

        dictationVM.state = .cancelled(timeRemaining: 5)
        XCTAssertTrue(controller.viewModel.isSlidOut)

        dictationVM.state = .error("Microphone unavailable")
        XCTAssertTrue(controller.viewModel.isSlidOut)

        dictationVM.state = .processing
        XCTAssertFalse(controller.viewModel.isSlidOut)
    }

    func testContextMenusReflectCurrentMeetingAndDictationStates() {
        let meetingVM = MeetingRecordingPillViewModel()
        let controller = UnifiedEdgePillController(
            meetingViewModel: meetingVM,
            defaults: makeIsolatedDefaults()
        )
        let delegate = EdgePillMenuDelegate { _ in }

        let meetingAdapter = controller.makeMeetingPillAdapter()
        meetingVM.state = .transcribing
        meetingAdapter.show()
        let transcribingTitles = controller.buildContextMenu(target: delegate).items.map(\.title)
        XCTAssertEqual(transcribingTitles.first, "Transcribing meeting")
        XCTAssertFalse(transcribingTitles.contains("End & Transcribe"))
        XCTAssertFalse(transcribingTitles.contains("Discard Recording"))

        meetingVM.state = .completed
        let completedTitles = controller.buildContextMenu(target: delegate).items.map(\.title)
        XCTAssertEqual(completedTitles.first, "Saved to Library")

        meetingVM.state = .error("Interrupted")
        let errorTitles = controller.buildContextMenu(target: delegate).items.map(\.title)
        XCTAssertEqual(errorTitles.first, "Recording interrupted")

        meetingAdapter.hide()
        meetingVM.state = .idle

        let dictationVM = DictationOverlayViewModel()
        let dictationAdapter = controller.makeDictationOverlayAdapter(for: dictationVM)
        dictationVM.state = .recording
        dictationAdapter.show()
        let recordingDictationTitles = controller.buildContextMenu(target: delegate).items.map(\.title)
        XCTAssertTrue(recordingDictationTitles.contains("Stop & Paste"))
        XCTAssertTrue(recordingDictationTitles.contains("Cancel Dictation"))

        dictationVM.state = .processing
        let processingDictationTitles = controller.buildContextMenu(target: delegate).items.map(\.title)
        XCTAssertFalse(processingDictationTitles.contains("Stop & Paste"))
        XCTAssertFalse(processingDictationTitles.contains("Cancel Dictation"))

        dictationVM.state = .cancelled(timeRemaining: 4)
        let cancelledDictationTitles = controller.buildContextMenu(target: delegate).items.map(\.title)
        XCTAssertTrue(cancelledDictationTitles.contains("Undo Cancel"))

        dictationVM.state = .error("Failed")
        let errorDictationTitles = controller.buildContextMenu(target: delegate).items.map(\.title)
        XCTAssertTrue(errorDictationTitles.contains("Dismiss"))
    }
}
