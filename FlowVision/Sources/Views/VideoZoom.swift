//
//  VideoZoom.swift
//  Nami
//
//  A video zooms and moves as an image does. The view of the image, which stays hidden, has the
//  frame that an image of that size would have, and the player follows it: so the gestures, the
//  keys, the status bar, the navigator and the fit to the window are the same for both.
//

import Cocoa

extension LargeImageView {

    /// Whether what is on show can be zoomed: every image, and the videos that Nami plays and
    /// whose size is known.
    var canZoom: Bool {
        switch file.type {
        case .image: return true
        case .video: return file.originalSize != nil && !file.isGetImageSizeFail && unsupportedVideoOverlay.isHidden
        default: return false
        }
    }

    /// To be called once, after the notifications of the frame of the image view are on.
    func followImageFrameWithVideo() {
        NotificationCenter.default.addObserver(self, selector: #selector(placeVideo), name: NSView.frameDidChangeNotification, object: imageView)
    }

    /// The player takes the place an image would have. A video of unknown size fills the view, and
    /// the player keeps its proportions.
    @objc func placeVideo() {
        guard file.type == .video, let videoView else { return }
        let hasSize = file.originalSize != nil && !file.isGetImageSizeFail
        let frame = hasSize ? imageView.getIntFrame() : bounds
        guard videoView.frame != frame else { return }
        // The layers of the player would reach their new place in a quarter of a second
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        videoView.frame = frame
        videoView.layoutSubtreeIfNeeded()
        CATransaction.commit()
    }

    /// The video turned on its side has other proportions, and takes the frame it would open with.
    func fitVideoAgain() {
        getViewController(self)?.changeLargeImage(firstShowThumb: false, resetSize: true)
    }

    /// Whether a drag moves the video: when it is larger than the view and the pointer has left the
    /// place of the press. Otherwise the press is a click, that pauses the video. The right button
    /// goes back and forth in time.
    func dragsVideo(hasMoved: Bool) -> Bool {
        guard hasMoved, file.type == .video, canZoom, getViewController(self)?.publicVar.isRightMouseDown == false,
              LargeImagePan.overflows(image: imageView.frame.size, view: bounds.size) else { return false }
        hasPressZoomedVideo = true
        return true
    }

    /// A video that Nami doesn't play has no zoom, in the status bar and in the title bar.
    func zoomDidChange() {
        guard let viewController = getViewController(self) else { return }
        viewController.imageStatusBar?.zoomDidChange()
        viewController.publicVar.updateToolbar()
        refreshNavigator()
    }
}
