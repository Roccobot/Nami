//
//  TransparencyBoards.swift
//  Nami
//
//  Where the checkerboard of TransparencyChecker.swift goes: over the whole large view while it shows
//  an image that lets something through, behind the thumbnails of the files that do, and behind the
//  picture of the converter. In the large view it lies on the background, faint in a window and
//  stronger in full screen, with a thin dashed line along each edge of the image. The name of the
//  artboard of a vector file is above its top left corner (ArtboardName.swift).
//

import Cocoa
import NamiConvertUI

extension NSAppearance {
    var isDark: Bool { bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
}

// MARK: - Large view

extension LargeImageView {

    /// How much of the board shows on the frosted glass, on a solid color and in full screen, when
    /// the tiles of the theme set the drawing off.
    static let boardOnGlass = 0.5
    static let boardOnColor = 0.6
    static let boardInFullScreen = 0.75

    /// Puts the ground right below the image view and keeps it in step with it. An opaque image
    /// only costs a look at its representations when it is set.
    func installTransparencyBoard() {
        transparencyGround.frame = bounds
        transparencyGround.autoresizingMask = [.width, .height]
        addSubview(transparencyGround, positioned: .below, relativeTo: imageView)
        addSubview(artboardNameView, positioned: .above, relativeTo: transparencyGround)
        imageView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(placeTransparencyBoard), name: NSView.frameDidChangeNotification, object: imageView)
        imageView.onContentChange = { [weak self] in
            self?.refreshTransparencyBoard()
            self?.refreshNavigator()
            self?.refreshPixels()
            self?.refreshArtboardPicker()
        }
    }

    /// Decides whether there is a board, with which tiles and how strong. An image that is still
    /// being read keeps what is on show when it is the same file, and has no board otherwise.
    func refreshTransparencyBoard() {
        artboardNameView.name = imageView.isHidden ? nil : imageView.artboardName
        if let facts = factsOnShow() {
            shownFacts = (file.path, facts)
        } else if shownFacts?.path != file.path {
            shownFacts = nil
        }
        transparencyGround.show(shownFacts?.facts, on: transparencySurface)
        placeTransparencyBoard()
    }

    private var transparencySurface: TransparencySurface {
        let isDark = effectiveAppearance.isDark, isFullScreen = window?.styleMask.contains(.fullScreen) ?? false
        guard let gray = solidBgColor.flatMap({ NSColor(cgColor: $0)?.usingColorSpace(.sRGB)?.redComponent }) else {
            return .glass(isDark: isDark, opacity: isFullScreen ? Self.boardInFullScreen : Self.boardOnGlass)
        }
        return TransparencySurface(isDark: isDark, level: Double(gray) * 255, opacity: isFullScreen ? Self.boardInFullScreen : Self.boardOnColor)
    }

    /// What the image on show lets through; nil while its pixels are being read in the background.
    /// The thumbnail tells at once for nearly every file; what it can't see, such as a hole of a few
    /// pixels, is looked for in the image itself.
    private func factsOnShow() -> TransparencyFacts? {
        guard !imageView.isHidden else { return .opaque }
        let thumbnail = file.getThumbFailed ? nil : file.image?.transparencyFacts
        if imageView.isShowingSVG { return vectorFacts(thumbnail: artboard == 0 ? thumbnail : nil) }
        guard let image = imageView.image, TransparencyFacts.mayHaveTransparency(image) else { return .opaque }
        if let thumbnail, thumbnail.isTransparent { return thumbnail }
        // The answer is with the image: reading it here for the first time would take the main thread
        if image.hasTransparentPixel != nil || (thumbnail == nil && image.transparencyFacts.isTransparent) { return image.transparencyFacts }
        image.readTransparentPixel { [weak self, weak image] in
            guard let self, let image, self.imageView.image === image else { return }
            self.refreshTransparencyBoard()
        }
        return nil
    }

