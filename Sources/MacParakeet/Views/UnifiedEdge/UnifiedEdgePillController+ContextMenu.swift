import AppKit

// MARK: - Unified Edge Pill Context Menu

extension UnifiedEdgePillController {
    func showContextMenu(with event: NSEvent) {
        guard let contentView = panel?.contentView else { return }

        let delegate = EdgePillMenuDelegate { [weak self] action in
            Task { @MainActor [weak self] in
                self?.handleMenuAction(action)
            }
        }
        let menu = buildContextMenu(target: delegate)
        objc_setAssociatedObject(menu, "delegate", delegate, .OBJC_ASSOCIATION_RETAIN)
        NSMenu.popUpContextMenu(menu, with: event, for: contentView)
    }

    func buildContextMenu(target: EdgePillMenuDelegate) -> NSMenu {
        let menu = NSMenu()
        switch viewModel.surfaceMode {
        case .meeting:
            addMeetingMenuItems(to: menu, target: target)
        case .dictation:
            addDictationMenuItems(to: menu, target: target)
        case .idleDocked, .idleExpanded:
            addIdleMenuItems(to: menu, target: target)
        }
        return menu
    }

    private func addIdleMenuItems(to menu: NSMenu, target: EdgePillMenuDelegate) {
        if viewModel.showsDictationButton {
            menu.addItem(makeMenuItem(title: "Start Dictation", symbol: "mic", actionKey: "dictate", target: target))
        }
        if viewModel.showsMeetingButton {
            menu.addItem(makeMenuItem(title: "Record Meeting", symbol: "waveform", actionKey: "meeting", target: target))
        }
        if viewModel.hasAnyIdleActionButton {
            menu.addItem(.separator())
        }
        menu.addItem(makeMenuItem(title: "Open MacParakeet", symbol: "bird", actionKey: "openApp", target: target))
    }

    private func addDictationMenuItems(to menu: NSMenu, target: EdgePillMenuDelegate) {
        switch viewModel.dictationViewModel?.state {
        case .recording:
            menu.addItem(makeMenuItem(title: "Stop & Paste", symbol: "stop.fill", actionKey: "stopDictation", target: target))
            menu.addItem(makeMenuItem(title: "Cancel Dictation", symbol: "xmark.circle", actionKey: "cancelDictation", target: target))
            menu.addItem(.separator())
        case .cancelled:
            menu.addItem(makeMenuItem(title: "Undo Cancel", symbol: "arrow.uturn.backward", actionKey: "undoDictation", target: target))
            menu.addItem(.separator())
        case .error:
            menu.addItem(makeMenuItem(title: "Dismiss", symbol: "xmark", actionKey: "dismissDictation", target: target))
            menu.addItem(.separator())
        case .ready, .processing, .formatting, .success, .noSpeech, nil:
            break
        }
        menu.addItem(makeMenuItem(title: "Open MacParakeet", symbol: "bird", actionKey: "openApp", target: target))
    }

    private func addMeetingMenuItems(to menu: NSMenu, target: EdgePillMenuDelegate) {
        let vm = viewModel.meetingViewModel
        let isPaused = vm.isPaused
        let headerTitle: String
        switch vm.state {
        case .starting:
            headerTitle = "Starting audio capture…"
        case .recording:
            headerTitle = "Listening — \(vm.formattedElapsed)"
        case .paused:
            headerTitle = "Paused — \(vm.formattedElapsed)"
        case .completing, .transcribing:
            headerTitle = "Transcribing meeting"
        case .completed:
            headerTitle = "Saved to Library"
        case .error:
            headerTitle = "Recording interrupted"
        case .idle:
            headerTitle = "MacParakeet"
        }
        let header = NSMenuItem(title: headerTitle, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        if vm.canTogglePause {
            menu.addItem(makeMenuItem(
                title: isPaused ? "Resume Recording" : "Pause Recording",
                symbol: isPaused ? "play.fill" : "pause.fill",
                actionKey: "pauseMeeting",
                target: target
            ))
        }
        if vm.state == .starting || vm.state == .recording || vm.state == .paused {
            menu.addItem(makeMenuItem(title: "End & Transcribe", symbol: "leaf.fill", actionKey: "stopMeeting", target: target))
            menu.addItem(makeMenuItem(title: "Open Meeting Panel", symbol: "sidebar.right", actionKey: "openMeetingPanel", target: target))
            menu.addItem(.separator())
            let discard = makeMenuItem(title: "Discard Recording", symbol: "xmark.circle", actionKey: "cancelMeeting", target: target)
            discard.attributedTitle = NSAttributedString(
                string: "Discard Recording",
                attributes: [.foregroundColor: NSColor.systemRed]
            )
            menu.addItem(discard)
        } else {
            menu.addItem(makeMenuItem(title: "Open MacParakeet", symbol: "bird", actionKey: "openMeetingApp", target: target))
        }
    }

    private func makeMenuItem(
        title: String,
        symbol: String,
        actionKey: String,
        target: EdgePillMenuDelegate
    ) -> NSMenuItem {
        let item = NSMenuItem(
            title: title,
            action: #selector(EdgePillMenuDelegate.menuAction(_:)),
            keyEquivalent: ""
        )
        item.representedObject = actionKey
        item.target = target
        if let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) {
            item.image = image.withSymbolConfiguration(
                .init(pointSize: UnifiedEdgePillMetrics.contextMenuSymbolPointSize, weight: .medium)
            )
            item.image?.isTemplate = true
        }
        return item
    }

    private func handleMenuAction(_ key: String) {
        switch key {
        case "dictate":
            viewModel.onStartDictation?()
        case "meeting":
            viewModel.onStartMeeting?()
        case "stopDictation":
            viewModel.dictationViewModel?.onStop?()
        case "cancelDictation":
            viewModel.dictationViewModel?.onCancel?()
        case "undoDictation":
            viewModel.dictationViewModel?.onUndo?()
        case "dismissDictation":
            viewModel.dictationViewModel?.onDismiss?()
        case "pauseMeeting":
            viewModel.onPauseToggleMeeting?()
        case "stopMeeting":
            viewModel.onStopMeeting?()
        case "openMeetingPanel":
            viewModel.onOpenMeetingPanel?()
        case "openMeetingApp":
            (viewModel.onOpenMeetingApp ?? viewModel.onOpenMainWindow)?()
        case "cancelMeeting":
            viewModel.onCancelMeeting?()
        case "openApp":
            viewModel.onOpenMainWindow?()
        default:
            break
        }
    }
}
