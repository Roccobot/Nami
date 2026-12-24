//
//  KeepSelection.swift
//  Nami
//
//  The selection survives a refresh of the folder on screen. A refresh deselects everything and
//  lists the folder again; the paths to select afterwards go through filesForLocateAfterChange,
//  as for pasted files, and selectItemsNewChanged (FileSystem.swift) selects them. After a rename
//  they are the new paths, so the renamed items stay selected and visible wherever the sort order
//  puts them; when the folder changes on its own they are the ones selected at that moment.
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
    var references: [String: NSURL] = [:]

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
    }

    /// Remembers the items handed to an app that renames them, to find them again afterwards.
    func followRenamesFromOutside(_ urls: [URL]) {
        publicVar.keptSelection.references = [:]
        for url in urls {
            // Through the selector: the Swift method answers a plain path URL
            let reference = (url as NSURL).perform(#selector(NSURL.fileReferenceURL))?.takeUnretainedValue() as? NSURL
            publicVar.keptSelection.references[Self.selectionKey(url.absoluteString)] = reference
        }
    }

    private func afterRenamesFromOutside(_ url: URL) -> URL {
        let key = Self.selectionKey(url.absoluteString)
        guard let reference = publicVar.keptSelection.references[key], let current = reference.filePathURL else { return url }
        let sibling = url.deletingLastPathComponent().appendingPathComponent(current.lastPathComponent)
        return SafeFiles.asListed(SafeFiles.exists(sibling) ? sibling : current)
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
        if isKeepingSelection && !publicVar.keptSelection.references.isEmpty {
            let before = publicVar.keptSelection.paths.compactMap { URL(string: $0) }
            let after = before.map(afterRenamesFromOutside)
            var references: [String: NSURL] = [:]
            for (old, new) in zip(before, after) {
                references[Self.selectionKey(new.absoluteString)] = publicVar.keptSelection.references[Self.selectionKey(old.absoluteString)]
            }
            publicVar.keptSelection.references = references
            publicVar.keptSelection.paths = after.map(\.absoluteString)
            publicVar.filesForLocateAfterChange = publicVar.keptSelection.paths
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
