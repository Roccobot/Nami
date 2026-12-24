//
//  LargeSVG.swift
//  Nami
//
//  Vector files between the grid and the large view: what is drawn ahead, and the thumbnails
//  that come late.
//

import Cocoa

extension ViewController {

    /// Draws a vector file near the current one before it is opened.
    func preloadSVG(_ url: URL) {
        // The caller holds the lock of the file list, and has not changed the current file yet
        DispatchQueue.main.async { [weak self] in
            guard let self, self.largeImageView.file.path != url.absoluteString else { return }
            let scale = self.view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1
            let bounds = self.largeImageView.bounds
            SVGRenderer.preload(url, within: CGSize(width: bounds.width * scale, height: bounds.height * scale))
        }
    }

    /// Puts a thumbnail that was not ready in time in place of its draft, or of the file icon.
    @objc func svgThumbnailDidRender(_ notification: Notification) {
        guard let url = notification.object as? URL,
              let image = notification.userInfo?[SVGRenderer.imageKey] as? NSImage else { return }
        fileDB.lock()
        defer { fileDB.unlock() }
        guard let file = fileDB.db[SortKeyDir(fileDB.curFolder)]?.files.first(where: { $0.1.path == url.absoluteString })?.1,
              file.image is SVGDraftImage || (file.getThumbFailed && !(image is SVGDraftImage)) else { return }
        file.image = image
        file.getThumbFailed = false
        if let item = collectionView.item(at: IndexPath(item: file.id, section: 0)) as? CustomCollectionViewItem {
            item.configureWithImage(file, playAnimation: true)
        }
    }
}
