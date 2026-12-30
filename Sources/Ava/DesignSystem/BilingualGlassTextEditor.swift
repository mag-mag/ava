import SwiftUI
import AppKit

// MARK: - Native macOS Bilingual RTL/LTR Transparent Glass TextEditor
// SwiftUI's built-in TextEditor does not reliably propagate baseWritingDirection = .rightToLeft
// to its underlying NSTextView on macOS, causing Persian + English mixed sentences to render LTR.
// This NSViewRepresentable configures NSTextView, defaultParagraphStyle, typingAttributes, and
// NSTextStorage with true CoreText RTL/LTR baseWritingDirection and alignment.

public struct BilingualGlassTextEditor: NSViewRepresentable {
    @Binding public var text: String
    public var isRTL: Bool
    public var fontSize: CGFloat = 18
    public var lineSpacing: CGFloat = 8

    public init(
        text: Binding<String>,
        isRTL: Bool,
        fontSize: CGFloat = 18,
        lineSpacing: CGFloat = 8
    ) {
        self._text = text
        self.isRTL = isRTL
        self.fontSize = fontSize
        self.lineSpacing = lineSpacing
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    public func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay

        let textView = NSTextView()
        textView.delegate = context.coordinator
        textView.drawsBackground = false
        textView.backgroundColor = .clear
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.textContainerInset = NSSize(width: 4, height: 6)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)

        applyStyling(to: textView, isRTL: isRTL)
        textView.string = text
        applyParagraphStyleToStorage(of: textView, isRTL: isRTL)

        scrollView.documentView = textView
        context.coordinator.textView = textView
        return scrollView
    }

    public func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView else { return }

        let directionChanged = (context.coordinator.lastIsRTL != isRTL)
        let textChanged = (textView.string != text)

        if directionChanged {
            applyStyling(to: textView, isRTL: isRTL)
            context.coordinator.lastIsRTL = isRTL
        }

        if textChanged && !context.coordinator.isUpdatingFromTextView {
            let oldRanges = textView.selectedRanges
            let wasAtEnd = oldRanges.first.map { $0.rangeValue.location >= (textView.string as NSString).length } ?? true

            context.coordinator.isUpdatingProgrammatically = true
            textView.string = text
            applyParagraphStyleToStorage(of: textView, isRTL: isRTL)

            let newLen = (text as NSString).length
            if wasAtEnd {
                textView.setSelectedRange(NSRange(location: newLen, length: 0))
                textView.scrollToEndOfDocument(nil)
            } else if let first = oldRanges.first?.rangeValue {
                let loc = min(first.location, newLen)
                let len = min(first.length, newLen - loc)
                textView.setSelectedRange(NSRange(location: loc, length: len))
            }
            context.coordinator.isUpdatingProgrammatically = false
        } else if directionChanged {
            applyParagraphStyleToStorage(of: textView, isRTL: isRTL)
        }
    }

    private func makeParagraphStyle(isRTL: Bool) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.baseWritingDirection = isRTL ? .rightToLeft : .leftToRight
        style.alignment = isRTL ? .right : .left
        style.lineSpacing = lineSpacing
        return style
    }

    private func makeAttributes(isRTL: Bool) -> [NSAttributedString.Key: Any] {
        [
            .font: NSFont.systemFont(ofSize: fontSize, weight: .regular),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: makeParagraphStyle(isRTL: isRTL)
        ]
    }

    private func applyStyling(to textView: NSTextView, isRTL: Bool) {
        let style = makeParagraphStyle(isRTL: isRTL)
        let attrs = makeAttributes(isRTL: isRTL)
        textView.baseWritingDirection = isRTL ? .rightToLeft : .leftToRight
        textView.alignment = isRTL ? .right : .left
        textView.font = NSFont.systemFont(ofSize: fontSize, weight: .regular)
        textView.textColor = .labelColor
        textView.insertionPointColor = .labelColor
        textView.defaultParagraphStyle = style
        textView.typingAttributes = attrs
    }

    private func applyParagraphStyleToStorage(of textView: NSTextView, isRTL: Bool) {
        guard let storage = textView.textStorage else { return }
        let nsText = storage.string as NSString
        let fullLength = nsText.length
        if fullLength > 0 {
            storage.beginEditing()
            var offset = 0
            while offset < fullLength {
                let paraRange = nsText.paragraphRange(for: NSRange(location: offset, length: 0))
                let paraStr = nsText.substring(with: paraRange)
                let paraRTL = paraStr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? isRTL
                    : TextDirectionHelper.isRightToLeft(text: paraStr, languageCode: isRTL ? "fa" : "en")
                storage.addAttributes(makeAttributes(isRTL: paraRTL), range: paraRange)
                offset = NSMaxRange(paraRange)
            }
            storage.endEditing()
        }
        let attrs = makeAttributes(isRTL: isRTL)
        textView.typingAttributes = attrs
        textView.defaultParagraphStyle = makeParagraphStyle(isRTL: isRTL)
        textView.baseWritingDirection = isRTL ? .rightToLeft : .leftToRight
        textView.alignment = isRTL ? .right : .left
    }

    @MainActor
    public final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: BilingualGlassTextEditor
        weak var textView: NSTextView?
        var lastIsRTL: Bool
        var isUpdatingProgrammatically = false
        var isUpdatingFromTextView = false

        init(parent: BilingualGlassTextEditor) {
            self.parent = parent
            self.lastIsRTL = parent.isRTL
        }

        public func textDidChange(_ notification: Notification) {
            guard !isUpdatingProgrammatically, let tv = notification.object as? NSTextView else { return }
            let newText = tv.string
            // Style ONLY the actively edited paragraph on keystroke for O(1) instant typing!
            if let storage = tv.textStorage {
                let nsText = storage.string as NSString
                let caret = min(tv.selectedRange().location, nsText.length)
                let paraRange = nsText.paragraphRange(for: NSRange(location: caret, length: 0))
                if paraRange.length > 0 {
                    let paraStr = nsText.substring(with: paraRange)
                    let rtl = TextDirectionHelper.isRightToLeft(text: paraStr, languageCode: parent.isRTL ? "fa" : "en")
                    storage.beginEditing()
                    storage.addAttributes(parent.makeAttributes(isRTL: rtl), range: paraRange)
                    storage.endEditing()
                }
            }

            isUpdatingFromTextView = true
            parent.text = newText
            isUpdatingFromTextView = false
        }
    }
}
