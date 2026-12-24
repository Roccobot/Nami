//
//  SelectionPill.swift
//  Nami
//
//  How many items are selected in the grid: a turquoise capsule at the bottom right, over the
//  thumbnails, shown only with two or more items selected. It lets clicks through.
//

import Cocoa

final class SelectionPill: NSView {
    private static let background = NSColor(srgbRed: 0x43 / 255, green: 0xb5 / 255, blue: 0x9e / 255, alpha: 1)
    /// 6.2:1 on the turquoise background, in both themes.
    private static let ink = NSColor(srgbRed: 0, green: 0x29 / 255, blue: 0x2d / 255, alpha: 1)
    private static let height: CGFloat = 26

    private let label = NSTextField(labelWithString: "")
    private weak var viewController: ViewController?
    private var observations: [NSKeyValueObservation] = []
    private var isUpdateScheduled = false

    init(viewController: ViewController) {
        self.viewController = viewController
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.backgroundColor = Self.background.cgColor
        layer?.cornerRadius = Self.height / 2
        isHidden = true

        label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        label.textColor = Self.ink
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.height),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        observations = [
            viewController.collectionView.observe(\.selectionIndexPaths) { [weak self] _, _ in self?.scheduleUpdate() },
            viewController.largeImageView.observe(\.isHidden) { [weak self] _, _ in self?.scheduleUpdate() },
        ]
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// A rubber-band selection changes the set many times per frame: one update per run loop turn
    /// is enough.
    func scheduleUpdate() {
        guard !isUpdateScheduled else { return }
        isUpdateScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isUpdateScheduled = false
            self.update()
        }
    }

    private func update() {
        guard let viewController, viewController.largeImageView.isHidden else { isHidden = true; return }
        let selection = viewController.collectionView.selectionIndexPaths
        guard selection.count > 1 else { isHidden = true; return }

        var total = 0, selected = 0, bytes = 0
        let fileDB = viewController.fileDB
        fileDB.lock()
        if let files = fileDB.db[SortKeyDir(fileDB.curFolder)]?.files {
            total = files.count
            for indexPath in selection {
                guard let file = files.elementSafe(atOffset: indexPath.item)?.1 else { continue }
                selected += 1
                if !file.isDir { bytes += file.fileSize ?? 0 }
            }
        }
        fileDB.unlock()
        guard selected > 1 else { isHidden = true; return }

        let format = NSLocalizedString("%1$@ of %2$@", comment: "Pill over the grid: selected items of all the items shown")
        var text = String(format: format, Self.number(selected), Self.number(total))
        if bytes > 0 { text += " · " + readableFileSize(bytes) }
        label.stringValue = text
        setAccessibilityLabel(text)
        isHidden = false
    }

    private static func number(_ value: Int) -> String {
        NumberFormatter.localizedString(from: NSNumber(value: value), number: .decimal)
    }
}

extension ViewController {
    /// Puts the pill right above the grid, so the large image and the search box still cover it.
    func setupSelectionPill() {
        guard let scrollView = mainScrollView, let host = scrollView.superview else { return }
        let pill = SelectionPill(viewController: self)
        host.addSubview(pill, positioned: .above, relativeTo: scrollView)
        NSLayoutConstraint.activate([
            pill.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor, constant: -20),
            pill.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: -14),
            pill.leadingAnchor.constraint(greaterThanOrEqualTo: scrollView.leadingAnchor, constant: 20),
        ])
        collectionView.selectionPill = pill
    }
}
