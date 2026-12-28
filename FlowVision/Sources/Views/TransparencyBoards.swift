//
//  TransparencyBoards.swift
//  Nami
//
//  Where the checkerboard of TransparencyChecker.swift goes: behind the large image and behind the
//  thumbnails of the files with transparent pixels, with the same tiles in both places. A vector
//  file has more: the board is full on its artboard, goes on faintly over the rest of the view, and
//  a dashed outline marks the artboard.
//

import Cocoa

// MARK: - Large view

extension LargeImageView {

    /// How much of the board is left outside the artboard of a vector file.
    static let surroundOpacity: CGFloat = 0.3

    /// Puts the boards right below the image view and keeps them in step with it. An opaque image
    /// only costs a look at its representations when it is set.
    func installTransparencyBoard() {
        transparencySurround.autoresizingMask = [.width, .height]
        artboardOutline.autoresizingMask = [.width, .height]
        addSubview(transparencySurround, positioned: .below, relativeTo: imageView)
        addSubview(transparencyBoard, positioned: .above, relativeTo: transparencySurround)
        addSubview(artboardOutline, positioned: .above, relativeTo: transparencyBoard)
        imageView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(placeTransparencyBoard), name: NSView.frameDidChangeNotification, object: imageView)
        imageView.onContentChange = { [weak self] in self?.refreshTransparencyBoard() }
    }

    /// Decides whether there is a board and with which tiles: the ones the thumbnail of the file
    /// has in the grid, light as a rule and dark under a light drawing.
    func refreshTransparencyBoard() {
        let isVector = !imageView.isHidden && imageView.isShowingSVG
        let image = imageView.isHidden || isVector ? nil : imageView.image
        transparencyBoard.isWanted = isVector || image.map(TransparencyFacts.mayHaveTransparency) ?? false
        if transparencyBoard.isWanted {
            // Read with the thumbnail, on its thread; a file opened before its thumbnail is read here
            let known = file.getThumbFailed ? nil : file.image?.transparencyFacts
            let tiles = (known ?? image?.transparencyFacts)?.tiles ?? .light
            transparencyBoard.tiles = tiles
            transparencySurround.tiles = tiles
            artboardOutline.tiles = tiles
        }
        placeTransparencyBoard()
    }

    /// The visible part of the image, with the tiles anchored to the view: they stay still and
    /// keep their size while the image moves and zooms over them. Around a vector file the faint
    /// board fills the view with the same tiles, and the outline follows the artboard.
    @objc func placeTransparencyBoard() {
        let frame = imageView.getIntFrame()
        let isVector = transparencyBoard.isWanted && imageView.isShowingSVG && frame.width > 0 && frame.height > 0
        if isVector { transparencySurround.place(bounds, anchor: nil) }
        transparencySurround.isHidden = !isVector
        if artboardOutline.frame != bounds { artboardOutline.frame = bounds }
        artboardOutline.show(isVector ? frame : nil)

        let area = transparencyBoard.isWanted ? frame.intersection(bounds) : .zero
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
