import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Icons of the files of the list, one for each extension.
enum FileIcons {
    private static var cache: [String: NSImage] = [:]

    /// The icon of the type a file name says. Asked from the main thread.
    static func icon(forName name: String) -> NSImage {
        let ext = (name as NSString).pathExtension.lowercased()
        if let known = cache[ext] { return known }
        let icon = NSWorkspace.shared.icon(for: UTType(filenameExtension: ext) ?? .data)
        cache[ext] = icon
        return icon
    }
}

/// The files, one for each row: the originals or the files the conversion writes. It is a table of
/// AppKit: a click tells the model which picture to show even when the row is already selected, and
/// the context menu belongs to the row under the pointer, selected or not.
struct FileTable: NSViewRepresentable {
    @ObservedObject var model: ConversionModel

    func makeCoordinator() -> Coordinator { Coordinator(model) }

    func makeNSView(context: Context) -> NSScrollView {
        let table = Table()
        table.style = .inset
        table.rowHeight = 24
        // The ground is the one of the card around the table, as in the other parts of the window.
        table.backgroundColor = .clear
        table.allowsMultipleSelection = true
        table.allowsColumnReordering = false
        table.columnAutoresizingStyle = .noColumnAutoresizing
        for column in Column.allCases {
            let c = NSTableColumn(identifier: column.identifier)
            c.title = L10n.t(column.title)
            c.minWidth = 80
            c.width = column.width(model.widths)
            table.addTableColumn(c)
        }
        let coordinator = context.coordinator
        table.delegate = coordinator
        table.dataSource = coordinator
        table.target = coordinator
        table.action = #selector(Coordinator.clicked(_:))
        table.onDelete = { [weak coordinator] in coordinator?.model.removeSelectedInputs() }
        let menu = NSMenu()
        menu.delegate = coordinator
        table.menu = menu
        table.setAccessibilityLabel(L10n.t("tab.label"))
        coordinator.table = table

        let scroll = Scroll()
        scroll.onResize = { [weak coordinator] in coordinator?.fitColumns() }
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        coordinator.update()
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.model = model
        context.coordinator.update()
    }

    enum Column: String, CaseIterable {
        case name, folder, status
        var identifier: NSUserInterfaceItemIdentifier { NSUserInterfaceItemIdentifier(rawValue) }
        var title: String { "input.\(rawValue)" }
        func width(_ widths: ConversionModel.ColumnWidths) -> CGFloat {
            switch self {
            case .name: return widths.name
            case .folder: return widths.folder
            case .status: return widths.status
            }
        }
    }

    /// The view around the table, which says when its width changes.
    final class Scroll: NSScrollView {
        var onResize: (() -> Void)?
        private var lastWidth: CGFloat = 0

        override func tile() {
            super.tile()
            guard contentSize.width != lastWidth else { return }
            lastWidth = contentSize.width
            onResize?()
        }
    }

    /// The widths of the columns in the room there is: when their texts don't fit, the folder gives
    /// way, so that the state of the files stays in view.
    static func fitted(_ widths: ConversionModel.ColumnWidths, in room: CGFloat) -> ConversionModel.ColumnWidths {
        var next = widths
        let over = widths.name + widths.folder + widths.status - room
        if over > 0 { next.folder = max(widths.folder - over, min(widths.folder, 160)) }
        return next
    }

    /// The shape of a row: the one the system gives to the inset style.
    static func rowShape(_ rect: NSRect) -> NSBezierPath {
        NSBezierPath(roundedRect: rect.insetBy(dx: 10, dy: 0), xRadius: 6, yRadius: 6)
    }

    /// The table, with the Delete key and its own stripes: the ones of the system are opaque, and
    /// white in the light theme.
    final class Table: NSTableView {
        var onDelete: (() -> Void)?

        override func drawBackground(inClipRect clip: NSRect) {
            super.drawBackground(inClipRect: clip)
            let pitch = rowHeight + intercellSpacing.height
            // The rows start under the space the style leaves above the first one.
            let top = numberOfRows > 0 ? rect(ofRow: 0).minY : 0
            NSColor.labelColor.withAlphaComponent(0.05).setFill()
            var row = max(Int((clip.minY - top) / pitch), 0) | 1
            while top + CGFloat(row) * pitch < clip.maxY {
                FileTable.rowShape(NSRect(x: bounds.minX, y: top + CGFloat(row) * pitch, width: bounds.width, height: pitch)).fill()
                row += 2
            }
        }

