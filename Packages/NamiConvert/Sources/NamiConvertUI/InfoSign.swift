import AppKit
import SwiftUI

/// The sign ⓘ of a setting. Its text shows while the pointer is on it, and stays on screen after a click.
struct InfoSign: NSViewRepresentable {
    let text: String

    func makeNSView(context: Context) -> InfoSignButton { InfoSignButton(text) }
    func updateNSView(_ button: InfoSignButton, context: Context) { button.text = text }
}

/// The same sign for AppKit. The settings of Nami have theirs from here, so that every ⓘ behaves in one way.
open class InfoSignButton: NSButton {
    public var text: String { didSet { if text != oldValue { setAccessibilityHelp(text) } } }
    public private(set) var popover: NSPopover?
    /// A click opened the text or kept it: it stays until another click or Esc.
    private var isPinned = false
    private var hovering: DispatchWorkItem?
    private var monitor: Any?
    private var observer: NSObjectProtocol?

    public init(_ text: String) {
        self.text = text
        super.init(frame: .zero)
        image = NSImage(systemSymbolName: "info.circle", accessibilityDescription: nil)
        imagePosition = .imageOnly
        isBordered = false
        setButtonType(.momentaryChange)
        contentTintColor = .secondaryLabelColor
        setAccessibilityLabel(L10n.t("info.label"))
        setAccessibilityHelp(text)
        setContentHuggingPriority(.required, for: .horizontal)
        target = self
        action = #selector(clicked)
    }

    @available(*, unavailable) public required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: Text

    /// The widest the text gets, in points.
    public static let widestText: CGFloat = 320
    private static let margin = NSSize(width: 14, height: 12)

    /// The text at its size: no wider than `widestText`, and as narrow as the same number of lines
    /// allows, so that the last line is not a word on its own.
    public static func page(_ text: String) -> NSViewController {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 12)
        label.isSelectable = false
        func size(_ width: CGFloat) -> NSSize {
            label.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: width, height: 10_000)) ?? NSSize(width: width, height: 100)
        }
        let height = size(widestText).height
        var width = widestText
        while width > 160, size(width - 8).height <= height { width -= 8 }
        let fitted = NSSize(width: min(ceil(size(width).width), width), height: ceil(height))
        label.frame = NSRect(origin: NSPoint(x: margin.width, y: margin.height), size: fitted)
        let page = NSViewController()
        page.view = NSView(frame: NSRect(x: 0, y: 0, width: fitted.width + 2 * margin.width, height: fitted.height + 2 * margin.height))
        page.view.addSubview(label)
        page.preferredContentSize = page.view.frame.size
        return page
    }

    private func open() {
        guard popover == nil, window != nil else { return }
        let next = NSPopover(), page = Self.page(text)
        next.behavior = .applicationDefined
        next.contentViewController = page
        next.contentSize = page.preferredContentSize
        next.show(relativeTo: bounds, of: self, preferredEdge: .maxY)
        popover = next
        // Another window in front, or another app: the text goes.
        observer = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in self?.close() }
    }

    public func close() {
        hovering?.cancel()
        hovering = nil
        if let monitor = monitor { NSEvent.removeMonitor(monitor) }
        if let observer = observer { NotificationCenter.default.removeObserver(observer) }
        monitor = nil
        observer = nil
        isPinned = false
        popover?.close()
        popover = nil
    }

    @objc private func clicked() {
        hovering?.cancel()
        if isPinned { return close() }
        open()
        isPinned = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            guard let self = self else { return event }
            if event.type == .keyDown {
                guard event.keyCode == 53 else { return event }
                self.close()
                return nil
            }
            // A click on the sign is the sign's own; one on the text changes nothing.
            let isOnSign = event.window === self.window && self.bounds.contains(self.convert(event.locationInWindow, from: nil))
            if !isOnSign, event.window !== self.popover?.contentViewController?.view.window { self.close() }
            return event
        }
    }

    // MARK: Pointer

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    public override func mouseEntered(with event: NSEvent) {
        hovering?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.open() }
        hovering = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    public override func mouseExited(with event: NSEvent) {
        hovering?.cancel()
        if !isPinned { close() }
    }

    public override func viewWillMove(toWindow next: NSWindow?) {
        super.viewWillMove(toWindow: next)
        if next !== window { close() }
    }
}
