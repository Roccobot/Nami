//
//  ArrowShortcuts.swift
//  Nami
//
//  Command and an arrow. In the thumbnails: up a level, open, back, forward, as in the Finder.
//  In the large view: up or back for the first item of the folder, down or forward for the last.
//  The History menu shows two of them (HistoryMenuDelegate.swift) and leaves them to this file.
//
//  The arrows alone on a video that is playing: ten seconds back and forward, and the volume. With
//  the video still they do what they do on an image, and Shift gives them back to the video.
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

    /// Runs the command that `key` has on a video; false when the key is not one of the arrows, or
    /// when it has to go to the next or to the previous file.
    func handleVideoArrow(_ key: NSEvent.SpecialKey, isForced: Bool) -> Bool {
        guard publicVar.isInLargeView, largeImageView.file.type == .video, isForced || largeImageView.isVideoPlaying else { return false }
        // In right-to-left languages forward points to the left
        let forward: NSEvent.SpecialKey = view.userInterfaceLayoutDirection == .rightToLeft ? .leftArrow : .rightArrow
        switch key {
        case .leftArrow, .rightArrow:
            largeImageView.seekVideo(direction: key == forward ? 1 : -1)
        case .upArrow:
            largeImageView.increaseVolume()
        case .downArrow:
            largeImageView.decreaseVolume()
        default:
            return false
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
