import AppKit
import XCTest
import MacParakeetCore
import MacParakeetViewModels
@testable import MacParakeet

final class TranscriptTextViewTests: XCTestCase {
    func testLiveTranscriptBodyTextUsesDesignSystemPrimaryColor() throws {
        let view = TranscriptTextView(lines: [], autoScroll: true)
        let line = MeetingRecordingPreviewLine(
            id: "1",
            timestamp: "0:05",
            speakerLabel: "Me",
            text: "Visible transcript body",
            source: .microphone
        )

        let rendered = view.renderedAttributedStringForTesting(lines: [line][...])
        let range = (rendered.string as NSString).range(of: line.text)

        let actual = try XCTUnwrap(
            rendered.attribute(
                NSAttributedString.Key.foregroundColor,
                at: range.location,
                effectiveRange: nil
            ) as? NSColor
        )
        let expected = NSColor(DesignSystem.Colors.textPrimary)

        assertColor(actual, matches: expected, appearance: .aqua)
        assertColor(actual, matches: expected, appearance: .darkAqua)
    }

    func testLiveTranscriptBodyTextAddsReadingParagraphSpacing() throws {
        let view = TranscriptTextView(lines: [], autoScroll: true)
        let line = MeetingRecordingPreviewLine(
            id: "1",
            timestamp: "0:05",
            speakerLabel: "Me",
            text: "A readable paragraph",
            source: .microphone
        )

        let rendered = view.renderedAttributedStringForTesting(lines: [line][...])
        let range = (rendered.string as NSString).range(of: line.text)
        let paragraphStyle = try XCTUnwrap(
            rendered.attribute(
                .paragraphStyle,
                at: range.location,
                effectiveRange: nil
            ) as? NSParagraphStyle
        )

        XCTAssertEqual(paragraphStyle.paragraphSpacing, 8)
        XCTAssertEqual(paragraphStyle.lineSpacing, TranscriptTextView.bodyLineSpacing)
    }

    func testLiveTranscriptBodyTextUsesSystemSansSerifFont() throws {
        let view = TranscriptTextView(lines: [], autoScroll: true)
        let line = MeetingRecordingPreviewLine(
            id: "1",
            timestamp: "0:05",
            speakerLabel: "Me",
            text: "Clean sans-serif transcript body",
            source: .microphone
        )

        let rendered = view.renderedAttributedStringForTesting(lines: [line][...])
        let range = (rendered.string as NSString).range(of: line.text)
        let font = try XCTUnwrap(
            rendered.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont
        )
        let expectedFont = NSFont.systemFont(
            ofSize: TranscriptTextView.bodyFontSize,
            weight: .regular
        )

        XCTAssertEqual(font.fontName, expectedFont.fontName)
        XCTAssertEqual(font.pointSize, expectedFont.pointSize, accuracy: 0.01)
    }

    @MainActor
    func testScrollViewKeepsDocumentAndTextContainerWidthLockedToViewportOnResize() throws {
        let scrollView = TranscriptTextView.makeScrollViewForTesting(
            initialSize: CGSize(width: 360, height: 160)
        )
        let textView = try XCTUnwrap(scrollView.documentView as? NSTextView)
        let textContainer = try XCTUnwrap(textView.textContainer)

        scrollView.frame = NSRect(x: 0, y: 0, width: 420, height: 400)
        scrollView.layoutSubtreeIfNeeded()

        XCTAssertEqual(textView.frame.width, scrollView.contentSize.width, accuracy: 0.5)
        XCTAssertEqual(
            textContainer.containerSize.width,
            scrollView.contentSize.width - (textView.textContainerInset.width * 2),
            accuracy: 0.5
        )

        scrollView.frame = NSRect(x: 0, y: 0, width: 380, height: 400)
        scrollView.layoutSubtreeIfNeeded()

        XCTAssertEqual(textView.frame.width, scrollView.contentSize.width, accuracy: 0.5)
        XCTAssertEqual(
            textContainer.containerSize.width,
            scrollView.contentSize.width - (textView.textContainerInset.width * 2),
            accuracy: 0.5
        )
    }

    private func assertColor(
        _ actual: NSColor,
        matches expected: NSColor,
        appearance name: NSAppearance.Name,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let actual = resolvedRGBColor(actual, appearance: name)
        let expected = resolvedRGBColor(expected, appearance: name)

        XCTAssertEqual(actual.redComponent, expected.redComponent, accuracy: 0.01, file: file, line: line)
        XCTAssertEqual(actual.greenComponent, expected.greenComponent, accuracy: 0.01, file: file, line: line)
        XCTAssertEqual(actual.blueComponent, expected.blueComponent, accuracy: 0.01, file: file, line: line)
        XCTAssertEqual(actual.alphaComponent, expected.alphaComponent, accuracy: 0.01, file: file, line: line)
    }

    private func resolvedRGBColor(_ color: NSColor, appearance name: NSAppearance.Name) -> NSColor {
        let appearance = NSAppearance(named: name)!
        var resolved = color
        appearance.performAsCurrentDrawingAppearance {
            resolved = color.usingColorSpace(.deviceRGB) ?? color
        }
        return resolved
    }
}
