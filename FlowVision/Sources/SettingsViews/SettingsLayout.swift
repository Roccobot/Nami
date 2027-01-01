//
//  SettingsLayout.swift
//  Nami
//
//  What each pane of the settings shows, and in which order. The xibs stay as in FlowVision and
//  the rows of Nami are built in code next to what they are about: here, once every pane has made
//  its own, the rows come out of the grids and go to the pane and to the place they have in Nami.
//  A row keeps the controller it comes from, which goes on answering its controls.
//
//  - General: the theme, images and videos, the toolbar and the windows, thumbnails, the pointer,
//    the default app.
//  - Viewer: the backgrounds, the options of the large view (ViewerOptions.swift).
//  - Features: keys, trackpad and mice, filters, index, and two buttons that open a window.
//  - Advanced: the name of the person, the file of the settings, and what is seldom needed.
//
//  A text of the xibs that takes more than a line goes in the ⓘ of its option (`explained`).
//
//  A row that nothing here asks for, such as one that a new FlowVision adds, stays at the end of
//  the pane it is born in, and is in `leftOver` for the checks.
//

import Cocoa
import Settings

enum SettingsLayout {

    /// The titles of the rows left without a place.
    private(set) static var leftOver: [String] = []

    /// The panes in the order of the toolbar, with their rows in place. The tags of FlowVision
    /// have no pane any more: a button of Features opens them.
    static func panes() -> [SettingsPane] {
        let general = GeneralSettingsViewController(), viewer = CustomSettingsViewController()
        let features = ActionsSettingsViewController(), advanced = AdvancedSettingsViewController()
        arrange(general, viewer, features, advanced, TaggingSettingsViewController())
        return [general, viewer, features,
                // Settings > File Conversion, the settings and the profiles of the conversion window
                ConverterSettingsViewController(),
                advanced,
                // Settings > Info, last as in Aomidori for macOS (AboutSettingsViewController.swift)
                AboutSettingsViewController()]
    }

