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

    // A drag or a double click on the title belongs to the title bar under it.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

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
        label.frame = Self.place(width: ceil(label.intrinsicContentSize.width), height: textHeight, center: center, in: bounds)
        toolTip = label.intrinsicContentSize.width > label.frame.width + 1 ? label.stringValue : nil
    }

    /// Where a text of that size goes: around `center` when it fits there, else as near as it can.
    static func place(width: CGFloat, height: CGFloat, center: CGFloat, in room: NSRect) -> NSRect {
        let width = min(width, room.width)
        let x = min(max(center - width / 2, room.minX), room.maxX - width)
        return NSRect(x: x.rounded(), y: (room.midY - height / 2).rounded(), width: width, height: height)
    }
}
