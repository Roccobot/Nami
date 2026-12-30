//
//  TransparencyBoards.swift
//  Nami
//
//  Where the checkerboard of TransparencyChecker.swift goes: over the whole large view while it shows
//  an image with transparent pixels, and behind the thumbnails of the files that have some, with the
//  same tiles in both places. In the large view it takes the place of the background: faint over the
//  frosted glass, which already tells what is transparent, and almost full over a solid color. A
//  vector file has an artboard: the board is full on it and faint around it, and the name of the
//  artboard is above its top left corner (ArtboardName.swift).
//

import Cocoa

// MARK: - Large view

extension LargeImageView {

    /// How much of the board shows around the artboard of a vector file, and behind an image over
    /// the frosted glass.
    static let surroundOpacity: CGFloat = 0.3
    /// How much of it shows behind an image over a solid color.
    static let solidColorOpacity: CGFloat = 0.85

    /// Puts the boards right below the image view and keeps them in step with it. An opaque image
    /// only costs a look at its representations when it is set.
    func installTransparencyBoard() {
        transparencySurround.autoresizingMask = [.width, .height]
        artboardOutline.autoresizingMask = [.width, .height]
        addSubview(transparencySurround, positioned: .below, relativeTo: imageView)
        addSubview(transparencyBoard, positioned: .above, relativeTo: transparencySurround)
        addSubview(artboardOutline, positioned: .above, relativeTo: transparencyBoard)
        addSubview(artboardNameView, positioned: .above, relativeTo: artboardOutline)
        imageView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(placeTransparencyBoard), name: NSView.frameDidChangeNotification, object: imageView)
        imageView.onContentChange = { [weak self] in
            self?.refreshTransparencyBoard()
            self?.refreshNavigator()
            self?.refreshPixels()
        }
    }

    /// Decides whether there is a board and with which tiles: the ones the thumbnail of the file
    /// has in the grid, light as a rule and dark under a light drawing.
    func refreshTransparencyBoard() {
        let isVector = !imageView.isHidden && imageView.isShowingSVG
        let image = imageView.isHidden || isVector ? nil : imageView.image
        // Read with the thumbnail, on its thread; a file opened before its thumbnail is read here
        let known = file.getThumbFailed ? nil : file.image?.transparencyFacts
        transparencyBoard.isWanted = isVector
        transparencySurround.isWanted = isVector || image.map { isTransparent($0, thumbnail: known) } ?? false
        // An image not read yet keeps the tiles it has: reading it here would take the main thread
        let isReading = known?.isTransparent == false && image?.hasTransparentPixel == nil && !isVector
        if transparencySurround.isWanted && !isReading {
            let facts = known?.isTransparent == true || isVector ? known : image?.transparencyFacts
            let tiles = facts?.tiles ?? .light
            transparencyBoard.tiles = tiles
            transparencySurround.tiles = tiles
            artboardOutline.tiles = tiles
        }
        transparencySurround.alphaValue = isBlackBgShown && !isVector ? Self.solidColorOpacity : Self.surroundOpacity
        artboardNameView.name = isVector ? imageView.artboardName : nil
        placeTransparencyBoard()
    }

    /// Whether an image shows something through. The thumbnail tells at once for nearly every file;
    /// what it can't see, such as a hole of a few pixels, is looked for in the background, and until
    /// then the board stays as it is for the same file and is not there for another one.
    private func isTransparent(_ image: NSImage, thumbnail: TransparencyFacts?) -> Bool {
        guard TransparencyFacts.mayHaveTransparency(image) else { return false }
        if thumbnail?.isTransparent == true { return true }
        if let answer = image.hasTransparentPixel {
            transparentFile = answer ? file.path : nil
            return answer
        }
        if thumbnail == nil, image.transparencyFacts.isTransparent { return true }
        image.readTransparentPixel { [weak self, weak image] in
            guard let self, let image, self.imageView.image === image else { return }
            self.refreshTransparencyBoard()
        }
        return transparentFile == file.path
    }

    /// The board over the whole view, with the tiles anchored to it: they stay still and keep their
    /// size while the image moves and zooms over them. On the artboard of a vector file the full
    /// board has the same tiles; the outline and the name follow the artboard.
    @objc func placeTransparencyBoard() {
        let frame = imageView.getIntFrame()
        let hasBoard = transparencySurround.isWanted && frame.width > 0 && frame.height > 0
        if hasBoard { transparencySurround.place(bounds, anchor: nil) }
        transparencySurround.isHidden = !hasBoard

        let artboard = hasBoard && transparencyBoard.isWanted ? frame : nil
        if artboardOutline.frame != bounds { artboardOutline.frame = bounds }
        artboardOutline.show(artboard)
        placeArtboardName(above: artboard)

        let area = artboard?.intersection(bounds) ?? .zero
        guard area.width > 0, area.height > 0 else {
            transparencyBoard.isHidden = true
            return
        }
        transparencyBoard.place(area, anchor: CGPoint(x: -area.minX, y: bounds.maxY - area.minY))
        transparencyBoard.isHidden = false
    }

    /// The name keeps clear of the title bar, which covers the top of the view, and of the rating.
    private func placeArtboardName(above artboard: CGRect?) {
        guard artboardNameView.name != nil else { return artboardNameView.place(above: nil, in: .zero) }
        var room = bounds
        // A title bar that hides by itself comes over the image and goes away
        if !globalVar.autoHideToolbar { room.size.height -= (window?.windowController as? WindowController)?.titleBarOverlap(on: self) ?? 0 }
        let rating = ratingStarsView.map { $0.isHidden ? [] : [$0.frame] } ?? []
        artboardNameView.place(above: artboard, in: room, taken: rating)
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
