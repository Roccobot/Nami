//
//  SharpPixels.swift
//  Nami
//
//  Above 100% the pixels of an image keep their edges, as in DIV and in Aomidori, unless the option
//  is off: then the image is smooth. Vector files, which are drawn again at every size, and videos
//  don't change.
//

import Cocoa

extension LargeImageView {

    func installSharpPixels() {
        NotificationCenter.default.addObserver(self, selector: #selector(refreshPixels), name: NSView.frameDidChangeNotification, object: imageView)
        NotificationCenter.default.addObserver(self, selector: #selector(refreshPixels), name: ViewerOptions.changed, object: nil)
    }

    /// After the image, its size or the option change.
    @objc func refreshPixels() {
        imageView.hasSharpPixels = ViewerOptions.sharpensPixels && isAboveActualSize && isWholeImage
    }

    private var isAboveActualSize: Bool {
        guard file.type == .image, !imageView.isShowingSVG, let actual = getCurrentImageOriginalSizeInScreenScale() else { return false }
        return imageView.frame.width > actual.width * 1.001
    }

    /// The thumbnail that holds the place of an image while it loads has other pixels.
    private var isWholeImage: Bool {
        guard let original = file.originalSize, let image = imageView.image else { return false }
        let pixels = image.representations.map { max($0.pixelsWide, $0.pixelsHigh) }.max() ?? 0
        return CGFloat(pixels) >= max(original.width, original.height).rounded(.down)
    }
}
