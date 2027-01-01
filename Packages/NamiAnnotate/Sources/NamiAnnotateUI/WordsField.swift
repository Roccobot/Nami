import AppKit
import CoreText
import NamiAnnotateCore

/// The words of a mark while they are typed, in the place, with the size and the turn they have on the picture.
final class WordsField: NSView, NSTextViewDelegate, NSLayoutManagerDelegate {
    let id: UUID
    let text: TypingView
    private let session: AnnotateSession
    private var baseline: CGFloat = 0

    /// Width of a field whose lines are only those the person makes, in units.
    private static let free: CGFloat = 4

    init(id: UUID, session: AnnotateSession) {
        self.id = id; self.session = session
        let storage = NSTextStorage(), manager = NSLayoutManager(), container = NSTextContainer(size: .zero)
        container.lineFragmentPadding = 0
        container.widthTracksTextView = false
        manager.addTextContainer(container)
        storage.addLayoutManager(manager)
        text = TypingView(frame: .zero, textContainer: container)
        super.init(frame: .zero)
        wantsLayer = true
        manager.delegate = self
        text.delegate = self
        text.drawsBackground = false
        text.isRichText = false
        text.allowsUndo = true
        text.isVerticallyResizable = false
        text.isHorizontallyResizable = false
        text.isAutomaticQuoteSubstitutionEnabled = false
        text.isAutomaticDashSubstitutionEnabled = false
        text.usesFontPanel = false
        text.onEnd = { [weak session] in session?.editor?.endTyping() }
        text.string = session.editor?.mark(id)?.words ?? ""
        text.setAccessibilityLabel(T.t("words.field"))
        addSubview(text)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { true }

    /// Lays the field on its mark.
    func place(in stage: StageView) {
        guard let m = session.editor?.mark(id), let ink = session.scene?.wordsInk(m) else { return }
        let w = m.wordsPlace, (middle, scale) = stage.place(of: m), board = Lettering.board
        baseline = w.baseline * board

        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = w.step * board
        style.maximumLineHeight = w.step * board
        style.alignment = m.look.alignment == .left ? .left : m.look.alignment == .right ? .right : .center
        let color = NSColor(cgColor: ink.color(alpha: m.look.lettersAlpha)) ?? .white
        var attributes: [NSAttributedString.Key: Any] = [.font: w.font as NSFont, .foregroundColor: color, .paragraphStyle: style]
        if w.needsBold { attributes[.strokeWidth] = -3.5; attributes[.strokeColor] = color }
        if m.look.isStruck { attributes[.strikethroughStyle] = NSUnderlineStyle.thick.rawValue }
        if let storage = text.textStorage, storage.length > 0 {
            storage.setAttributes(attributes, range: NSRange(location: 0, length: storage.length))
        }
        text.typingAttributes = attributes
        text.insertionPointColor = color

        // The letters can go out of their lines: there is some room around them.
        let wide = w.room ?? Self.free, spare = w.step, tall = CGFloat(w.lines + 1) * w.step
        let left: CGFloat
        switch m.look.alignment {
        case .left: left = -w.block / 2
        case .center: left = -wide / 2
        case .right: left = w.block / 2 - wide
        }
        let half = CGSize(width: max(abs(left), abs(left + wide)) + spare, height: CGFloat(w.lines) * w.step / 2 + 2 * spare)
        frameCenterRotation = 0
        frame = CGRect(x: middle.x - half.width * scale, y: middle.y - half.height * scale, width: 2 * half.width * scale, height: 2 * half.height * scale)
        text.textContainer?.size = CGSize(width: wide * board, height: 1e7)
        text.origin = CGPoint(x: spare * board, y: spare * board)
        text.frame = CGRect(x: (half.width + left - spare) * scale, y: (half.height - CGFloat(w.lines) * w.step / 2 - spare) * scale,
                            width: (wide + 2 * spare) * scale, height: (tall + spare) * scale)
        text.setBoundsSize(CGSize(width: (wide + 2 * spare) * board, height: (tall + spare) * board))
        frameCenterRotation = -m.angle
        text.needsDisplay = true
    }

    func textDidChange(_ notification: Notification) { session.editor?.type(text.string) }

    func layoutManager(_ layoutManager: NSLayoutManager, shouldSetLineFragmentRect lineFragmentRect: UnsafeMutablePointer<NSRect>,
                       lineFragmentUsedRect: UnsafeMutablePointer<NSRect>, baselineOffset: UnsafeMutablePointer<CGFloat>,
                       in textContainer: NSTextContainer, forGlyphRange glyphRange: NSRange) -> Bool {
        baselineOffset.pointee = baseline
        return true
    }

    /// Only the words take the pointer: beside them it is on the picture, and it ends the typing.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let view = super.hitTest(point), view === text, let p = superview?.convert(point, to: text), let manager = text.layoutManager,
              let container = text.textContainer else { return nil }
        let used = manager.usedRect(for: container).offsetBy(dx: text.origin.x, dy: text.origin.y).insetBy(dx: -text.origin.x, dy: -text.origin.y / 2)
        return used.contains(p) ? text : nil
    }
}

final class TypingView: NSTextView {
    var onEnd: (() -> Void)?
    var origin = CGPoint.zero { didSet { if origin != oldValue { invalidateTextContainerOrigin() } } }
    override var textContainerOrigin: NSPoint { origin }

    override func cancelOperation(_ sender: Any?) { onEnd?() }
    override func insertTab(_ sender: Any?) {}
    override func insertBacktab(_ sender: Any?) {}
    /// Words come in without the looks they had elsewhere.
    override func paste(_ sender: Any?) { pasteAsPlainText(sender) }

    override func keyDown(with event: NSEvent) {
        // Command-Return ends the typing, as Esc does.
        if event.modifierFlags.contains(.command), event.keyCode == 36 || event.keyCode == 76 { onEnd?() } else { super.keyDown(with: event) }
    }
}
