//
//  LargeImageFit.swift
//  Nami
//
//  An image fitted to the window follows the view while it changes size, at every step of the
//  edge: the image view takes the fitted frame at once, and the image is drawn again at the new
//  size once the size stops changing. A zoom chosen by hand stays, and the image is only
//  centered again, as in FlowVision. The fit is read off the frame itself, so it holds whatever
//  fitted the image (opening, 'Fit to window', a fullscreen change).
//

import Cocoa

extension LargeImageView {

    /// The frame of the image view now that the view changed from `oldSize` to its current size,
    /// when the image was fitted to `oldSize`; nil when it was zoomed by hand.
    func fittedFrameAfterResize(from oldSize: NSSize) -> CGRect? {
        guard !isInEditMode, !isHidden,
              let viewController = getViewController(self), viewController.publicVar.isInLargeView,
              let original = displayedOriginalSize else { return nil }
        let newSize = bounds.size
        guard oldSize.width > 0, oldSize.height > 0, newSize.width > 0, newSize.height > 0 else { return nil }
        let current = imageView.frame.size
        // The two ways changeLargeImage fits an image: with the fit mode of the View menu (small
        // images at actual size, zoom lock), and the plain fit of 'Fit to window' by zoom
        for isPlainFit in [false, true] {
            let before = fitSize(original, in: oldSize, isPlainFit: isPlainFit, viewController: viewController)
            guard isSameSize(before, current) else { continue }
            let after = fitSize(original, in: newSize, isPlainFit: isPlainFit, viewController: viewController)
            if !isSameSize(before, after) {
                scheduleFittedRedraw(isPlainFit: isPlainFit)
            }
            return CGRect(x: (newSize.width - after.width) / 2, y: (newSize.height - after.height) / 2,
                          width: after.width, height: after.height)
        }
        return nil
    }

    /// The size of the file as shown, rotation included
    private var displayedOriginalSize: NSSize? {
        guard var size = file.originalSize, size.width > 0, size.height > 0 else { return nil }
        if file.rotate % 2 == 1 {
            size = NSSize(width: size.height, height: size.width)
        }
        return size
    }

    /// The size changeLargeImage gives the image in a view of `bounds`.
    private func fitSize(_ original: NSSize, in bounds: NSSize, isPlainFit: Bool, viewController: ViewController) -> NSSize {
        var size: NSSize
        if original.height / original.width * bounds.width > bounds.height {
            size = NSSize(width: original.width / original.height * bounds.height, height: bounds.height)
        } else {
            size = NSSize(width: bounds.width, height: original.height / original.width * bounds.width)
        }
        if isPlainFit { return size }
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1
        if !viewController.publicVar.isLargeImageFitWindow && original.width < size.width * scale {
            size = NSSize(width: original.width / scale, height: original.height / scale)
        }
        if viewController.publicVar.isZoomLocked, let ratio = viewController.publicVar.zoomLock {
            size = NSSize(width: original.width / scale * ratio, height: original.height / scale * ratio)
        }
        return size
    }

    private func isSameSize(_ a: NSSize, _ b: NSSize) -> Bool {
        abs(a.width - b.width) <= 0.5 && abs(a.height - b.height) <= 0.5
    }

    /// Draws the image again at the fitted size, so it is sharp at the new size. The request runs
    /// in the default run loop mode: it waits for the end of a live resize, and a new change of
    /// size postpones it.
    private func scheduleFittedRedraw(isPlainFit: Bool) {
        guard file.type == .image else { return }
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(redrawFittedImage), object: nil)
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(redrawPlainFittedImage), object: nil)
        perform(isPlainFit ? #selector(redrawPlainFittedImage) : #selector(redrawFittedImage), with: nil, afterDelay: 0.2)
    }

    @objc private func redrawFittedImage() {
        redrawFitted(isPlainFit: false)
    }

    @objc private func redrawPlainFittedImage() {
        redrawFitted(isPlainFit: true)
    }

    private func redrawFitted(isPlainFit: Bool) {
        guard file.type == .image, !isInEditMode, !isHidden,
              let viewController = getViewController(self), viewController.publicVar.isInLargeView,
              let original = displayedOriginalSize else { return }
        // Nothing to do when the image was zoomed by hand, or changed, in the meantime
        let fitted = fitSize(original, in: bounds.size, isPlainFit: isPlainFit, viewController: viewController)
        guard isSameSize(fitted, imageView.frame.size) else { return }
        // The plain fit is the one of zoomFit, which skips the zoom lock
        viewController.changeLargeImage(firstShowThumb: false, resetSize: true, triggeredByLongPress: isPlainFit, isByZoom: isPlainFit)
    }
}
