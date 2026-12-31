//
//  InfoButton.swift
//  Nami
//
//  The ⓘ next to an option of the settings: what the option does, at more length than a label can
//  say. The menus have the options alone. The text is in the tooltip, and a click shows it at once.
//  Where the text under an option of the xibs is long, it goes here (SettingsLayout.swift): when
//  that text turns red as a warning, so does the ⓘ.
//

import Cocoa

final class InfoButton: NSButton {
    static let textWidth: CGFloat = 320
    var text: String { didSet { toolTip = text } }
    /// The text of a xib that this takes the place of: its controller goes on writing its color.
    private var note: NSTextField?
    private var observation: NSKeyValueObservation?

    init(_ text: String) {
        self.text = text
        super.init(frame: .zero)
        image = NSImage(systemSymbolName: "info.circle", accessibilityDescription: nil)
        imagePosition = .imageOnly
        isBordered = false
        setButtonType(.momentaryChange)
        contentTintColor = .secondaryLabelColor
        toolTip = text
        setAccessibilityLabel(NSLocalizedString("More information", comment: "Settings: name for VoiceOver of the ⓘ button next to an option"))
        setContentHuggingPriority(.required, for: .horizontal)
        target = self
        action = #selector(showText(_:))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// An option with its ⓘ on the right.
    static func beside(_ option: NSView, _ text: String) -> NSStackView {
        option.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        // The plain views of the xibs don't say how wide they are: as much as what they have in them
        if type(of: option) == NSView.self, let right = option.subviews.map(\.frame.maxX).max() {
            let width = option.widthAnchor.constraint(equalToConstant: right)
            width.priority = .init(400)
            width.isActive = true
        }
        let stack = NSStackView(views: [option, InfoButton(text)])
        stack.spacing = 6
        return stack
    }

    /// The same with a text of a xib, which this button keeps.
    static func beside(_ option: NSView, _ note: NSTextField, text: String) -> NSStackView {
        let stack = beside(option, text)
        guard let button = stack.arrangedSubviews.last as? InfoButton else { return stack }
        button.note = note
        button.observation = note.observe(\.textColor, options: .initial) { [weak button] note, _ in
            button?.contentTintColor = note.textColor == .systemRed ? .systemRed : .secondaryLabelColor
        }
        return stack
    }

    /// What a click shows.
    func makePage() -> NSViewController {
        let label = NSTextField(wrappingLabelWithString: text), page = NSViewController()
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        label.preferredMaxLayoutWidth = Self.textWidth
        label.translatesAutoresizingMaskIntoConstraints = false
        // The text decides the size of the page: on one line when it is short, else as wide as it can be
        let width = min(ceil(label.attributedStringValue.size().width) + 4, Self.textWidth)
        page.view = NSView()
        page.view.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: page.view.topAnchor, constant: 12),
            label.bottomAnchor.constraint(equalTo: page.view.bottomAnchor, constant: -12),
            label.leadingAnchor.constraint(equalTo: page.view.leadingAnchor, constant: 14),
            label.trailingAnchor.constraint(equalTo: page.view.trailingAnchor, constant: -14),
            label.widthAnchor.constraint(equalToConstant: width)
        ])
        page.view.frame.size = page.view.fittingSize
        page.preferredContentSize = page.view.fittingSize
        return page
    }

    @objc private func showText(_ sender: Any?) {
        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentViewController = makePage()
        popover.show(relativeTo: bounds, of: self, preferredEdge: .maxY)
    }
}