    /// The same for a vector drawing, which has no pixels of its own: those of the whole drawing,
    /// once it is made. Until then a drawing counts as transparent unless its thumbnail is opaque.
    private func vectorFacts(thumbnail: TransparencyFacts?) -> TransparencyFacts? {
        guard let drawing = imageView.vectorDrawing else { return thumbnail?.isTransparent == false ? nil : thumbnail ?? .unread }
        if let facts = drawing.facts { return facts }
        drawing.read { [weak self, weak drawing] in
            guard let self, let drawing, self.imageView.vectorDrawing === drawing else { return }
            self.refreshTransparencyBoard()
        }
        return thumbnail?.isTransparent == false ? nil : thumbnail ?? .unread
    }

    /// The ground follows the image, and so does the name of the artboard.
    @objc func placeTransparencyBoard() {
        let frame = imageView.getIntFrame()
        transparencyGround.place(image: frame)
        placeArtboardName(above: imageView.isHidden ? nil : frame)
    }

    /// The name keeps clear of the rating. A title bar that hides by itself comes over it and goes away.
    private func placeArtboardName(above artboard: CGRect?) {
        guard artboardNameView.name != nil else { return artboardNameView.place(above: nil, in: .zero) }
        let rating = ratingStarsView.map { $0.isHidden ? [] : [$0.frame] } ?? []
        artboardNameView.place(above: artboard, in: bounds, taken: rating)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        // AppKit also calls this while the view is still being read from the storyboard
        if imageView != nil { refreshTransparencyBoard() }
    }
}

/// The whole drawing of a vector file, read once for what it lets through: its pixels are kept only
/// until then.
final class VectorDrawing {
    private(set) var facts: TransparencyFacts?
    private var bitmap: SVGBitmap?
    private var waiting: [() -> Void] = []

    private static let known: NSCache<NSString, VectorDrawing> = {
        let cache = NSCache<NSString, VectorDrawing>()
        cache.countLimit = 256
        return cache
    }()

    /// The drawing of the file on show in `canvas`; nil until there is one.
    static func of(_ canvas: SVGCanvasView) -> VectorDrawing? {
        guard let key = canvas.documentKey.map({ $0 as NSString }) else { return nil }
        if let drawing = known.object(forKey: key) { return drawing }
        guard let bitmap = canvas.base else { return nil }
        let drawing = VectorDrawing(bitmap)
        known.setObject(drawing, forKey: key)
        return drawing
    }

    private init(_ bitmap: SVGBitmap) { self.bitmap = bitmap }

    /// Reads the pixels away from the main thread, and answers on it.
    func read(_ done: @escaping () -> Void) {
        waiting.append(done)
        guard waiting.count == 1, let bitmap else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            var facts = TransparencyFacts.opaque
            if let pixels = bitmap.makeImage(), TransparencyFacts.hasTransparentPixel(pixels, margin: 1) {
                facts = .read(NSImage(cgImage: pixels, size: .zero), isTransparent: true)
            }
            DispatchQueue.main.async {
                self.facts = facts
                self.bitmap = nil
                let waiting = self.waiting
                self.waiting = []
                waiting.forEach { $0() }
            }
        }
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
        // The theme as the rest of the item reads it, also before the item is in a window
        board.tiles = facts.tiles(isDark: NSApp.effectiveAppearance.isDark)
        board.cornerRadius = imageViewObj.layer?.cornerRadius ?? 0
        board.place(imageViewObj.getIntFrame())
        board.isHidden = false
        imageViewObj.layer?.backgroundColor = NSColor.clear.cgColor
    }
}

// MARK: - Converter

/// The ground of the preview of the converter, the same as that of the large view.
final class ConverterGround: TransparencyGroundView, PreviewGround {
    private var image: CGImage?
    private var facts: TransparencyFacts?

    func show(_ image: CGImage?, in frame: CGRect) {
        if image !== self.image {
            self.image = image
            facts = nil
            if let image {
                // The preview is small: its pixels are read at once
                facts = TransparencyFacts.hasTransparentPixel(image) ? .read(NSImage(cgImage: image, size: .zero), isTransparent: true) : .opaque
            }
            refresh()
        }
        place(image: image == nil ? .zero : frame)
    }

    private func refresh() {
        show(facts, on: .glass(isDark: effectiveAppearance.isDark, opacity: LargeImageView.boardOnGlass))
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }
}
