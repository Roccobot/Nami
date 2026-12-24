//
//  TransparencyBoards.swift
//  Nami
//
//  Where the checkerboard of TransparencyChecker.swift goes: behind the large image, over today's
//  translucent background, and behind the thumbnails of the files with transparent pixels.
//

import Cocoa

// MARK: - Large view

extension LargeImageView {

    /// Puts the board right below the image view and keeps it in step with it. An opaque image
    /// only costs a look at its representations when it is set.
    func installTransparencyBoard() {
        addSubview(transparencyBoard, positioned: .below, relativeTo: imageView)
        imageView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(placeTransparencyBoard), name: NSView.frameDidChangeNotification, object: imageView)
        imageView.onContentChange = { [weak self] in self?.refreshTransparencyBoard() }
    }

    /// Decides whether there is a board and with which tiles: those of AIV for the opposite
    /// theme, and the light ones on the black background, where the dark ones cannot be seen.
    func refreshTransparencyBoard() {
        let image = imageView.isHidden ? nil : imageView.image
        transparencyBoard.isWanted = image.map(TransparencyFacts.mayHaveTransparency) ?? false
        let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        transparencyBoard.tiles = isDark || isBlackBgShown ? .light : .dark
        placeTransparencyBoard()
    }

    /// The visible part of the image, with the tiles anchored to the view: they stay still and
    /// keep their size while the image moves and zooms over them.
    @objc func placeTransparencyBoard() {
        let area = transparencyBoard.isWanted ? imageView.getIntFrame().intersection(bounds) : .zero
        guard area.width > 0, area.height > 0 else {
            transparencyBoard.isHidden = true
            return
        }
        transparencyBoard.place(area, anchor: CGPoint(x: -area.minX, y: bounds.maxY - area.minY))
        transparencyBoard.isHidden = false
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        // AppKit also calls this while the view is still being read from the storyboard
        if imageView != nil { refreshTransparencyBoard() }
    }
}

// MARK: - Thumbnails

extension CustomCollectionViewItem {

    /// Shows the board in place of the plain background, only behind an image or a PDF with
    /// transparent pixels. Folders, videos and the icons of the other files keep the plain one.
    func updateTransparencyBoard() {
        let actualType = file.isAlias ? file.aliasActualType : file.type
        let actualExt = file.isAlias ? file.aliasActualExt : file.ext
        guard !file.isDir, !file.getThumbFailed, actualType == .image || actualExt == "pdf",
              let facts = file.image?.transparencyFacts, facts.isTransparent else {
            transparencyBoard?.isHidden = true
            return
        }
        let board = transparencyBoard ?? CheckerboardView(tileSide: 8, opacity: 1)
        if board.superview !== view {
            // Same way of following the item as the image view
            board.autoresizingMask = imageViewObj.autoresizingMask
            view.addSubview(board, positioned: .below, relativeTo: imageViewObj)
            transparencyBoard = board
        }
        board.tiles = facts.tiles
        board.cornerRadius = imageViewObj.layer?.cornerRadius ?? 0
        board.place(imageViewObj.getIntFrame(), anchor: nil)
        board.isHidden = false
        imageViewObj.layer?.backgroundColor = NSColor.clear.cgColor
    }
}