        override func keyDown(with event: NSEvent) {
            let isDelete = event.charactersIgnoringModifiers.map { $0 == "\u{7f}" || $0 == "\u{f728}" } ?? false
            if isDelete, event.modifierFlags.intersection([.command, .option, .control]).isEmpty { onDelete?() } else { super.keyDown(with: event) }
        }
    }

    /// A row whose selection is seen on a translucent ground also when the table is not in use.
    final class Row: NSTableRowView {
        override func drawSelection(in dirtyRect: NSRect) {
            (isEmphasized ? NSColor.selectedContentBackgroundColor : NSColor.labelColor.withAlphaComponent(0.16)).setFill()
            FileTable.rowShape(bounds).fill()
        }
    }

    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSMenuDelegate {
        var model: ConversionModel
        weak var table: NSTableView?
        /// What the table shows: the list, the tab and the names it was filled with.
        private var shown: [InputItem] = []
        private var shownTab: ConversionModel.Tab?
        private var shownPlan = -1
        private var shownSelection = Set<URL>()
        private var widths = ConversionModel.ColumnWidths()
        /// The person has dragged the edge of a column.
        private var isHandmade = false
        private var isFitting = false
        /// The selection is being given to the table: it does not come from the person.
        private var isUpdating = false

        init(_ model: ConversionModel) { self.model = model; widths = model.widths }

        // MARK: From the model

        /// Brings the table up to date. Only the rows that have changed are made again: a list can have
        /// thousands of files, and the window is updated several times a second while they are converted.
        func update() {
            guard let table = table else { return }
            isUpdating = true
            defer { isUpdating = false }
            let next = model.inputs
            var isNew = false
            if model.tab != shownTab || model.plannedVersion != shownPlan || next.count != shown.count {
                isNew = true
            } else if next != shown {
                let changed = next.indices.filter { next[$0] != shown[$0] }
                isNew = changed.contains { next[$0].url != shown[$0].url }
                shown = next
                if !isNew { table.reloadData(forRowIndexes: IndexSet(changed), columnIndexes: IndexSet(integersIn: 0..<table.numberOfColumns)) }
            }
            if isNew {
                shown = next
                shownTab = model.tab
                shownPlan = model.plannedVersion
                table.reloadData()
            }
            if isNew || model.selectedInputs != shownSelection {
                shownSelection = model.selectedInputs
                let selected = IndexSet(shown.indices.filter { shownSelection.contains(shown[$0].url) })
                if table.selectedRowIndexes != selected { table.selectRowIndexes(selected, byExtendingSelection: false) }
            }
            if model.widths != widths {
                widths = model.widths
                isHandmade = false
                fitColumns()
            }
        }

        /// Gives the columns their widths, unless the person has dragged one since the texts changed.
        func fitColumns() {
            guard let table = table, let scroll = table.enclosingScrollView, !isHandmade, table.numberOfColumns > 0 else { return }
            let isNested = isFitting
            isFitting = true
            defer { isFitting = isNested }
            // The space between the columns, and the one the table leaves at its sides
            let columns = table.tableColumns.reduce(0) { $0 + $1.width }
            let around = table.rect(ofColumn: table.numberOfColumns - 1).maxX - columns + table.rect(ofColumn: 0).minX
            let next = FileTable.fitted(widths, in: scroll.contentSize.width - around)
            for column in Column.allCases {
                guard let c = table.tableColumn(withIdentifier: column.identifier), c.width != column.width(next) else { continue }
                c.width = column.width(next)
            }
        }

        func tableViewColumnDidResize(_ notification: Notification) {
            if !isFitting, table?.headerView?.resizedColumn ?? -1 >= 0 { isHandmade = true }
        }

        // MARK: Rows

        func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { Row() }

        func numberOfRows(in tableView: NSTableView) -> Int { shown.count }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            guard let id = tableColumn?.identifier, let column = Column(rawValue: id.rawValue), shown.indices.contains(row) else { return nil }
            let cell = tableView.makeView(withIdentifier: id, owner: nil) as? Cell ?? Cell(id, hasIcon: column == .name, hasBar: column == .status)
            let item = shown[row]
            switch column {
            case .name:
                let name = model.row(item).name
                cell.show(name, color: .labelColor, truncation: .byTruncatingMiddle)
                cell.imageView?.image = FileIcons.icon(forName: name.isEmpty ? item.url.lastPathComponent : name)
            case .folder:
                let folder = model.row(item).folder
                cell.show(folder, color: .secondaryLabelColor, truncation: .byTruncatingHead)
                cell.toolTip = folder
            case .status:
                cell.show(item.statusText, color: Self.color(item.status), truncation: .byTruncatingTail)
                cell.showProgress(item.status == .working ? item.progress : nil, label: item.statusText)
            }
            return cell
        }

