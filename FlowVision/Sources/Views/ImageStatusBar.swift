//
//  ImageStatusBar.swift
//  Nami
//
//  The bar at the bottom of the large image (FootBar.swift): the coordinates of the pointer and the
//  zoom are its own, the slider is the zoom, and the rest is as under the thumbnails. It is there while
//  an image or a video is open in the large view, unless the option in the Viewer settings, or the key
//  B, hides it.
//

import Cocoa

/// Status bar under the large image.
///
/// It lives inside the large image background effect view, which is shown, hidden and faded
/// together with the large image view wherever that happens, so the bar follows it with no
/// extra code. `ViewController.setupImageStatusBar()` shortens the large image view by
/// `height`, so the image is laid out above the bar and never under it.
final class ImageStatusBar: FootBar {

    /// The lower limit of `LargeImageView.isExceedZoomLimit`: half of the actual size or a longer
    /// side of 200 points, whichever is smaller. The upper one is `LargeImageView.maxZoomRatio`.
    static let minZoomLongSide: CGFloat = 200

    /// How close to a rest of the zoom the knob has to be, in points, to stop there.
    private static let restReach = 3.0

    private weak var largeImageView: LargeImageView?
    private var pointerTrackingArea: NSTrackingArea?
    private var isPointerInsideImage = false
    private var isApplyingSliderZoom = false
    private var regenerateTimer: Timer?

    private var isVideo: Bool { kind == .video }
    /// Whether what is on show can be zoomed: not a video that Nami doesn't play.
    override var hasSlider: Bool { largeImageView?.canZoom ?? false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setSliderHelp(NSLocalizedString("Zoom level", comment: "Status bar under the large image: tooltip of the zoom slider"))
        isHidden = !ViewerOptions.showsStatusBar
        NotificationCenter.default.addObserver(self, selector: #selector(optionsDidChange(_:)), name: ViewerOptions.changed, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    deinit {
        NotificationCenter.default.removeObserver(self)
        regenerateTimer?.invalidate()
        if let area = pointerTrackingArea {
            largeImageView?.imageView?.removeTrackingArea(area)
        }
    }

    /// The bar comes or goes, and leaves its room to the image or takes it back.
    @objc private func optionsDidChange(_ notification: Notification) {
        isHidden = !ViewerOptions.showsStatusBar
        layoutLargeImageView()
        refreshZoom()
        placeParts()
    }

    // MARK: - Wiring

    /// Call once the bar is in the background effect view. From then on the bar sets the frame
    /// of the large image view (the background minus the bar), follows zoom changes made by any
    /// means (wheel, pinch, keys, fit to window, this slider) through the frame of the image
    /// view, and the pointer over the image through a tracking area on it.
    func attach(to largeImageView: LargeImageView) {
        self.largeImageView = largeImageView

        // Driven by the background frame rather than by autoresizing, whose margins can be
        // lost when the pane gets shorter than the bar
        largeImageView.autoresizingMask = []
        // The bar sits below the large image view: a zoomed image must not draw over it
        largeImageView.clipsToBounds = true
        if let background = superview {
            background.postsFrameChangedNotifications = true
            NotificationCenter.default.addObserver(self, selector: #selector(backgroundFrameDidChange(_:)),
                                                   name: NSView.frameDidChangeNotification, object: background)
        }
        layoutLargeImageView()

        guard let imageView = largeImageView.imageView else { return }
        imageView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(imageFrameDidChange(_:)),
                                               name: NSView.frameDidChangeNotification, object: imageView)
        let area = NSTrackingArea(rect: .zero,
                                  options: [.mouseEnteredAndExited, .mouseMoved, .activeInActiveApp, .inVisibleRect],
                                  owner: self, userInfo: nil)
        imageView.addTrackingArea(area)
        pointerTrackingArea = area
    }

    @objc private func backgroundFrameDidChange(_ notification: Notification) {
        layoutLargeImageView()
    }

    /// The large image view covers the background except the bar at its bottom.
    private func layoutLargeImageView() {
        guard let background = superview, let view = largeImageView,
              let container = view.superview else { return }
        var frame = container.convert(background.frame, from: background.superview)
        let inset = isHidden ? 0 : min(Self.height, frame.height)
        if !container.isFlipped {
            frame.origin.y += inset
        }
        frame.size.height -= inset
        if view.frame != frame {
            view.frame = frame
        }
    }

    // MARK: - Facts

    /// A video turns out to be one that Nami doesn't play, or that one leaves its place to another.
    func zoomDidChange() {
        renderFacts()
    }

    override func renderFacts() {
        coordinatesWidth = isVideo ? 0 : pixelSize.map { Self.textWidth("X: \(max(Int($0.width.rounded()) - 1, 0)), Y: \(max(Int($0.height.rounded()) - 1, 0))") } ?? 0
        if !isVideo, isPointerInsideImage, let window {
            updateCoordinates(locationInWindow: window.mouseLocationOutsideOfEventStream)
        } else {
            coordinatesLabel.stringValue = ""
        }
        refreshZoom()
        super.renderFacts()
    }

    // MARK: - Zoom

    private func refreshZoom(updateSlider: Bool = true) {
        guard hasSlider, let view = largeImageView, let imageView = view.imageView else {
            amountLabel.stringValue = ""
            return
        }
        let actualSize = view.customZoomSize()
        let width = imageView.frame.width
        guard actualSize.width > 0, actualSize.height > 0, width > 0 else {
            amountLabel.stringValue = ""
            return
        }
        let ratio = width / actualSize.width
        amountLabel.stringValue = "\(Int((ratio * 100).rounded()))%"
        guard updateSlider else { return }
        // Logarithmic scale: the same knob travel doubles or halves the zoom anywhere
        let range = view.zoomRange
        amountDigits = max(4, String(Int((range.upperBound * 100).rounded())).count)
        slider.minValue = Double(log2(range.lowerBound))
        slider.maxValue = Double(log2(range.upperBound))
        slider.doubleValue = Double(log2(min(max(ratio, range.lowerBound), range.upperBound)))
    }

