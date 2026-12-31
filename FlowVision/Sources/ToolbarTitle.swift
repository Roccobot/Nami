//
//  ToolbarTitle.swift
//  Nami
//
//  The title in the toolbar stands at the center of the window, not of the room that the buttons
//  leave: its item takes all that room, and this view places the text in it. A text that would end
//  under a button moves aside as much as it needs; one longer than the room is cut at its start, and
//  its tooltip has it whole.
//

import Cocoa

final class ToolbarTitle: NSView {
    let label = NSTextField(labelWithString: "")
    private var observers: [NSObjectProtocol] = []

    init(_ text: NSAttributedString) {
        super.init(frame: .zero)
        // How a text is cut is written in the text, which wins over what the label says
        let whole = NSMutableAttributedString(attributedString: text)
        whole.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: whole.length)) { value, range, _ in
            let style = (value as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle ?? NSMutableParagraphStyle()
            style.alignment = .center
            style.lineBreakMode = .byTruncatingHead
            style.allowsDefaultTighteningForTruncation = false
            whole.addAttribute(.paragraphStyle, value: style, range: range)
        }
        label.attributedStringValue = whole
        addSubview(label)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }

    var textHeight: CGFloat { ceil(label.intrinsicContentSize.height) }

    /// macOS 27 draws the text of a toolbar heavier than the label measures it, so in a room of that
    /// size its first letters would be cut: this one has room for the heavier text too.
    lazy var textWidth: CGFloat = {
        let heavier = NSMutableAttributedString(attributedString: label.attributedStringValue)
        heavier.enumerateAttribute(.font, in: NSRange(location: 0, length: heavier.length)) { value, range, _ in
            let size = (value as? NSFont)?.pointSize ?? NSFont.systemFontSize
            heavier.addAttribute(.font, value: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold), range: range)
        }
        return ceil(max(label.intrinsicContentSize.width, heavier.size().width + 8))
    }()

    /// A drag or a double click on the title belongs to the title bar under it. The pointer alone finds
    /// the title, which has a tooltip when it is cut.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard toolTip != nil, let superview = superview, label.frame.contains(convert(point, from: superview)) else { return nil }
        switch NSApp.currentEvent?.type {
        case .leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp, .scrollWheel: return nil
        default: return self
        }
    }

    /// The room can move without a change of size, when what is next to it changes.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        guard window != nil else { return }
        var view = superview
        while let ancestor = view {
            ancestor.postsFrameChangedNotifications = true
            observers.append(NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: ancestor, queue: nil) { [weak self] _ in
                self?.needsLayout = true
            })
            view = ancestor.superview
        }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard let window = window else { return }
        let center = convert(NSPoint(x: window.frame.width / 2, y: 0), from: nil).x
        label.frame = Self.place(width: textWidth, height: textHeight, center: center, in: bounds)
        toolTip = textWidth > label.frame.width ? label.stringValue : nil
    }

    /// Where a text of that size goes: around `center` when it fits there, else as near as it can.
    static func place(width: CGFloat, height: CGFloat, center: CGFloat, in room: NSRect) -> NSRect {
        let width = min(width, room.width)
        let x = min(max(center - width / 2, room.minX), room.maxX - width)
        return NSRect(x: x.rounded(), y: (room.midY - height / 2).rounded(), width: width, height: height)
    }
}