        static func color(_ status: InputItem.Status) -> NSColor {
            switch status {
            case .done: return .systemGreen
            case .failed: return .systemRed
            case .skipped: return .systemOrange
            default: return .secondaryLabelColor
            }
        }

        // MARK: From the person

        func tableViewSelectionDidChange(_ notification: Notification) {
            guard !isUpdating else { return }
            choose()
        }

        /// A click on a row already selected asks for its picture as well.
        @objc func clicked(_ sender: NSTableView) {
            if sender.clickedRow >= 0 { choose() }
        }

        private func choose() {
            guard let table = table else { return }
            let urls = Set(table.selectedRowIndexes.compactMap { shown.indices.contains($0) ? shown[$0].url : nil })
            shownSelection = urls
            model.chooseInputs(urls)
        }

        // MARK: Context menu

        func menuNeedsUpdate(_ menu: NSMenu) {
            menu.removeAllItems()
            menu.autoenablesItems = false
            guard let row = table?.clickedRow, shown.indices.contains(row) else { return }
            let url = shown[row].url
            let convert = NSMenuItem(title: L10n.t("input.convertOnly"), action: #selector(convertOnly(_:)), keyEquivalent: "")
            convert.isEnabled = model.canConvert(only: url)
            let reveal = NSMenuItem(title: L10n.t("input.reveal"), action: #selector(reveal(_:)), keyEquivalent: "")
            reveal.isEnabled = model.fileToReveal(of: url) != nil
            for item in [convert, reveal] {
                item.target = self
                item.representedObject = url
                menu.addItem(item)
            }
        }

        @objc func convertOnly(_ sender: NSMenuItem) {
            if let url = sender.representedObject as? URL { model.convert(only: url) }
        }

        @objc func reveal(_ sender: NSMenuItem) {
            guard let url = sender.representedObject as? URL, let file = model.fileToReveal(of: url) else { return }
            NSWorkspace.shared.activateFileViewerSelecting([file])
        }
    }

    /// A cell with a text, and an icon before it or a bar in its place.
    final class Cell: NSTableCellView {
        private let label = NSTextField(labelWithString: "")
        private var bar: NSProgressIndicator?
        private var color = NSColor.labelColor

        init(_ id: NSUserInterfaceItemIdentifier, hasIcon: Bool, hasBar: Bool) {
            super.init(frame: .zero)
            identifier = id
            label.translatesAutoresizingMaskIntoConstraints = false
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            addSubview(label)
            textField = label
            var leading = leadingAnchor
            if hasIcon {
                let icon = NSImageView()
                icon.translatesAutoresizingMaskIntoConstraints = false
                addSubview(icon)
                imageView = icon
                NSLayoutConstraint.activate([icon.leadingAnchor.constraint(equalTo: leadingAnchor), icon.centerYAnchor.constraint(equalTo: centerYAnchor),
                                             icon.widthAnchor.constraint(equalToConstant: 16), icon.heightAnchor.constraint(equalToConstant: 16)])
                leading = icon.trailingAnchor
            }
            NSLayoutConstraint.activate([label.leadingAnchor.constraint(equalTo: leading, constant: hasIcon ? 6 : 0),
                                         label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
                                         label.centerYAnchor.constraint(equalTo: centerYAnchor)])
            if hasBar {
                let bar = NSProgressIndicator()
                bar.isIndeterminate = false
                bar.controlSize = .small
                bar.minValue = 0
                bar.maxValue = 1
                bar.isHidden = true
                bar.translatesAutoresizingMaskIntoConstraints = false
                addSubview(bar)
                self.bar = bar
                NSLayoutConstraint.activate([bar.leadingAnchor.constraint(equalTo: leadingAnchor), bar.centerYAnchor.constraint(equalTo: centerYAnchor),
                                             bar.widthAnchor.constraint(equalToConstant: ConversionModel.progressWidth)])
            }
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        func show(_ text: String, color: NSColor, truncation: NSLineBreakMode) {
            label.stringValue = text
            label.lineBreakMode = truncation
            label.toolTip = text.isEmpty ? nil : text
            self.color = color
            recolor()
        }

        func showProgress(_ progress: Double?, label text: String) {
            bar?.isHidden = progress == nil
            label.isHidden = progress != nil
            bar?.doubleValue = progress ?? 0
            bar?.setAccessibilityLabel(text)
        }

        /// On the accent color of a selected row every text is white.
        override var backgroundStyle: NSView.BackgroundStyle { didSet { recolor() } }
        private func recolor() { label.textColor = backgroundStyle == .emphasized ? .alternateSelectedControlTextColor : color }
    }
}