    @objc private func imageFrameDidChange(_ notification: Notification) {
        refreshZoom(updateSlider: !isApplyingSliderZoom)
        if isPointerInsideImage, let window {
            updateCoordinates(locationInWindow: window.mouseLocationOutsideOfEventStream)
        }
    }

    override func slide(_ sender: NSSlider) {
        guard hasSlider, let view = largeImageView else { return }
        isApplyingSliderZoom = true
        view.zoom(to: ratio(under: sender, of: view), around: NSPoint(x: view.bounds.midX, y: view.bounds.midY), isShowPrompt: false)
        isApplyingSliderZoom = false
        refreshZoom(updateSlider: false)

        // Load the sharp image once the zoom settles, at once when the knob is released
        regenerateTimer?.invalidate()
        regenerateTimer = nil
        if NSApp.currentEvent?.type == .leftMouseUp {
            regenerateImage()
        } else {
            let timer = Timer(timeInterval: 0.3, repeats: false) { [weak self] _ in
                self?.regenerateImage()
            }
            RunLoop.main.add(timer, forMode: .common)
            regenerateTimer = timer
        }
    }

    /// The zoom under the knob: near a rest (ZoomRests) it is the rest itself.
    private func ratio(under slider: NSSlider, of view: LargeImageView) -> CGFloat {
        let value = slider.doubleValue
        let point = (slider.maxValue - slider.minValue) / Double(max(slider.bounds.width - 16, 1))
        let near = view.zoomRests.ratios.min { abs(Double(log2($0)) - value) < abs(Double(log2($1)) - value) }
        if let near, abs(Double(log2(near)) - value) <= Self.restReach * point { return near }
        return pow(2, CGFloat(value))
    }

    private func regenerateImage() {
        regenerateTimer?.invalidate()
        regenerateTimer = nil
        guard let view = largeImageView, view.file.type == .image,
              let viewController = getViewController(view),
              viewController.publicVar.isInLargeView else { return }
        viewController.changeLargeImage(firstShowThumb: false, resetSize: false, triggeredByLongPress: false, isByZoom: true)
    }

    // MARK: - Pointer coordinates

    override func mouseEntered(with event: NSEvent) {
        guard event.trackingArea === pointerTrackingArea else {
            super.mouseEntered(with: event)
            return
        }
        isPointerInsideImage = true
        updateCoordinates(locationInWindow: event.locationInWindow)
    }

    override func mouseMoved(with event: NSEvent) {
        // Only the tracking area on the image view sends mouse moves here
        guard isPointerInsideImage else { return }
        updateCoordinates(locationInWindow: event.locationInWindow)
    }

    override func mouseExited(with event: NSEvent) {
        guard event.trackingArea === pointerTrackingArea else {
            super.mouseExited(with: event)
            return
        }
        isPointerInsideImage = false
        coordinatesLabel.stringValue = ""
    }

    /// Pixel of the image as shown under the pointer, from its top left corner.
    private func updateCoordinates(locationInWindow: NSPoint) {
        guard !isVideo, isPointerInsideImage, let view = largeImageView, let imageView = view.imageView,
              let size = pixelSize else {
            coordinatesLabel.stringValue = ""
            return
        }
        let frame = imageView.frame
        let point = view.convert(locationInWindow, from: nil)
        guard frame.width > 0, frame.height > 0, frame.contains(point) else {
            coordinatesLabel.stringValue = ""
            return
        }
        let width = Int(size.width.rounded())
        let height = Int(size.height.rounded())
        let x = Int(((point.x - frame.minX) / frame.width * size.width).rounded(.down))
        let y = Int(((frame.maxY - point.y) / frame.height * size.height).rounded(.down))
        coordinatesLabel.stringValue = "X: \(min(max(x, 0), width - 1)), Y: \(min(max(y, 0), height - 1))"
    }
}

// MARK: - View controller

extension ViewController {
    /// Puts the status bar at the bottom of the large image background and shortens the large
    /// image view by its height, so the image is always laid out above the bar.
    func setupImageStatusBar() {
        guard imageStatusBar == nil,
              let effectView = largeImageBgEffectView,
              let largeImageView else { return }
        let bar = ImageStatusBar(frame: NSRect(x: 0, y: 0, width: effectView.bounds.width, height: ImageStatusBar.height))
        bar.autoresizingMask = [.width, .maxYMargin]
        effectView.addSubview(bar)
        bar.attach(to: largeImageView)
    }

    /// The room the bar takes under the image: none while it is hidden.
    var imageStatusBarHeight: CGFloat { ViewerOptions.showsStatusBar ? ImageStatusBar.height : 0 }

    var imageStatusBar: ImageStatusBar? {
        largeImageBgEffectView?.subviews.lazy.compactMap { $0 as? ImageStatusBar }.first
    }
}

// MARK: - Background effect view

extension CustomEffectView {
    /// Keeps the status bar above views added later, such as the black background overlay of
    /// `LargeImageView.enableBlackBg()`.
    override func didAddSubview(_ subview: NSView) {
        super.didAddSubview(subview)
        guard !(subview is ImageStatusBar),
              let bar = subviews.last(where: { $0 is ImageStatusBar }),
              subviews.last !== bar else { return }
        addSubview(bar, positioned: .above, relativeTo: nil)
    }
}
