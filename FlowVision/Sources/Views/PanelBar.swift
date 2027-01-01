//
//  PanelBar.swift
//  Nami
//
//  The bar at the bottom of a window over its thumbnails: the facts of the item selected, or how many
//  are selected and what they weigh, or the same of the whole folder; its slider is the size of the
//  thumbnails. Under a split view it is about the pane in use, and its two sides are empty while that
//  one shows an image, which has a bar of its own.
//

import Cocoa

final class PanelBar: FootBar {
    /// The sizes of the slider, as powers of two: a step of the knob is as much at its two ends.
    static let sizes: ClosedRange<Double> = 7...11

    private var isUpdateScheduled = false
    private var sizeTimer: Timer?
    private var wantedSize: Int?

    override init(frame: NSRect) {
        super.init(frame: frame)
        slider.minValue = Self.sizes.lowerBound
        slider.maxValue = Self.sizes.upperBound
        setSliderHelp(NSLocalizedString("Thumbnail size", comment: "Bar under the thumbnails: tooltip of the slider that makes them larger or smaller"))
        amountIcon.image = NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 12, weight: .regular))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    deinit { sizeTimer?.invalidate() }

    /// The pane in use, if it shows thumbnails.
    private var pane: ViewController? { controller?.mainViewController.flatMap { $0.publicVar.isInLargeView ? nil : $0 } }
    override var hasSlider: Bool { pane != nil }

    // MARK: What is selected

    /// A rubber-band selection changes many times per frame: one update per run loop turn is enough.
    func scheduleUpdate() {
        guard !isUpdateScheduled else { return }
        isUpdateScheduled = true
        DispatchQueue.main.async { [weak self] in
            self?.isUpdateScheduled = false
            self?.updateFacts()
        }
    }

    func updateFacts() {
        guard let pane else {
            updateTotal("", bytes: 0)
            return
        }
        if wantedSize == nil { slider.doubleValue = log2(Double(max(pane.publicVar.profile.thumbSize, 1))) }
        // The grid is being laid out again: the facts of what was selected stay until it is back
        if pane.isSelectionComingBack {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.scheduleUpdate() }
            return
        }

        let selection = pane.collectionView.selectionIndexPaths, fileDB = pane.fileDB
        var total = 0, bytes = 0, chosen: [FileModel] = [], position = ""
        func weigh(_ file: FileModel) { if !file.isDir { bytes += file.fileSize ?? 0 } }
        fileDB.lock()
        if let folder = fileDB.db[SortKeyDir(fileDB.curFolder)] {
            total = folder.files.count
            chosen = selection.compactMap { folder.files.elementSafe(atOffset: $0.item)?.1 }
            if chosen.isEmpty { for (_, file) in folder.files { weigh(file) } } else { chosen.forEach(weigh) }
            if chosen.count == 1 { position = ViewController.indexInfo(of: chosen[0], in: folder) }
        }
        fileDB.unlock()

        if chosen.count == 1 {
            update(file: chosen[0], size: chosen[0].originalSize, indexInfo: position, readsSize: true)
        } else if chosen.isEmpty {
            let text = total == 0 ? NSLocalizedString("No items", comment: "Bar under the thumbnails: the folder is empty")
                : total == 1 ? NSLocalizedString("1 item", comment: "Bar under the thumbnails: how many items the folder has")
                : String(format: NSLocalizedString("%@ items", comment: "Bar under the thumbnails: how many items the folder has"), Self.number(total))
            updateTotal(text, bytes: bytes)
        } else {
            let some = Self.number(chosen.count), all = Self.number(total), weight = bytes > 0 ? " · " + readableFileSize(bytes) : ""
            let whole = String(format: NSLocalizedString("%1$@ of %2$@ selected", comment: "Bar under the thumbnails: the items selected of all those of the folder; what they weigh together follows"), some, all)
            updateTotal("", bytes: bytes, selection: [whole + weight, some + "/" + all + weight])
        }
    }

    private static func number(_ value: Int) -> String {
        NumberFormatter.localizedString(from: NSNumber(value: value), number: .decimal)
    }

    // MARK: The size of the thumbnails

    /// The grid is laid out again a few times per second while the knob moves, and once it is released.
    override func slide(_ sender: NSSlider) {
        wantedSize = Int((pow(2, sender.doubleValue) / 16).rounded()) * 16
        if NSApp.currentEvent?.type == .leftMouseUp { return applySize() }
        guard sizeTimer == nil else { return }
        let timer = Timer(timeInterval: 0.08, repeats: false) { [weak self] _ in self?.applySize() }
        RunLoop.main.add(timer, forMode: .common)
        sizeTimer = timer
    }

    private func applySize() {
        sizeTimer?.invalidate()
        sizeTimer = nil
        defer { wantedSize = nil }
        guard let size = wantedSize, let pane, size != pane.publicVar.profile.thumbSize else { return }
        let columns = pane.publicVar.waterfallLayout.numberOfColumns
        pane.changeThumbSize(thumbSize: size, doNotRefresh: true)
        // The columns of a waterfall share the width: with as many as before nothing changes
        guard pane.publicVar.profile.layoutType != .waterfall || columns != pane.publicVar.waterfallLayout.numberOfColumns else { return }
        pane.keepSelectionForLayout()
        pane.refreshCollectionView(dryRun: true, needLoadThumbPriority: true)
    }
}

extension ViewController {
    /// The place of a file among the images, and the videos that Nami plays, of its folder: (3/11).
    static func indexInfo(of file: FileModel, in folder: DirModel) -> String {
        let hasVideos = globalVar.useInternalPlayer
        guard file.type == .image || (hasVideos && file.type == .video) else { return "" }
        return String(format: "(%d/%d)", (hasVideos ? file.idInImageAndVideo : file.idInImage) + 1, hasVideos ? folder.imageCount + folder.videoCount : folder.imageCount)
    }
}
