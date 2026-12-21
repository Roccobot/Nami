//
//  InterfaceTranslator.swift
//  Nami
//
//  Rewrites the texts already on screen in the language Nami switches to: the main menu and
//  every window (titles, toolbars, labels, placeholders, buttons, pop-up menus, segmented
//  controls, tabs, boxes, table headers, tooltips, contextual menus of the views). A text is
//  matched whole, through the strings tables of the app: old text, its key in a table, the text
//  of the new language for that key.
//
//  The English texts of the storyboard and of the settings xibs exist only inside the compiled
//  nibs: the build phase 'Export Base Strings' copies them to Resources/BaseStrings.
//
//  Left alone: what the user typed (editable fields, text views), data (thumbnails, table rows,
//  path controls) and texts built with arguments (%d, %@), which the code refreshes when it
//  writes them again.
//

import Cocoa
import Settings

@MainActor
final class InterfaceTranslator {
    static let shared = InterfaceTranslator()

    /// One strings table of the app: its texts per language and, for the storyboard and the xibs,
    /// the development-language texts exported at build time.
    private struct Table {
        let name: String
        var texts: [String: [String: String]] = [:]
        var base: [String: String]?

        var keys: Set<String> {
            var keys = Set(base.map { Array($0.keys) } ?? [])
            for table in texts.values { keys.formUnion(table.keys) }
            return keys
        }

        /// The text a lookup returns in `language`, as NSBundle answers it: the language's own
        /// text, else the nib's text, else (for tables of the code) the key itself.
        func text(_ language: String, _ key: String) -> String? {
            if let text = texts[language]?[key] { return text }
            if let base { return base[key] }
            return key
        }
    }

    private lazy var tables: [Table] = loadTables()
    /// Old text to new text, per table, for each language switched to.
    private var maps: [String: [String: [String: String]]] = [:]
    /// The maps of the pass in progress, in the order they are searched.
    private var order: [[String: String]] = []
    /// Windows already translated into the current language.
    private var translated = NSHashTable<NSWindow>.weakObjects()

    // MARK: Passes

    /// The main menu, then every window of the app.
    func translateAll(to language: String) {
        translated.removeAllObjects()
        if let menu = NSApp.mainMenu {
            // The storyboard owns the main menu: its table first.
            use(language, first: ["Main", "Localizable"])
            translate(menu)
        }
        for window in NSApp.windows {
            translate(window, to: language)
        }
    }

    /// One window, once per language.
    func translateOnce(_ window: NSWindow, to language: String) {
        guard !translated.contains(window) else { return }
        translate(window, to: language)
    }

    private func translate(_ window: NSWindow, to language: String) {
        // Windows mostly show texts of the code: its table before the storyboard's.
        use(language, first: ["Localizable"], last: ["Main"])
        translated.add(window)
        // Browser windows title themselves after the folder and rebuild their toolbar on their own.
        let isBrowser = window.windowController is WindowController
        if !isBrowser {
            if let text = lookup(window.title) { window.title = text }
            if let toolbar = window.toolbar { translate(toolbar) }
        }
        if let content = window.contentView { walk(content) }
        for accessory in window.titlebarAccessoryViewControllers {
            walk(accessory.view)
        }
        // The settings panes not on screen keep their views outside the window.
        if window.windowController is SettingsWindowController {
            for pane in window.contentViewController?.children ?? [] where pane.view.window == nil {
                walk(pane.view)
            }
        }
    }

    // MARK: Menus, toolbars, views

    private func translate(_ menu: NSMenu) {
        if let text = lookup(menu.title) { menu.title = text }
        for item in menu.items where !item.isSeparatorItem {
            // The window list of the Window menu shows window titles, not texts of the app.
            if item.action == #selector(NSWindow.makeKeyAndOrderFront(_:)) { continue }
            if let attributed = item.attributedTitle {
                if let text = lookup(attributed.string) { item.attributedTitle = retitled(attributed, text) }
            } else if let text = lookup(item.title) {
                item.title = text
            }
            if let tip = item.toolTip, let text = lookup(tip) { item.toolTip = text }
            if let submenu = item.submenu { translate(submenu) }
        }
    }

    private func translate(_ toolbar: NSToolbar) {
        for item in toolbar.items {
            translate(item)
            if let group = item as? NSToolbarItemGroup {
                group.subitems.forEach { translate($0) }
            }
        }
    }

    private func translate(_ item: NSToolbarItem) {
        if let text = lookup(item.label) { item.label = text }
        if let text = lookup(item.paletteLabel) { item.paletteLabel = text }
        if let tip = item.toolTip, let text = lookup(tip) { item.toolTip = text }
        if let menuItem = item.menuFormRepresentation, let text = lookup(menuItem.title) { menuItem.title = text }
        if let view = item.view { walk(view) }
    }

