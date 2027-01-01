//
//  ReadyToOpen.swift
//  Nami
//
//  The image selected in the grid is made ready in the background, so that it opens at once.
//

import Cocoa

final class ReadyToOpen {
    /// Long enough to skip the images that the arrow keys only go through.
    private static let delay = 0.2

    private weak var viewController: ViewController?
    private var observation: NSKeyValueObservation?
    private var turn = 0
    private var prepared: (path: String, ver: Int)?

    init(viewController: ViewController) {
        self.viewController = viewController
        observation = viewController.largeImageView.observe(\.isHidden) { [weak self] _, _ in self?.schedule() }
    }

    /// The selection has changed: after a moment the image selected alone is made ready.
    func schedule(after delay: Double = ReadyToOpen.delay) {
        if viewController?.largeImageView.isHidden == false { prepared = nil }
        turn += 1
        let turn = turn
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.turn == turn else { return }
            prepare()
        }
    }

    private func prepare() {
        guard let viewController, viewController.largeImageView.isHidden, !ProcessInfo.processInfo.isLowPowerModeEnabled,
              viewController.collectionView.selectionIndexPaths.count == 1,
              let item = viewController.collectionView.selectionIndexPaths.first?.item else { return }
        // The thumbnails of the folder come first: an image opened in the meantime does not wait for them anyway
        let tasks = viewController.loadImageTaskPool
        tasks.lock.lock()
        let isLoading = tasks.getTaskNum() > 0
        tasks.lock.unlock()
        guard !isLoading else { schedule(after: 0.5); return }

        let fileDB = viewController.fileDB
        fileDB.lock()
        defer { fileDB.unlock() }
        guard let file = fileDB.db[SortKeyDir(fileDB.curFolder)]?.files.elementSafe(atOffset: item)?.1,
              file.type == .image, file.originalSize != nil, let url = URL(string: file.path),
              prepared.map({ $0 != (file.path, file.ver) }) ?? true,
              !VolumeManager.shared.isExternalVolume(url) else { return }
        prepared = (file.path, file.ver)
        PictureDecoder.shared.dropNeighbors()
        viewController.preloadLargeImageForFile(file: file, room: room(for: viewController))
        PictureDecoder.shared.forget(after: 30)
    }

    /// The room that the image is going to have: also that of the title bar, when it hides over the images, and of
    /// the path or the tabs at the bottom, that go into the status bar.
    private func room(for viewController: ViewController) -> NSRect {
        var room = viewController.largeImageView.bounds
        guard let window = viewController.view.window, let content = window.contentView,
              let controller = window.windowController as? WindowController, controller.showsPictures(opening: viewController) else { return room }
        if !window.styleMask.contains(.fullSizeContentView) { room.size.height += window.frame.height - content.frame.height }
        if let container = controller.paneContainer, !container.isSplit { room.size.height += container.panelBar?.frame.height ?? 0 }
        return room
    }
}
