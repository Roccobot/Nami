//
//  SVGTextRenderer.swift
//  Nami
//
//  Renders SVG files that contain text through WebKit.
//

import AppKit
import WebKit

/// AppKit's SVG support draws `<text>` without `<tspan>` styles, embedded fonts (`@font-face`),
/// `<textPath>`, filters or Illustrator's per-line positions, and leaves out `feDropShadow`
/// everywhere. WebKit draws them as Safari does, so an SVG with text or a drop shadow is
/// rendered there into a bitmap; every other SVG stays with AppKit, which keeps it vector.
///
/// The SVG is loaded as an `<img>` from a data URL: in that mode WebKit runs no script and
/// loads no external resource, so a file can neither execute code nor reach the network.
/// WebKit's PDF output is not used: it flattens gradients with transparent stops.
enum SVGTextRenderer {
    /// Longest side of a grid thumbnail, in pixels.
    static let thumbnailLength: CGFloat = 1024
    /// Longest side and pixel budget (4096 x 2048) of the full image, enough to zoom in.
    static let fullImageLength: CGFloat = 4096
    static let fullImagePixels: CGFloat = 8_388_608

    /// Posted on the main thread, with the file URL as object, when a rendering requested from
    /// the main thread is ready: that caller got AppKit's drawing and can load the image again.
    static let didRender = Notification.Name("NamiSVGTextDidRender")

    /// How long a background caller waits for its rendering to start (the main thread may be
    /// busy, or blocked waiting for that caller) and then to finish, before using AppKit.
    private static let startTimeout: TimeInterval = 4
    private static let renderTimeout: TimeInterval = 8

    private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.totalCostLimit = 512 * 1024 * 1024
        return cache
    }()

    /// True for an SVG that AppKit draws wrong: one with text, or with a drop shadow
    /// (`feDropShadow`), which AppKit leaves out. Byte scan, like `svgDataForNativeRendering`:
    /// no XML tree for every thumbnail.
    static func needsWebKit(_ data: Data) -> Bool {
        ["<text", ":text", "feDropShadow"].contains { data.range(of: Data($0.utf8)) != nil }
    }

    /// The pixel size for an SVG of `size` points: longest side at most `length`, area at most `pixels`.
    static func pixelSize(for size: NSSize, length: CGFloat, pixels: CGFloat = .infinity) -> NSSize {
        let scale = min(length / max(size.width, size.height),
                        (pixels / (size.width * size.height)).squareRoot())
        return NSSize(width: max(1, (size.width * scale).rounded()),
                      height: max(1, (size.height * scale).rounded()))
    }

    /// The image of `size` points rendered by WebKit at `pixelSize`, or nil when the caller should
    /// use AppKit's drawing: on failure, on timeout, and on the main thread until the rendering
    /// is ready. WebKit needs the main thread, and Nami's main thread can hold locks that a
    /// nested run loop would deadlock on, so the main thread never waits here.
    static func render(url: URL, data: Data, size: NSSize, pixelSize: NSSize) -> NSImage? {
        let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        let key = "\(url.path)|\(modified?.timeIntervalSince1970 ?? 0)|\(Int(pixelSize.width))x\(Int(pixelSize.height))" as NSString
        if let image = cache.object(forKey: key) { return image }

        let job = SVGRenderJob(data: data, pixelSize: pixelSize)
        job.onFinish = { cgImage in
            guard let cgImage = cgImage else { return }
            let rep = NSBitmapImageRep(cgImage: cgImage)
            rep.size = size
            let image = NSImage(size: size)
            image.addRepresentation(rep)
            cache.setObject(image, forKey: key, cost: cgImage.bytesPerRow * cgImage.height)
        }
        if Thread.isMainThread {
            job.onMainFinish = { succeeded in
                if succeeded { NotificationCenter.default.post(name: didRender, object: url) }
            }
            SVGWebRenderer.shared.enqueue(job)
            return nil
        }
        DispatchQueue.main.async { SVGWebRenderer.shared.enqueue(job) }
        guard job.wait(startTimeout: startTimeout, renderTimeout: renderTimeout) else {
            job.cancel()
            return nil
        }
        return cache.object(forKey: key)
    }
}

/// One render request, shared between the waiting thread and the main thread.
private final class SVGRenderJob {
    let data: Data
    let pixelSize: NSSize
    /// Called on the main thread with the result, before the waiting thread resumes.
    var onFinish: ((CGImage?) -> Void)?
    /// Called on the main thread after `onFinish`, for a job nobody waits for.
    var onMainFinish: ((Bool) -> Void)?