    private func walk(_ view: NSView) {
        if let tip = view.toolTip, let text = lookup(tip) { view.toolTip = text }
        // A pop-up button's menu holds its items, translated here too. A text view's menu is the
        // one AppKit shares among all of them.
        if !(view is NSTextView), let menu = view.menu { translate(menu) }

        switch view {
        case is NSCollectionView, is NSTextView, is NSPathControl:
            return
        case let table as NSTableView:
            for column in table.tableColumns {
                if let text = lookup(column.title) { column.title = text }
                if let tip = column.headerToolTip, let text = lookup(tip) { column.headerToolTip = text }
            }
            return
        case let tabs as NSTabView:
            // Every tab, including the hidden ones; the selected tab's view is among them.
            for item in tabs.tabViewItems {
                if let text = lookup(item.label) { item.label = text }
                if let tip = item.toolTip, let text = lookup(tip) { item.toolTip = text }
                if let tabView = item.view { walk(tabView) }
            }
            return
        case let field as NSTextField:
            if let placeholder = field.placeholderString, let text = lookup(placeholder) {
                field.placeholderString = text
            }
            if !field.isEditable, let text = lookup(field.stringValue) {
                setText(text, of: field)
            }
        case let popUp as NSPopUpButton:
            if !popUp.pullsDown { popUp.synchronizeTitleAndSelectedItem() }
        case let button as NSButton:
            if let text = lookup(button.title) { button.title = text }
            if let text = lookup(button.alternateTitle) { button.alternateTitle = text }
        case let segmented as NSSegmentedControl:
            for segment in 0..<segmented.segmentCount {
                if let label = segmented.label(forSegment: segment), let text = lookup(label) {
                    segmented.setLabel(text, forSegment: segment)
                }
                if let tip = segmented.toolTip(forSegment: segment), let text = lookup(tip) {
                    segmented.setToolTip(text, forSegment: segment)
                }
                if let menu = segmented.menu(forSegment: segment) { translate(menu) }
            }
        case let box as NSBox:
            if let text = lookup(box.title) { box.title = text }
        default:
            break
        }
        for subview in view.subviews {
            walk(subview)
        }
    }

    /// A plain label takes the new text as a string, keeping its font and colours; a label with
    /// styled runs keeps the attributes of its first run.
    private func setText(_ text: String, of field: NSTextField) {
        let attributed = field.attributedStringValue
        var runs = 0
        attributed.enumerateAttributes(in: NSRange(location: 0, length: attributed.length)) { _, _, _ in runs += 1 }
        if runs > 1 || field.allowsEditingTextAttributes {
            field.attributedStringValue = retitled(attributed, text)
        } else {
            field.stringValue = text
        }
    }

    private func retitled(_ attributed: NSAttributedString, _ text: String) -> NSAttributedString {
        guard attributed.length > 0 else { return NSAttributedString(string: text) }
        return NSAttributedString(string: text, attributes: attributed.attributes(at: 0, effectiveRange: nil))
    }

    // MARK: Tables

    private func lookup(_ text: String) -> String? {
        guard !text.isEmpty else { return nil }
        for map in order {
            if let translation = map[text] { return translation }
        }
        return nil
    }

    /// Searches the tables named in `first`, then the others by name, then those in `last`.
    private func use(_ language: String, first: [String], last: [String] = []) {
        let byTable = maps(to: language)
        let middle = byTable.keys.filter { !first.contains($0) && !last.contains($0) }.sorted()
        order = (first + middle + last).compactMap { byTable[$0] }
    }

    /// For every key, the text of each other language mapped to the text of `language`. Keys are
    /// visited in order, so a text shared by two keys always takes the same translation.
    private func maps(to language: String) -> [String: [String: String]] {
        if let cached = maps[language] { return cached }
        let sources = LanguageSwitch.shared.available.filter { $0 != language }
        var result: [String: [String: String]] = [:]
        for table in tables {
            var map: [String: String] = [:]
            for key in table.keys.sorted() {
                guard let new = table.text(language, key), !new.isEmpty else { continue }
                for source in sources {
                    guard let old = table.text(source, key), !old.isEmpty, old != new, map[old] == nil else { continue }
                    map[old] = new
                }
            }
            result[table.name] = map
        }
        maps[language] = result
        return result
    }

    /// The compiled tables of every language (.lproj) and the exported nib texts (BaseStrings),
    /// read from disk: the bundle's own lookups may be routed to another language.
    private func loadTables() -> [Table] {
        guard let resources = Bundle.main.resourceURL else { return [] }
        var byName: [String: Table] = [:]
        func stringsFiles(in folder: String) -> [URL] {
            let url = resources.appendingPathComponent(folder)
            let files = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
            return files.filter { $0.pathExtension == "strings" && $0.deletingPathExtension().lastPathComponent != "InfoPlist" }
        }
        // Compiled tables are property lists; ibtool exports text tables in UTF-16.
        func read(_ url: URL) -> [String: String] {
            var table = NSDictionary(contentsOf: url) as? [AnyHashable: Any]
            if table == nil, let data = try? Data(contentsOf: url),
               let text = String(data: data, encoding: .utf16) ?? String(data: data, encoding: .utf8) {
                table = (text as NSString).propertyListFromStringsFileFormat()
            }
            var result: [String: String] = [:]
            for (key, value) in table ?? [:] {
                if let key = key as? String, let value = value as? String { result[key] = value }
            }
            return result
        }
        for language in LanguageSwitch.shared.available {
            for url in stringsFiles(in: "\(language).lproj") {
                let name = url.deletingPathExtension().lastPathComponent
                byName[name, default: Table(name: name)].texts[language] = read(url)
            }
        }
        for url in stringsFiles(in: "BaseStrings") {
            let name = url.deletingPathExtension().lastPathComponent
            byName[name, default: Table(name: name)].base = read(url)
        }
        // A nib table missing from the build phase has no English texts: an empty base keeps its
        // object IDs ("1UK-8n-QPP.title") from passing for texts.
        for (name, table) in byName where table.base == nil && table.keys.contains(where: Self.isNibKey) {
            byName[name]?.base = [:]
        }
        return Array(byName.values)
    }

    /// Keys of storyboard and xib tables start with an object ID such as "1UK-8n-QPP".
    private static func isNibKey(_ key: String) -> Bool {
        guard let id = key.split(separator: ".", maxSplits: 1).first, key.contains(".") else { return false }
        let parts = id.split(separator: "-", omittingEmptySubsequences: false)
        return parts.map(\.count) == [3, 2, 3] && parts.allSatisfy { $0.allSatisfy { $0.isLetter || $0.isNumber } }
    }
}
