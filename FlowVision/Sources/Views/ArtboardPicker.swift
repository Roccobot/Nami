//
//  ArtboardPicker.swift
//  Nami
//
//  An Illustrator file with several artboards shows one at a time, the first one when it opens. At
//  the bottom of the large view a small bar says which one is on show, goes to the one before and
//  to the next, and lists them all. The thumbnails and the converter always take the first one.
//

import Cocoa

/// The artboard chosen for a file, when it is not the first.
struct ArtboardChoice {
    let path: String
    let index: Int
    /// Its size, in the units of the file: the artboards of a file can have different ones.
    let size: NSSize
}

final class ArtboardPicker: NSView {
    static let height: CGFloat = 26

    private(set) var index = 0
    private(set) var count = 1
    /// Called with the artboard to show.
    var onChoice: ((Int) -> Void)?

    let previous = ArtboardPicker.button("chevron.left", NSLocalizedString("Previous artboard", comment: "Large view, Illustrator file with several artboards: tooltip of the button that shows the one before"))
    let next = ArtboardPicker.button("chevron.right", NSLocalizedString("Next artboard", comment: "Large view, Illustrator file with several artboards: tooltip of the button that shows the next one"))
    let list = NSButton(title: "", target: nil, action: nil)

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.backgroundColor = CGColor(gray: 0, alpha: 0.6)
        layer?.cornerRadius = Self.height / 2
        isHidden = true

        list.isBordered = false
        list.toolTip = NSLocalizedString("Choose an artboard", comment: "Large view, Illustrator file with several artboards: tooltip of the text that opens their list")
        previous.target = self
        previous.action = #selector(goBack)
        next.target = self
        next.action = #selector(goOn)
        list.target = self
        list.action = #selector(openList)
        let row = NSStackView(views: [previous, list, next])
        row.spacing = 2
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.height),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 3),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -3),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
            list.heightAnchor.constraint(equalToConstant: 20),
        ] + [previous, next].flatMap { [$0.widthAnchor.constraint(equalToConstant: 24), $0.heightAnchor.constraint(equalToConstant: 20)] })
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private static func button(_ symbol: String, _ name: String) -> NSButton {
        let button = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: name)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold)) ?? NSImage(), target: nil, action: nil)
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.contentTintColor = .white
        button.toolTip = name
        return button
    }

    /// Shows which artboard is on show; nothing for a file with one.
    func show(_ index: Int, of count: Int) {
        self.index = index
        self.count = count
        isHidden = count < 2
        guard !isHidden else { return }
        let text = String(format: NSLocalizedString("Artboard %1$d of %2$d", comment: "Large view, Illustrator file with several artboards: which one is on show"), index + 1, count)
        list.attributedTitle = NSAttributedString(string: "  \(text)  ", attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.white])
        list.setAccessibilityLabel(text)
        previous.isEnabled = index > 0
        next.isEnabled = index + 1 < count
    }

    @objc private func goBack() { choose(index - 1) }
    @objc private func goOn() { choose(index + 1) }

    private func choose(_ index: Int) {
        guard (0..<count).contains(index), index != self.index else { return }
        onChoice?(index)
    }

    func makeList() -> NSMenu {
        let menu = NSMenu()
        for number in 0..<count {
            let item = NSMenuItem(title: String(format: NSLocalizedString("Artboard %d", comment: "Large view, Illustrator file with several artboards: one of them, by its number"), number + 1),
                                  action: #selector(chooseFromList(_:)), keyEquivalent: "")
            item.target = self
            item.tag = number
            item.state = number == index ? .on : .off
            menu.addItem(item)
        }
        return menu
    }

    @objc private func openList() {
        let menu = makeList()
        menu.popUp(positioning: menu.item(at: index), at: NSPoint(x: 0, y: 0), in: list)
    }

    @objc private func chooseFromList(_ item: NSMenuItem) { choose(item.tag) }
}

extension LargeImageView {

    func installArtboardPicker() {
        addSubview(artboardPicker)
        NSLayoutConstraint.activate([
            artboardPicker.centerXAnchor.constraint(equalTo: centerXAnchor),
            artboardPicker.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14),
        ])
        artboardPicker.onChoice = { [weak self] in self?.showArtboard($0) }
    }

    /// The artboard on show, from 0.
    var artboard: Int { currentChoice?.index ?? 0 }

    /// The size of what is on show: that of the file, or of the artboard chosen.
    var shownOriginalSize: NSSize? { currentChoice?.size ?? file.originalSize }

    private var currentChoice: ArtboardChoice? { artboardChoice?.path == file.path ? artboardChoice : nil }

    func refreshArtboardPicker() {
        let count = imageView.isHidden || isInEditMode ? 1 : imageView.artboardCount
        artboardPicker.show(artboard, of: count)
    }

    /// Reads another artboard of the file on show, away from the main thread, and shows it fitted as
    /// a file just opened.
    func showArtboard(_ index: Int) {
        guard let url = URL(string: file.path), SVGDocument.handles(url), index != artboard else { return }
        let file = file
        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            guard let document = SVGDocument.load(url, artboard: index) else { return }
            DispatchQueue.main.async {
                guard let self, self.file === file, let viewController = getViewController(self) else { return }
                self.artboardChoice = index == 0 ? nil : ArtboardChoice(path: file.path, index: index, size: document.size)
                viewController.lastDoNotGenResized = false
                viewController.changeLargeImage(firstShowThumb: false, resetSize: true)
            }
        }
    }
}