    private let semaphore = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var startDate: Date?
    private var cancelled = false

    init(data: Data, pixelSize: NSSize) {
        self.data = data
        self.pixelSize = pixelSize
    }

    var isCancelled: Bool {
        lock.lock(); defer { lock.unlock() }
        return cancelled
    }

    func markStarted() {
        lock.lock(); startDate = Date(); lock.unlock()
    }

    func finish(_ image: CGImage?) {
        onFinish?(image)
        onMainFinish?(image != nil)
        semaphore.signal()
    }

    /// A job whose caller stopped waiting is skipped if it has not started yet.
    func cancel() {
        lock.lock(); cancelled = true; lock.unlock()
    }

    /// Waits for `finish`; false if the job does not start or does not finish in time.
    func wait(startTimeout: TimeInterval, renderTimeout: TimeInterval) -> Bool {
        let enqueued = Date()
        while semaphore.wait(timeout: .now() + 0.05) == .timedOut {
            lock.lock(); let started = startDate; lock.unlock()
            if let started = started {
                if Date().timeIntervalSince(started) > renderTimeout { return false }
            } else if Date().timeIntervalSince(enqueued) > startTimeout {
                return false
            }
        }
        return true
    }
}

/// One reusable web view on the main thread, rendering one job at a time. A second view would
/// not help: views created while another one exists never load outside a window. The view is
/// released after a pause, so the WebKit processes do not stay in memory.
private final class SVGWebRenderer: NSObject, WKNavigationDelegate {
    static let shared = SVGWebRenderer()

    private let releaseDelay: TimeInterval = 30
    private var view: WKWebView?
    private var current: SVGRenderJob?
    private var queue: [SVGRenderJob] = []
    private var releaseTimer: Timer?

    func enqueue(_ job: SVGRenderJob) {
        queue.append(job)
        pump()
    }

    private func pump() {
        guard current == nil else { return }
        while !queue.isEmpty {
            let job = queue.removeFirst()
            if job.isCancelled {
                job.finish(nil)
                continue
            }
            start(job)
            return
        }
        scheduleRelease()
    }

    private func makeView() -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.suppressesIncrementalRendering = true
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.setValue(false, forKey: "drawsBackground")
        view.navigationDelegate = self
        return view
    }

    private func start(_ job: SVGRenderJob) {
        releaseTimer?.invalidate()
        releaseTimer = nil
        let view = self.view ?? makeView()
        self.view = view
        current = job
        job.markStarted()
        // A view outside any window snapshots at the main screen's scale.
        let scale = NSScreen.main?.backingScaleFactor ?? 1
        view.frame = NSRect(x: 0, y: 0,
                            width: max(1, job.pixelSize.width / scale),
                            height: max(1, job.pixelSize.height / scale))
        let html = "<!doctype html><html><head><style>"
            + "html,body{margin:0;padding:0;background:transparent;overflow:hidden}"
            + "img{display:block;width:100vw;height:100vh}"
            + "</style></head><body><img src=\"data:image/svg+xml;base64,"
            + job.data.base64EncodedString() + "\"></body></html>"
        view.loadHTMLString(html, baseURL: nil)
    }

    private func complete(_ webView: WKWebView, _ image: CGImage?, reusable: Bool = true) {
        guard webView === view, let job = current else { return }
        current = nil
        if !reusable { view = nil }
        job.finish(image)
        pump()
    }

    private func scheduleRelease() {
        guard view != nil, releaseTimer == nil else { return }
        releaseTimer = Timer.scheduledTimer(withTimeInterval: releaseDelay, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            self.releaseTimer = nil
            if self.current == nil && self.queue.isEmpty { self.view = nil }
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView === view, current != nil else { return }
        let configuration = WKSnapshotConfiguration()
        configuration.rect = webView.bounds
        webView.takeSnapshot(with: configuration) { [weak self] image, _ in
            self?.complete(webView, image?.cgImage(forProposedRect: nil, context: nil, hints: nil))
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        complete(webView, nil)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        complete(webView, nil)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        complete(webView, nil, reusable: false)
    }
}

extension ViewController {
    /// Shows WebKit's rendering of the large SVG once it is ready: the large image loaded on the
    /// main thread (a file opened at launch) first gets AppKit's drawing.
    @objc func svgTextDidRender(_ notification: Notification) {
        guard publicVar.isInLargeView, let url = notification.object as? URL,
              URL(string: largeImageView.file.path)?.path == url.path else { return }
        changeLargeImage(firstShowThumb: false, resetSize: false, triggeredByLongPress: false, forceRefresh: true)
    }
}
