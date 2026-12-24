//
//  ArrowShortcuts.swift
//  Nami
//
//  Command and an arrow. In the thumbnails: up a level, open, back, forward, as in the Finder.
//  In the large view: up or back for the first item of the folder, down or forward for the last.
//  The History menu shows two of them (HistoryMenuDelegate.swift) and leaves them to this file.
//

import Cocoa

extension ViewController {

    /// Runs the command of `key` pressed with Command alone; false when it is not an arrow.
    func handleCommandArrow(_ key: NSEvent.SpecialKey) -> Bool {
        guard [.upArrow, .downArrow, .leftArrow, .rightArrow].contains(key) else { return false }
        // In right-to-left languages back points to the right
        let isRTL = view.userInterfaceLayoutDirection == .rightToLeft
        let back: NSEvent.SpecialKey = isRTL ? .rightArrow : .leftArrow

        if publicVar.isInLargeView {
            locateLargeImage(direction: key == .upArrow || key == back ? -2 : 2)
            return true
        }
        switch key {
        case .upArrow:
            switchDirByDirection(direction: .up, stackDeep: 0)
        case .downArrow:
            openSelectedItem()
        case back:
            handleHistoryBack()
        default:
            handleHistoryForward()
        }
        return true
    }

    /// Opens the first selected item of the grid, scrolling to it when it is out of sight: an
    /// item that is not on screen has no view to open.
    private func openSelectedItem() {
        guard !publicVar.isOutlineViewFirstResponder, let indexPath = collectionView.selectionIndexPaths.min() else { return }
        if collectionView.item(at: indexPath) == nil {
            collectionView.scrollToItems(at: [indexPath], scrollPosition: .nearestHorizontalEdge)
            collectionView.layoutSubtreeIfNeeded()
        }
        openLargeImage(indexPath)
    }
}
