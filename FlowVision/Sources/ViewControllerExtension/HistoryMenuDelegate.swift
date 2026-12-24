//
//  HistoryMenuDelegate.swift
//  Nami
//
//  The History menu shows Command and an arrow beside Go Back and Go Forward, but the keys are
//  read by the pane in front (ArrowShortcuts.swift). AppKit would match them in the menu too,
//  and take them away from a text being edited, where they move the insertion point: so the
//  items have their keys only while the menu is open.
//

import Cocoa

final class HistoryMenuDelegate: NSObject, NSMenuDelegate {
    /// The keys the items show; AppKit swaps them in right-to-left languages.
    static let backKey = String(UnicodeScalar(UInt16(NSLeftArrowFunctionKey))!)
    static let forwardKey = String(UnicodeScalar(UInt16(NSRightArrowFunctionKey))!)

    /// Who fills the menu.
    private weak var owner: NSMenuDelegate?

    init(owner: NSMenuDelegate) { self.owner = owner }

    func menuNeedsUpdate(_ menu: NSMenu) { owner?.menuNeedsUpdate?(menu) }

    func menuDidClose(_ menu: NSMenu) {
        let items = menu.items
        // After the menu has finished closing. Opened again, the menu has new items.
        DispatchQueue.main.async { items.forEach { $0.keyEquivalent = "" } }
    }

    /// Keeps AppKit from filling the menu to look for a key.
    func menuHasKeyEquivalent(_ menu: NSMenu, for event: NSEvent, target: AutoreleasingUnsafeMutablePointer<AnyObject?>,
                              action: UnsafeMutablePointer<Selector?>) -> Bool { false }
}
