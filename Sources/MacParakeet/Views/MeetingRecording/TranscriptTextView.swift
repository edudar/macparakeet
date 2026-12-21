import AppKit
import MacParakeetCore
import MacParakeetViewModels
import SwiftUI

/// Native NSTextView wrapper for performant, fully-selectable transcript rendering.
/// Supports drag-selection across the entire transcript with colored speaker headers.
/// Uses incremental suffix updates so live transcript changes don't rebuild the full document.
struct TranscriptTextView: NSViewRepresentable {
    private nonisolated static let fallbackLayoutSize = CGSize(width: 360, height: 160)
    static let bodyFontSize: CGFloat = 14
    static let bodyLineSpacing: CGFloat = 4

    let lines: [MeetingRecordingPreviewLine]
    let autoScroll: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView: NSScrollView,
        context: Context
    ) -> CGSize {
        CGSize(
            width: proposal.width ?? max(nsView.bounds.width, Self.fallbackLayoutSize.width),
            height: proposal.height ?? max(nsView.bounds.height, Self.fallbackLayoutSize.height)
        )
    }

    func makeNSView(context: Context) -> NSScrollView {
        let (scrollView, textView) = Self.makeScrollView(initialSize: Self.fallbackLayoutSize)
        context.coordinator.textView = textView
        context.coordinator.scrollView = scrollView
        return scrollView
    }

    private static func makeScrollView(
        initialSize: CGSize
    ) -> (TranscriptScrollView, NSTextView) {
        let scrollView = TranscriptScrollView(
            frame: NSRect(origin: .zero, size: initialSize)
        )
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.backgroundColor = .clear
        scrollView.scrollerStyle = .overlay

        let textView = NSTextView(frame: NSRect(origin: .zero, size: scrollView.contentSize))
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = true
        textView.backgroundColor = .clear
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 16, height: 12)
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.textContainer?.lineFragmentPadding = 0
        textView.minSize = NSSize(width: 0, height: Self.fallbackLayoutSize.height)
        textView.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true

        scrollView.documentView = textView
        scrollView.syncDocumentWidth()

        return (scrollView, textView)
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        if let transcriptScrollView = scrollView as? TranscriptScrollView {
            transcriptScrollView.syncDocumentWidth()
        }

        guard let textView = scrollView.documentView as? NSTextView,
              let storage = textView.textStorage else { return }

        let coordinator = context.coordinator
        if let firstChangedIndex = firstChangedLineIndex(
            oldLines: coordinator.lastRenderedLines,
            newLines: lines
        ) {
            let replaceLocation = firstChangedIndex < coordinator.lineRanges.count
                ? coordinator.lineRanges[firstChangedIndex].location
                : storage.length
            let replaceLength = storage.length - replaceLocation
            let renderedSuffix = buildRenderedSlice(
                for: lines.suffix(from: firstChangedIndex),
                startingIndex: firstChangedIndex,
                previousSource: firstChangedIndex > 0 ? lines[firstChangedIndex - 1].source : nil,
                isFirstInDocument: firstChangedIndex == 0
            )
            storage.replaceCharacters(
                in: NSRange(location: replaceLocation, length: replaceLength),
                with: renderedSuffix.attributedString
            )
            coordinator.lastRenderedLines = lines
            coordinator.lineRanges =
                Array(coordinator.lineRanges.prefix(firstChangedIndex))
                + renderedSuffix.lineRanges.map {
                    NSRange(location: replaceLocation + $0.location, length: $0.length)
                }

            if autoScroll {
                DispatchQueue.main.async {
                    textView.scrollToEndOfDocument(nil)
                }
            }
        }

        if autoScroll != coordinator.lastAutoScroll, autoScroll {
            DispatchQueue.main.async {
                textView.scrollToEndOfDocument(nil)
            }
        }
        coordinator.lastAutoScroll = autoScroll
    }

    final class Coordinator {
        var textView: NSTextView?
        var scrollView: NSScrollView?
        var lastRenderedLines: [MeetingRecordingPreviewLine] = []
        var lineRanges: [NSRange] = []
        var lastAutoScroll: Bool = true
    }

    /// Keeps the embedded `NSTextView` and its `NSTextContainer` locked to the
    /// visible `contentSize.width`. Without this, seeding a non-zero document
    /// width inside an initially zero-sized `NSScrollView` causes AppKit's
    /// `.width` autoresizing delta to blow up the text view wider than the
    /// panel and clip lines at the right edge.
    final class TranscriptScrollView: NSScrollView {
        override func layout() {
            super.layout()
            syncDocumentWidth()
        }

        func syncDocumentWidth() {
            guard let textView = documentView as? NSTextView else { return }
            let targetWidth = contentSize.width
            guard targetWidth > 0 else { return }

            var didChangeWidth = false
            if abs(textView.frame.width - targetWidth) > 0.5 {
                textView.frame.size.width = targetWidth
                didChangeWidth = true
            }

            if let textContainer = textView.textContainer {
                let insetWidth = textView.textContainerInset.width * 2
                let containerWidth = max(1, targetWidth - insetWidth)
                if abs(textContainer.containerSize.width - containerWidth) > 0.5 {
                    textContainer.containerSize = NSSize(
                        width: containerWidth,
                        height: CGFloat.greatestFiniteMagnitude
                    )
                    didChangeWidth = true
                }
                if didChangeWidth {
                    textView.layoutManager?.ensureLayout(for: textContainer)
                    textView.sizeToFit()
                }
            }
        }
    }

    private struct RenderedSlice {
        let attributedString: NSAttributedString
        let lineRanges: [NSRange]
    }

    /// Build a rendered suffix for a slice of lines.
    /// Tracks speaker changes relative to `previousSource` so headers appear correctly
    /// even when replacing only the changed suffix.
    private func buildRenderedSlice(
        for lineSlice: ArraySlice<MeetingRecordingPreviewLine>,
        startingIndex: Int,
        previousSource: AudioSource?,
        isFirstInDocument: Bool
    ) -> RenderedSlice {
        let result = NSMutableAttributedString()
        var lineRanges: [NSRange] = []
        var previousSource = previousSource
        var isFirstLine = isFirstInDocument

        let bodyFont = NSFont.systemFont(ofSize: Self.bodyFontSize, weight: .regular)
        let speakerFont = NSFont.systemFont(ofSize: 11, weight: .medium)
        let dotFont = NSFont.systemFont(ofSize: 10, weight: .medium)
        let timestampFont = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular)
        let textColor = Self.nsColor(DesignSystem.Colors.textPrimary)
        let timestampColor = Self.nsColor(DesignSystem.Colors.textTertiary)

        for (offset, line) in lineSlice.enumerated() {
            let globalIndex = startingIndex + offset
            let lineStart = result.length
            let speakerChanged = isFirstLine || line.source != previousSource
            isFirstLine = false

            if speakerChanged {
                let headerPara = NSMutableParagraphStyle()
                headerPara.lineSpacing = 2
                headerPara.paragraphSpacingBefore = globalIndex > 0 ? 10 : 0
                headerPara.paragraphSpacing = 3

                let color = nsColor(for: line.source)

                let dot = NSAttributedString(string: "\u{25CF} ", attributes: [
                    .font: dotFont,
                    .foregroundColor: color,
                    .paragraphStyle: headerPara,
                ])
                result.append(dot)

                let speaker = NSAttributedString(string: "\(line.speakerLabel)  ", attributes: [
                    .font: speakerFont,
                    .foregroundColor: nsColor(
                        for: line.source,
                        alpha: DesignSystem.Colors.transcriptSpeakerLabelAlpha
                    ),
                ])
                result.append(speaker)

                let timestamp = NSAttributedString(string: "\(line.timestamp)\n", attributes: [
                    .font: timestampFont,
                    .foregroundColor: timestampColor,
                ])
                result.append(timestamp)
            }

            let textPara = NSMutableParagraphStyle()
            textPara.lineSpacing = Self.bodyLineSpacing
            textPara.paragraphSpacing = 8
            textPara.firstLineHeadIndent = 11
            textPara.headIndent = 11

            let text = NSAttributedString(string: "\(line.text)\n", attributes: [
                .font: bodyFont,
                .foregroundColor: textColor,
                .paragraphStyle: textPara,
            ])
            result.append(text)

            lineRanges.append(NSRange(location: lineStart, length: result.length - lineStart))
            previousSource = line.source
        }

        return RenderedSlice(attributedString: result, lineRanges: lineRanges)
    }

    private func firstChangedLineIndex(
        oldLines: [MeetingRecordingPreviewLine],
        newLines: [MeetingRecordingPreviewLine]
    ) -> Int? {
        let sharedCount = min(oldLines.count, newLines.count)
        for index in 0..<sharedCount where oldLines[index] != newLines[index] {
            return index
        }
        return oldLines.count == newLines.count ? nil : sharedCount
    }

    private func nsColor(for source: AudioSource?, alpha: CGFloat = 1.0) -> NSColor {
        switch source {
        case .microphone:
            return Self.nsColor(DesignSystem.Colors.accent, alpha: alpha)
        case .system:
            return Self.nsColor(DesignSystem.Colors.speakerColor(for: 0), alpha: alpha)
        case .none:
            return Self.nsColor(DesignSystem.Colors.textSecondary, alpha: alpha)
        }
    }

    private static func nsColor(_ color: Color, alpha: CGFloat = 1.0) -> NSColor {
        NSColor(color).withAlphaComponent(alpha)
    }
}

#if DEBUG
extension TranscriptTextView {
    func renderedAttributedStringForTesting(
        lines: ArraySlice<MeetingRecordingPreviewLine>,
        startingIndex: Int = 0,
        previousSource: AudioSource? = nil,
        isFirstInDocument: Bool = true
    ) -> NSAttributedString {
        buildRenderedSlice(
            for: lines,
            startingIndex: startingIndex,
            previousSource: previousSource,
            isFirstInDocument: isFirstInDocument
        ).attributedString
    }

    @MainActor
    static func makeScrollViewForTesting(initialSize: CGSize = fallbackLayoutSize) -> NSScrollView {
        makeScrollView(initialSize: initialSize).0
    }
}
#endif