    private static func arrange(_ general: GeneralSettingsViewController, _ viewer: CustomSettingsViewController, _ features: ActionsSettingsViewController,
                                _ advanced: AdvancedSettingsViewController, _ tags: TaggingSettingsViewController) {
        let fromGeneral = PaneRows(general), fromViewer = PaneRows(viewer), fromFeatures = PaneRows(features)
        let fromAdvanced = PaneRows(advanced), fromTags = PaneRows(tags)
        // Nothing else keeps the controller of the tags, and its controls need it
        features.addChild(tags)

        // What leaves its pane
        let loop = fromViewer.take(viewer.loopBrowsingCheckbox, notes: false)
        let edges = fromViewer.take(viewer.clickEdgeToSwitchImageCheckbox, notes: false)
        let player = fromViewer.take(viewer.useInternalPlayerCheckbox).explained()
        let thumbnails = fromViewer.take(viewer.randomFolderThumbCheckbox)
        let search = fromViewer.take(viewer.usePinyinSearchCheckbox).explained()
        let filters = fromViewer.take(viewer.keepFilterStateWhenSwitchFolderCheckbox)
        let excluded = fromViewer.take(viewer.excludeContainerView)
        let permissions = fromGeneral.take(performing: #selector(GeneralSettingsViewController.openSystemPreferences(_:))).explained()
        let sensitivity = fromGeneral.take(general.scrollSensitivitySlider)
        let name = fromGeneral.take(general.userNameField)
        let index = fromTags.take(tags.enableEnhancedIndexCheckbox).explained()
        let custom = fromTags.take(tags.customTagView)

        // The checkbox of Nami goes to every window at once, and is about the thumbnails alone (TitleBarAutoHide.swift)
        let toolbar = fromGeneral.take(general.autoHideToolbarCheckbox).prefix(1).map { PaneRow(label: $0.label, content: ToolbarHiding.option()) }

        // MARK: General

        viewer.loopBrowsingCheckbox.title = NSLocalizedString("Loop browsing\n(after the last item, go back to the first)", comment: "General settings: checkbox; the arrows go from the last image or video to the first, and the other way round")
        viewer.clickEdgeToSwitchImageCheckbox.title = NSLocalizedString("Side buttons to browse images", comment: "General settings: checkbox; the large view has a button on the left and one on the right that change image")
        fromGeneral.put([
            [AppTheme.row()],
            loop.labeled(NSLocalizedString("Images and videos:", comment: "General settings: label of the options on going from one image or video to the next")) + edges,
            toolbar + fromGeneral.take(general.terminateAfterLastWindowClosedCheckbox)
                + fromGeneral.take(general.radioHomeFolder),
            fromGeneral.take(performing: #selector(GeneralSettingsViewController.createTabsOnTheFlyToggled(_:))),
            // How the thumbnails look comes before what they do
            ([PaneRow(content: LayoutButton())] + thumbnails.map { PaneRow(content: $0.content) })
                .labeled(NSLocalizedString("Thumbnails:", comment: "Settings: label of the button 'Excluded folders', and of a text in the window Nami's features")),
            fromGeneral.take(general.autoHideCursorWhenFullscreenCheckbox) + fromGeneral.take(general.collectionViewItemShowTooltipCheckbox),
            fromGeneral.take(performing: #selector(GeneralSettingsViewController.setAsDefaultApp(_:))).explained(),
            player.labeled(NSLocalizedString("Video:", comment: "General settings: label of the option on the player of the videos"))
        ])

        // MARK: Viewer

        let backgrounds = column([
            heading(NSLocalizedString("Images", comment: "Viewer settings, Background: title of the choices for the images")), fromViewer.take(viewer.radioGlass).first?.content,
            heading(NSLocalizedString("Videos", comment: "Viewer settings, Background: title of the choices for the videos")), fromViewer.take(viewer.radioGlassForVideo).first?.content
        ])
        if backgrounds.arrangedSubviews.count == 4 { backgrounds.setCustomSpacing(18, after: backgrounds.arrangedSubviews[1]) }
        fromViewer.put([
            [PaneRow(label: caption(NSLocalizedString("Background:", comment: "Viewer settings: label of the backgrounds of images and videos")), content: backgrounds)],
            ViewerOptions.rows().enumerated().map { PaneRow(label: caption($1.label), content: $1.content, isApart: $0 > 0) }
        ])

        // MARK: Features

        let keys = fromFeatures.take(performing: #selector(ActionsSettingsViewController.enterKeyFuncToggled(_:)))
            + fromFeatures.take(performing: #selector(ActionsSettingsViewController.escKeyFuncToggled(_:)))
        let devices = fromFeatures.take(performing: #selector(ActionsSettingsViewController.twoFingersChangeImageToggled(_:)))
            + fromFeatures.take(MagicMouseSettings.self) + fromFeatures.take(WheelSettings.self) + sensitivity
        // What is left of the pane are texts that tell what Nami does, with nothing to choose
        var texts = fromFeatures.takeAll { $0.content is NSTextField }
        texts += guides(like: texts.first?.content as? NSTextField)
        let discover = SettingsWindowButton(NSLocalizedString("Discover Nami's features", comment: "Features settings: button; opens the window that tells what gestures, shortcuts and profiles do"),
                                            window: NSLocalizedString("Nami's features", comment: "Settings: title of the window that tells what gestures, shortcuts and profiles do"), width: 680) {
            let grid = PaneRows.emptyGrid()
            PaneRows.fill(grid, with: texts.map { [$0] })
            return grid
        }
        let tagsButton = SettingsWindowButton(NSLocalizedString("Tags…", comment: "Features settings: button; opens the window with the custom tags, the tags of the Finder that Nami offers"),
                                              window: NSLocalizedString("Tags", comment: "Settings: title of the window with the custom tags, the tags of the Finder that Nami offers"), width: 480) {
            page([heading(NSLocalizedString("Custom tags", comment: "Settings > Tags: title of the list of the custom tags"))] + custom.map(\.content))
        }
        let windows = NSStackView(views: [tagsButton, discover])
        windows.spacing = 12
        fromFeatures.put([keys, devices, filters + index, [PaneRow(content: windows)]])

        // MARK: Advanced

        let folders = SettingsWindowButton(NSLocalizedString("Excluded folders…", comment: "Advanced settings: button; opens the window with the folders whose images are not used for thumbnails"),
                                           window: NSLocalizedString("Excluded folders", comment: "Settings: title of the window with the folders whose images are not used for thumbnails"), width: 480) {
            page(excluded.map(\.content))
        }
        fromAdvanced.put([
            name + fromAdvanced.take(performing: #selector(AdvancedSettingsViewController.exportSettings(_:))),
            permissions,
            search + [PaneRow(label: caption(NSLocalizedString("Thumbnails:", comment: "Settings: label of the button 'Excluded folders', and of a text in the window Nami's features")), content: folders)],
            fromAdvanced.take(advanced.useFFmpegRadioButton).explained(),
            fromAdvanced.take(advanced.thumbThreadNumStepper) + fromAdvanced.take(advanced.folderSearchDepthStepper).explained(),
            fromAdvanced.takeAll { $0.content == nil } + fromAdvanced.take(advanced.thumbThreadNumStepper_External).explained()
                + fromAdvanced.take(advanced.folderSearchDepthStepper_External).explained(),
            fromAdvanced.take(advanced.memUseLimitSlider).explained(),
            ThumbStoreOptions.rows()
        ])

        leftOver = [fromGeneral, fromViewer, fromFeatures, fromAdvanced, fromTags].flatMap(\.titlesLeft)
    }

    /// What FlowVision says in the 'Readme...' of its menus, for what has no option in the settings.
    private static func guides(like model: NSTextField?) -> [PaneRow] {
        [(NSLocalizedString("Videos:", comment: "Settings > Nami's features: label of the text on the player of the videos"), NSLocalizedString("video-play-info", comment: "对于视频播放的说明...")),
         (NSLocalizedString("Sorting:", comment: "Settings > Nami's features: label of the text on the order of the files"), NSLocalizedString("sort-readme", comment: "排序说明...")),
         (NSLocalizedString("Thumbnails:", comment: "Settings: label of the button 'Excluded folders', and of a text in the window Nami's features"), NSLocalizedString("gen-thumb-info", comment: "对于高清缩略图的说明...")),
         (NSLocalizedString("Recursive mode:", comment: "Settings > Nami's features: label of the text on the mode that shows the files of the subfolders too"), NSLocalizedString("recursive-mode-info", comment: "对于递归模式的说明...")),
         (NSLocalizedString("Ratings:", comment: "Settings > Nami's features: label of the text on the stars of the images"), NSLocalizedString("rating-info", comment: "对于评级的说明..."))
        ].map { PaneRow(label: caption($0), content: guide($1, like: model)) }
    }

    /// A long text with the size and the color of those of the xibs, and its **titles** in bold.
    private static func guide(_ text: String, like model: NSTextField?) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: "")
        let marked = NSMutableAttributedString(attributedString: parseSimpleMarkup(text, fontSize: model?.font?.pointSize ?? NSFont.smallSystemFontSize))
        let whole = NSRange(location: 0, length: marked.length)
        marked.addAttribute(.foregroundColor, value: model?.textColor ?? .secondaryLabelColor, range: whole)
        marked.removeAttribute(.paragraphStyle, range: whole)
        label.attributedStringValue = marked
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }

    // MARK: Pieces

    static func caption(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.alignment = .right
        return label
    }

    static func heading(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        return label
    }

    /// Views one under the other, from the same edge.
    static func column(_ views: [NSView?], spacing: CGFloat = 8) -> NSStackView {
        let stack = NSStackView(views: views.compactMap { $0 })
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = spacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }

    /// The content of a small window: views as wide as it is, one under the other.
    private static func page(_ views: [NSView?]) -> NSView {
        let stack = column(views, spacing: 10)
        for view in stack.arrangedSubviews { view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
        return stack
    }
}

// MARK: - Rows

struct PaneRow {
    /// In the first column, on the right.
    var label: NSView?
    /// In the second column; nil where the first view goes through both.
    var content: NSView?
    /// With more space above, after a row of more lines.
    var isApart = false
}

extension Array where Element == PaneRow {
    /// The same rows, the first one with this label.
    func labeled(_ title: String) -> [PaneRow] {
        enumerated().map { $0 == 0 ? PaneRow(label: SettingsLayout.caption(title), content: $1.content) : $1 }
    }

    /// The same rows, with the text under them in the ⓘ next to the first one.
    func explained() -> [PaneRow] {
        guard count > 1, let option = first?.content, let row = last, row.label == nil, let note = row.content as? NSTextField, !note.isEditable else { return self }
        var rows = self
        rows.removeLast()
        rows[0].content = InfoButton.beside(option, note, text: note.stringValue)
        return rows
    }
}

/// The rows of a pane: they come out of its grid, and `put` gives the pane a new one. The grid of
/// the xib cannot be emptied: AppKit refuses to remove a row whose cells are merged.
private final class PaneRows {
    private let grid: NSGridView?
    /// Nil is the line between two groups.
    private var rows: [PaneRow?] = []

    init(_ pane: NSViewController) {
        let old = pane.view.subviews.lazy.compactMap { $0 as? NSGridView }.first
        grid = old.map { _ in Self.emptyGrid() }
        guard let old = old, let grid = grid else { return }
        func view(_ column: Int, _ row: Int) -> NSView? {
            let view = old.cell(atColumnIndex: column, rowIndex: row).contentView
            return view === NSGridCell.emptyContentView ? nil : view
        }
        for row in 0..<old.numberOfRows {
            let first = view(0, row), second = view(1, row)
            rows.append(first is NSBox ? nil : PaneRow(label: first, content: second === first ? nil : second))
        }
        // The new grid takes the place of the old one, held by the same constraints
        let holds = pane.view.constraints.filter { $0.firstItem === old || $0.secondItem === old }.compactMap { hold -> NSLayoutConstraint? in
            guard let first = hold.firstItem else { return nil }
            let copy = NSLayoutConstraint(item: first === old ? grid : first, attribute: hold.firstAttribute, relatedBy: hold.relation,
                                          toItem: hold.secondItem === old ? grid : hold.secondItem, attribute: hold.secondAttribute,
                                          multiplier: hold.multiplier, constant: hold.constant)
            copy.priority = hold.priority
            return copy
        }
        for row in rows.compactMap({ $0 }) {
            row.label?.removeFromSuperview()
            row.content?.removeFromSuperview()
        }
        old.removeFromSuperview()
        pane.view.addSubview(grid)
        // The width of a grid is a constant, which the settings window changes (SettingsWindowFit.widen)
        NSLayoutConstraint.activate(holds + [grid.widthAnchor.constraint(equalToConstant: SettingsWindowFit.narrowestWidth - SettingsWindowFit.gridMargins)])
    }

    /// A grid as those of the xibs: labels on the right, what they name on the left.
    static func emptyGrid() -> NSGridView {
        let grid = NSGridView(numberOfColumns: 2, rows: 0)
        grid.translatesAutoresizingMaskIntoConstraints = false
        grid.rowSpacing = 8
        grid.columnSpacing = 10
        grid.xPlacement = .center
        grid.yPlacement = .center
        grid.rowAlignment = .none
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).xPlacement = .leading
        return grid
    }

    /// Takes the row with this view and, with `notes`, the ones under it without a label of their own.
    func take(_ view: NSView?, notes: Bool = true) -> [PaneRow] {
        guard let view = view else { return [] }
        return take(notes: notes) { view.isDescendant(of: $0) }
    }

    /// The same for the row with a control that does this.
    func take(performing action: Selector) -> [PaneRow] {
        take(notes: true) { Self.every($0).contains { ($0 as? NSControl)?.action == action } }
    }

    /// The same for the row with a view of this kind.
    func take<Kind: NSView>(_ kind: Kind.Type) -> [PaneRow] {
        take(notes: true) { $0 is Kind }
    }

    private func take(notes: Bool, where isWanted: (NSView) -> Bool) -> [PaneRow] {
        guard let start = rows.firstIndex(where: { ($0?.content).map(isWanted) == true }) else { return [] }
        var end = start + 1
        while notes, end < rows.count, let row = rows[end], row.label == nil { end += 1 }
        defer { rows.removeSubrange(start..<end) }
        return rows[start..<end].compactMap { $0 }
    }

    func takeAll(where isWanted: (PaneRow) -> Bool) -> [PaneRow] {
        let taken = rows.compactMap { $0 }.filter(isWanted)
        rows.removeAll { $0.map(isWanted) == true }
        return taken
    }

    /// The titles of the rows that nobody took.
    var titlesLeft: [String] {
        rows.compactMap { $0 }.map { row in
            [row.label, row.content].compactMap { $0 }.flatMap(Self.every).compactMap { ($0 as? NSButton)?.title ?? ($0 as? NSTextField)?.stringValue }.first ?? "a row without a title"
        }
    }

    /// Fills the grid with these groups, a line between one and the next, and the rows left.
    func put(_ groups: [[PaneRow]]) {
        guard let grid = grid else { return }
        Self.fill(grid, with: groups + [rows.compactMap { $0 }])
    }

    static func fill(_ grid: NSGridView, with groups: [[PaneRow]]) {
        for (index, group) in groups.filter({ !$0.isEmpty }).enumerated() {
            if index > 0 {
                let line = NSBox()
                line.boxType = .separator
                let row = grid.addRow(with: [line, NSGridCell.emptyContentView])
                row.height = 20
                row.mergeCells(in: NSRange(location: 0, length: 2))
                row.cell(at: 0).xPlacement = .fill
            }
            for item in group {
                let row = grid.addRow(with: [item.label ?? NSGridCell.emptyContentView, item.content ?? NSGridCell.emptyContentView])
                if item.isApart { row.topPadding = 6 }
                if item.content == nil {
                    row.mergeCells(in: NSRange(location: 0, length: 2))
                    row.cell(at: 0).xPlacement = .leading
                } else if hasBaseline(item.content) {
                    row.rowAlignment = .firstBaseline
                    row.yPlacement = .top
                }
                // A label keeps to one line, whatever room its option would like
                if item.content != nil, let label = item.label as? NSTextField {
                    label.setContentCompressionResistancePriority(.init(999), for: .horizontal)
                    if !label.stringValue.contains("\n") { label.maximumNumberOfLines = 1 }
                }
            }
        }
    }

    /// A plain view, as those of the xibs around two buttons, has no line of text.
    private static func hasBaseline(_ view: NSView?) -> Bool {
        if let stack = view as? NSStackView { return hasBaseline(stack.arrangedSubviews.first) }
        return view is NSControl
    }

    private static func every(_ view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap(every)
    }
}

// MARK: - Windows

/// 'Layout…', as in the View menu: how the thumbnails of the window used last look. It works while
/// there is such a window.
final class LayoutButton: NSButton {
    init() {
        super.init(frame: .zero)
        title = NSLocalizedString("Layout…", comment: "View menu, ⋯ menu and General settings: opens the options on how the thumbnails look (names, spaces, borders)")
        setButtonType(.momentaryPushIn)
        bezelStyle = .rounded
        target = self
        action = #selector(open(_:))
        for change in [NSWindow.didBecomeKeyNotification, NSWindow.didBecomeMainNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: change, object: nil)
        }
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Of the windows with images, the one in front.
    private var viewController: ViewController? {
        NSApp.orderedWindows.lazy.compactMap(\.flowViewController).first ?? getAnyViewController()
    }

    @objc private func refresh() {
        isEnabled = viewController != nil
    }

    @objc private func open(_ sender: Any?) {
        guard let window = window else { return }
        viewController?.customLayoutStylePrompt(on: window)
    }
}

/// A button of the settings that opens a window with what needs no place in a pane. The window is
/// made the first time, and it is the same one from then on.
final class SettingsWindowButton: NSButton {
    private(set) lazy var subwindow = SettingsSubwindow(title: windowTitle, width: windowWidth, content: content())
    private let windowTitle: String
    private let windowWidth: CGFloat
    private let content: () -> NSView

    init(_ title: String, window: String, width: CGFloat, content: @escaping () -> NSView) {
        windowTitle = window
        windowWidth = width
        self.content = content
        super.init(frame: .zero)
        self.title = title
        setButtonType(.momentaryPushIn)
        bezelStyle = .rounded
        target = self
        action = #selector(open(_:))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func open(_ sender: Any?) {
        subwindow.open(over: window)
    }
}

/// As tall as its content, which scrolls where the screen is lower. Esc closes it.
final class SettingsSubwindow: NSWindow {
    private static let margin: CGFloat = 20
    /// The window it was opened from, which comes back in front when this one closes: macOS would
    /// choose the main window, and that one would cover it.
    private weak var opener: NSWindow?

    init(title: String, width: CGFloat, content: NSView) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: width, height: 300), styleMask: [.titled, .closable], backing: .buffered, defer: true)
        self.title = title
        isReleasedWhenClosed = false
        collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]

        let page = NSView(), scroll = NSScrollView()
        content.translatesAutoresizingMaskIntoConstraints = false
        page.translatesAutoresizingMaskIntoConstraints = false
        page.addSubview(content)
        scroll.contentView = TopClipView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.verticalScrollElasticity = .none
        scroll.documentView = page
        contentView = scroll
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: page.topAnchor, constant: Self.margin),
            content.bottomAnchor.constraint(equalTo: page.bottomAnchor, constant: -Self.margin),
            content.leadingAnchor.constraint(equalTo: page.leadingAnchor, constant: Self.margin),
            content.trailingAnchor.constraint(equalTo: page.trailingAnchor, constant: -Self.margin),
            page.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            page.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            page.widthAnchor.constraint(equalToConstant: width)
        ])
    }

    /// Shows it in the middle of another window, or where it is when it is open already.
    func open(over other: NSWindow?) {
        if !isVisible, let scroll = contentView as? NSScrollView, let page = scroll.documentView {
            let screen = (other?.screen ?? NSScreen.main)?.visibleFrame ?? frame
            SettingsWindowFit.settle(page)
            let bars = frame.height - contentRect(forFrameRect: frame).height
            let size = NSSize(width: page.fittingSize.width, height: min(ceil(page.fittingSize.height), screen.height - bars))
            setContentSize(size)
            let middle = other?.frame ?? screen
            setFrameOrigin(NSPoint(x: max(min((middle.midX - frame.width / 2).rounded(), screen.maxX - frame.width), screen.minX),
                                   y: max(min((middle.midY - frame.height / 2).rounded(), screen.maxY - frame.height), screen.minY)))
            scroll.contentView.scroll(to: .zero)
        }
        opener = other
        makeKeyAndOrderFront(nil)
    }

    override func close() {
        super.close()
        if let opener = opener, opener.isVisible { opener.makeKeyAndOrderFront(nil) }
    }

    override func cancelOperation(_ sender: Any?) {
        performClose(sender)
    }
}
