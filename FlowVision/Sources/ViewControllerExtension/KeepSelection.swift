//
//  KeepSelection.swift
//  Nami
//
//  The selection survives a refresh of the folder on screen. A refresh deselects everything and
//  lists the folder again; the paths to select afterwards go through filesForLocateAfterChange,
//  as for pasted files, and selectItemsNewChanged (FileSystem.swift) selects them. After a rename
//  they are the new paths, so the renamed items stay selected and visible wherever the sort order
//  puts them; when the folder changes on its own, or the thumbnails change size, they are the ones
//  selected at that moment.
//

import Cocoa

/// What the pane remembers between a rename, or a change in the folder, and the new listing.
struct KeptSelection {
    /// What was put in filesForLocateAfterChange as a selection to keep. Pasted or new files that
    /// take that place in the meantime are not one.
    var paths: [String] = []
    /// Whether the first of them is brought into view.
    var scrolls = true
    /// The new path of the renamed file while it is shown large.
    var largeImage = ""
    /// The items handed to Name Mangler: a file reference follows its file whatever its name.
    var references: [String: (url: URL, file: NSURL)] = [:]
    /// What the listing has selected again so far: any other selection is a choice made meanwhile.
    var reselected = Set<String>()

    /// A big folder or a slow disk can take a while to list; pasted files keep 2 seconds.
    static let seconds = 15.0
}

extension ViewController {

    /// Two spellings of the same path compare equal: Swift strings ignore the Unicode form once
    /// the percent encoding is gone.
    static func selectionKey(_ path: String) -> String {
        let decoded = path.removingPercentEncoding ?? path
        return decoded.hasSuffix("/") ? String(decoded.dropLast()) : decoded
    }

    /// The paths waiting in filesForLocateAfterChange are a selection to keep, not pasted files.
    var isKeepingSelection: Bool {
        !publicVar.keptSelection.paths.isEmpty && publicVar.keptSelection.paths == publicVar.filesForLocateAfterChange
    }

    private var secondsSinceLocateRequest: Double {
        Double(DispatchTime.now().uptimeNanoseconds - publicVar.filesForLocateAfterChangeTime.uptimeNanoseconds) / 1_000_000_000
    }

    /// True while a kept selection is about to come back: an arrow pressed now would start from
    /// the wrong place.
    var isSelectionComingBack: Bool {
        isKeepingSelection && secondsSinceLocateRequest < 2
    }

    /// Before the refresh that follows a rename: the selected items, with their new paths.
    func keepSelection(afterRenaming steps: [SafeFiles.RenameStep]) {
        var renamed: [String: URL] = [:]
        for step in steps { renamed[Self.selectionKey(step.from.absoluteString)] = SafeFiles.asListed(step.to) }
        SelectionBrowsing.renamed(steps.map { ($0.from, $0.to) }, in: self)

        var urls: [URL]
        if publicVar.isInLargeView {
            guard let shown = renamed[Self.selectionKey(largeImageView.file.path)] else { return }
            publicVar.keptSelection.largeImage = shown.absoluteString
            urls = [shown]
        } else {
            guard !collectionView.selectionIndexPaths.isEmpty else { return }
            urls = getSelectedURLs().map { renamed[Self.selectionKey($0.absoluteString)] ?? $0 }
        }
        keep(urls, scrolls: true)
    }

    private func keep(_ urls: [URL], scrolls: Bool) {
        publicVar.keptSelection.paths = urls.map(\.absoluteString)
        publicVar.filesForLocateAfterChange = publicVar.keptSelection.paths
        publicVar.filesForLocateAfterChangeTime = .now()
        publicVar.keptSelection.scrolls = scrolls
        publicVar.keptSelection.reselected = []
    }

