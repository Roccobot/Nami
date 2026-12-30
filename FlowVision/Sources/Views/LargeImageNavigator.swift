//
//  LargeImageNavigator.swift
//  Nami
//
//  The navigator (ImageNavigator.swift) in the large view: when it shows, what it shows and where
//  a click takes the image. It is there while the image is larger than the view, unless its option
//  is off.
//

import Cocoa

extension LargeImageView {

    func installNavigator() {
        navigator.toolTip = NSLocalizedString("Click or drag to move around the image. 'V' shows or hides the navigator.", comment: "Large view: tooltip of the navigator, the small copy of an image larger than the window")
        navigator.setAccessibilityElement(true)
        navigator.setAccessibilityRole(.image)
        navigator.setAccessibilityLabel(NSLocalizedString("Navigator", comment: "Large view: name of the navigator for VoiceOver"))
        navigator.onChoice = { [weak self] unit in
            guard let self else { return }
            self.imageView.frame.origin = NavigatorGeometry.origin(centering: unit, of: self.imageView.frame.size, in: self.bounds.size)
        }
        addSubview(navigator, positioned: .below, relativeTo: exifTextView)
        // The boards ask for these notifications (TransparencyBoards.swift)
        NotificationCenter.default.addObserver(self, selector: #selector(refreshNavigator), name: NSView.frameDidChangeNotification, object: imageView)
        NotificationCenter.default.addObserver(self, selector: #selector(refreshNavigator), name: ViewerOptions.changed, object: nil)
    }

    /// Shows, moves or hides the navigator, after anything that can change it.
    @objc func refreshNavigator() {
        defer { placeZoomNote() }
        let image = imageView.frame
        guard ViewerOptions.showsNavigator, canZoom, file.type == .video || !imageView.isHidden, !isInEditMode,
              LargeImagePan.overflows(image: image.size, view: bounds.size),
              let picture = NavigatorGeometry.picture(for: image.size, in: bounds.size) else {
            navigator.isHidden = true
            return
        }
        refreshNavigatorImage()
        navigator.board.isHidden = !transparencySurround.isWanted
        navigator.board.tiles = transparencySurround.tiles
        navigator.place(NavigatorGeometry.box(for: picture, in: bounds.size, below: coveredByTitleBar, besides: placesTaken),
                        showing: NavigatorGeometry.partShown(of: image, in: bounds.size, on: picture))
        navigator.isHidden = false
    }

    /// A title bar that hides by itself comes over the navigator and goes away.
    private var coveredByTitleBar: CGFloat {
        globalVar.autoHideToolbar ? 0 : (window?.windowController as? WindowController)?.titleBarOverlap(on: self) ?? 0
    }

    /// The information overlay, when it is tall enough to reach the corner, and the button that
    /// closes a pane.
    private var placesTaken: [CGRect] {
        var places: [CGRect] = []
        if let host = scandaglioPanel?.host, !host.isHidden { places.append(host.frame) }
        if let button = getViewController(self)?.paneContainer?.closeButtonFrame(over: self) { places.append(button) }
        return places
    }

    /// The zoom percentage that shows for a moment has the same corner: it goes under the navigator.
    func placeZoomNote() {
        let top = navigator.isHidden ? 15 + ((window?.windowController as? WindowController)?.titleBarOverlap(on: self) ?? 0)
                                     : bounds.height - navigator.frame.minY + 8
        if ratioViewTop.constant != top { ratioViewTop.constant = top }
    }

    // MARK: The small image

    /// The thumbnail of the file, which is ready, and in its place a sharper copy when it is too
    /// small for the screen. A vector file is drawn at the size of the navigator.
    private func refreshNavigatorImage() {
        let key = "\(file.path)#\(file.ver)#\(file.rotate)#\(imageView.isMirroredH)"
        if imageView.isShowingSVG {
            // The drawing may be ready after the file opens
            guard navigatorImageKey != key || navigator.image == nil else { return }
            navigatorImageKey = key
            let drawing = imageView.image
            navigator.image = NavigatorGeometry.picture(for: imageView.frame.size, in: CGSize(width: 1000, height: 1000)).map { size in
                NSImage(size: size, flipped: false) { drawing?.draw(in: $0); return true }
            }
            return
        }
        guard navigatorImageKey != key else { return }
        navigatorImageKey = key

        let rotate = file.rotate, isMirrored = imageView.isMirroredH
        func turned(_ image: NSImage) -> NSImage { isMirrored ? image.flippedHorizontally() : image }
        let thumbnail = file.getThumbFailed ? nil : file.image
        navigator.image = thumbnail.map { turned($0.rotated(by: CGFloat(-90 * rotate))) }

        let wanted = NavigatorGeometry.longSide * (window?.backingScaleFactor ?? 2)
        let pixels = thumbnail?.representations.map { max($0.pixelsWide, $0.pixelsHigh) }.max() ?? 0
        guard file.type == .image, CGFloat(pixels) < wanted * 0.8, let url = URL(string: file.path), url.isFileURL, let full = file.originalSize,
              full.width > 0, full.height > 0, max(full.width, full.height) > CGFloat(pixels) else { return }
        // Twice as many pixels as points, whatever the screen (getResizedImage)
        let ratio = min(NavigatorGeometry.longSide / max(full.width, full.height), 1)
        let size = NSSize(width: max((full.width * ratio).rounded(), 1), height: max((full.height * ratio).rounded(), 1))
        let isRawFromThumbnail = getViewController(self)?.publicVar.isRawUseEmbeddedThumb ?? false
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let sharp = getResizedImage(url: url, size: rotate % 2 == 1 ? NSSize(width: size.height, height: size.width) : size,
                                        rotate: rotate, isRawUseEmbeddedThumb: isRawFromThumbnail).map(turned)
            DispatchQueue.main.async {
                guard let self, let sharp, self.navigatorImageKey == key else { return }
                self.navigator.image = sharp
            }
        }
    }
}