    /// Remembers the items handed to an app that renames them, to find them again afterwards.
    func followRenamesFromOutside(_ urls: [URL]) {
        publicVar.keptSelection.references = [:]
        for url in urls {
            // Through the selector: the Swift method answers a plain path URL
            let reference = (url as NSURL).perform(#selector(NSURL.fileReferenceURL))?.takeUnretainedValue() as? NSURL
            guard let reference = reference else { continue }
            publicVar.keptSelection.references[Self.selectionKey(url.absoluteString)] = (url, reference)
        }
    }

    private func afterRenamesFromOutside(_ url: URL) -> URL {
        let key = Self.selectionKey(url.absoluteString)
        guard let current = publicVar.keptSelection.references[key]?.file.filePathURL else { return url }
        let sibling = url.deletingLastPathComponent().appendingPathComponent(current.lastPathComponent)
        return SafeFiles.asListed(SafeFiles.exists(sibling) ? sibling : current)
    }

    /// Where the file shown large is in the list of `folder` just read again, and whether it is
    /// still as it was shown; nil when it is no longer there.
    func positionOfLargeImage(in folder: String) -> (offset: Int, isUnchanged: Bool)? {
        guard !largeImageView.isHidden else { return nil }
        let shown = largeImageView.file
        fileDB.lock()
        defer { fileDB.unlock() }
        guard fileDB.curFolder == folder,
              let found = fileDB.db[SortKeyDir(folder)]?.files.enumerated().first(where: { $0.element.1.path == shown.path }) else { return nil }
        // The listing makes a new model for a file saved again, and a refresh that reads the
        // thumbnails anew takes away the size
        return (found.offset, found.element.1 === shown && shown.originalSize != nil)
    }

    /// After a refresh that found the file shown large unchanged: it stays on screen as it is, with
    /// its zoom, its rotation and its mirroring, and a video goes on playing. Only its place in the
    /// list, its tags and the files around it may be new.
    func keepLargeImage() {
        if !globalVar.portableMode { preloadLargeImage() }
        largeImageView.refreshFinderTagDots()
        largeImageView.refreshRatingStars()
        setWindowTitleOfLargeImage(file: largeImageView.file)
        collectionView.deselectAll(nil)
        guard currLargeImagePos < collectionView.numberOfItems(inSection: 0) else { return }
        let place: Set<IndexPath> = [IndexPath(item: currLargeImagePos, section: 0)]
        collectionView.selectItems(at: place, scrollPosition: [])
        collectionView.delegate?.collectionView?(collectionView, didSelectItemsAt: place)
    }

    /// Before the same items are laid out again, at another size or in another kind of grid. The order
    /// of the items must still be the one on screen: the selection is made of places in it.
    func keepSelectionForLayout() {
        guard !publicVar.isInLargeView else { return }
        let urls = getSelectedURLs(), selected = Set(urls.map { Self.selectionKey($0.absoluteString) })
        // The knob of the slider moves faster than the grid: what is coming back goes on coming back
        if isSelectionComingBack && (selected.isEmpty || selected == publicVar.keptSelection.reselected) {
            publicVar.filesForLocateAfterChangeTime = .now()
            publicVar.keptSelection.reselected = []
            return
        }
        // Pasted files have the precedence
        guard !urls.isEmpty, publicVar.filesForLocateAfterChange.isEmpty || isKeepingSelection || secondsSinceLocateRequest >= 2 else { return }
        // The first one leads the view, if it was in it
        let isInView = collectionView.selectionIndexPaths.min().flatMap { collectionView.layoutAttributesForItem(at: $0)?.frame.intersects(collectionView.visibleRect) } ?? false
        keep(urls, scrolls: isInView)
    }

    /// The refresh of scheduledRefresh, for a change in the folder made by Nami or by others.
    func refreshKeepingSelection() {
        let isWaiting = !publicVar.filesForLocateAfterChange.isEmpty
            && secondsSinceLocateRequest < (isKeepingSelection ? KeptSelection.seconds : 2)
        if !publicVar.isInLargeView && !isWaiting && !collectionView.selectionIndexPaths.isEmpty {
            // Out of sight before, the selection stays out of sight
            let visible = collectionView.visibleRect
            let isInView = collectionView.selectionIndexPaths.contains {
                collectionView.layoutAttributesForItem(at: $0)?.frame.intersects(visible) ?? false
            }
            keep(getSelectedURLs(), scrolls: isInView)
        }
        if !publicVar.keptSelection.references.isEmpty {
            let known = publicVar.keptSelection.references.values.map { (from: $0.url, to: afterRenamesFromOutside($0.url), file: $0.file) }
            if isKeepingSelection {
                publicVar.keptSelection.paths = publicVar.keptSelection.paths.map { path in
                    URL(string: path).map { afterRenamesFromOutside($0).absoluteString } ?? path
                }
                publicVar.filesForLocateAfterChange = publicVar.keptSelection.paths
            }
            // A pane limited to the files opened together finds them by name
            SelectionBrowsing.renamed(known.filter { $0.from != $0.to }.map { ($0.from, $0.to) }, in: self)
            publicVar.keptSelection.references = [:]
            for item in known { publicVar.keptSelection.references[Self.selectionKey(item.to.absoluteString)] = (item.to, item.file) }
        }

        // The renamed file shown large stays on screen: the listing looks for it by path, as for a
        // file opened from the Finder, instead of showing whatever took its position
        let renamedImage = publicVar.keptSelection.largeImage
        publicVar.keptSelection.largeImage = ""
        let follows = publicVar.isInLargeView && !renamedImage.isEmpty && publicVar.openFromFinderPath.isEmpty
        let rotate = largeImageView.file.rotate
        if follows { publicVar.openFromFinderPath = renamedImage }
        refreshAll(needStopAutoScroll: false, needLoadThumbPriority: true)
        guard follows else { return }
        if publicVar.openFromFinderPath.isEmpty {
            largeImageView.file.rotate = rotate
            largeImageView.refreshFinderTagDots()
            largeImageView.refreshRatingStars()
            if publicVar.isShowExif { largeImageView.refreshScandaglio() }
        } else {
            // No longer listed (an extension Nami doesn't show): the usual refresh
            publicVar.openFromFinderPath = ""
            refreshAll(needStopAutoScroll: false, needLoadThumbPriority: true)
        }
    }
}
