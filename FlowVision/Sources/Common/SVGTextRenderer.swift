//
//  SVGTextRenderer.swift
//  Nami
//
//  Renders through WebKit the SVG files that AppKit draws wrong.
//

import AppKit
import WebKit

/// AppKit's SVG support draws `<text>` without `<tspan>` styles, embedded fonts (`@font-face`),
/// `<textPath>`, filters or Illustrator's per-line positions, and leaves out `feDropShadow`
/// everywhere. WebKit draws them as Safari does, so an SVG with text or a drop shadow is
/// rendered there; every other SVG stays with AppKit.
///
/// The SVG is loaded as an `<img>`: in that mode WebKit runs no script and loads no external
/// resource, so a file can neither execute code nor reach the network. The page stays loaded, so
/// drawing another part or another size of the same file costs a snapshot and no parsing.
/// WebKit's PDF output is not used: it flattens gradients with transparent stops.
enum SVGTextRenderer {
    /// The large view has a web view of its own, never behind the thumbnails.
    enum Lane { case large, background }

    /// True for an SVG that AppKit draws wrong: one with text, or with a drop shadow
    /// (`feDropShadow`), which AppKit leaves out. Byte scan, like `svgDataForNativeRendering`:
    /// no XML tree for every thumbnail.
    static func needsWebKit(_ data: Data) -> Bool {
        ["<text", ":text", "feDropShadow"].contains { data.range(of: Data($0.utf8)) != nil }
    }

    /// Renders `region` and calls `completion` on a background thread, with nil when WebKit cannot
    /// draw the file or takes too long, and when the task is cancelled. Call it from any thread.
    static func render(_ document: SVGDocument, _ region: SVGRegion, lane: Lane, task: SVGRenderTask,
                       completion: @escaping (SVGBitmap?) -> Void) {
        let job = SVGWebJob(document: document, region: region, task: task) { image in
            // The snapshot is copied out of WebKit's memory here, not on the main thread
            DispatchQueue.global(qos: .userInitiated).async {
                completion(image.flatMap { SVGBitmap(region: region, image: $0) })
            }
        }
        DispatchQueue.main.async { SVGWebPool.shared.submit(job, lane: lane) }
    }

    /// Gives another chance to a file that ran out of time. Main thread only.
    static func forgetDelays(of document: SVGDocument) { SVGWebPool.shared.forgetDelays(of: document) }
}

private final class SVGWebJob {
    let document: SVGDocument
    let region: SVGRegion
    let task: SVGRenderTask
    let completion: (CGImage?) -> Void

    init(document: SVGDocument, region: SVGRegion, task: SVGRenderTask, completion: @escaping (CGImage?) -> Void) {
        self.document = document
        self.region = region
        self.task = task
        self.completion = completion
    }
}

/// The web views and their queues. Main thread only.
private final class SVGWebPool {
    static let shared = SVGWebPool()

    private let large = SVGWebLane(workers: 1, timeout: 20)
    private let background = SVGWebLane(workers: 2, timeout: 8)

    func submit(_ job: SVGWebJob, lane: SVGTextRenderer.Lane) {
        // Files that need WebKit are around: the large view finds its web view already started
        if lane == .background { large.warmUp() }
        (lane == .large ? large : background).submit(job)
    }

    func forgetDelays(of document: SVGDocument) {
        for lane in [large, background] { lane.forgetDelays(of: document) }
    }
}

private final class SVGWebLane {
    private let workers: [SVGWebWorker]
    private var queue: [SVGWebJob] = []
    /// Files that ran out of time here, and when: AppKit draws them, and nobody waits for them
    /// again for a while. Not for good, because the Mac may just have been busy.
    private var delays: [String: Date] = [:]
    private static let delayMemory: TimeInterval = 300

    init(workers count: Int, timeout: TimeInterval) {
        workers = (0..<count).map { _ in SVGWebWorker(timeout: timeout) }
        for worker in workers {
            worker.onIdle = { [weak self] in self?.pump() }
            worker.onTimeout = { [weak self] job in self?.delays[job.document.key] = Date() }
        }
    }

    func submit(_ job: SVGWebJob) {
        queue.append(job)
        pump()
        guard !queue.isEmpty else { return }
        for worker in workers { worker.makeRoom(for: job) }
    }

    func warmUp() { workers.first?.warmUp() }

    func forgetDelays(of document: SVGDocument) { delays[document.key] = nil }

    private func isTooHeavy(_ document: SVGDocument) -> Bool {
        delays[document.key].map { -$0.timeIntervalSinceNow < Self.delayMemory } ?? false
    }

    private func pump() {
        while let job = queue.first {
            if job.task.isCancelled || isTooHeavy(job.document) {
                queue.removeFirst()
                job.completion(nil)
                continue
            }
            // A view that has the file loaded comes first
            let idle = workers.filter { !$0.isBusy }
            guard let worker = idle.first(where: { $0.hasLoaded(job.document) }) ?? idle.first else { return }
            queue.removeFirst()
            worker.start(job)
        }
    }
}

/// One web view outside any window, drawing one job at a time. It keeps the last file loaded and is
/// released after a pause, so the WebKit processes do not stay in memory.
private final class SVGWebWorker: NSObject, WKNavigationDelegate {
    /// Called when the worker can take another job.
    var onIdle: (() -> Void)?
    /// Called for a job that ran out of time.
    var onTimeout: ((SVGWebJob) -> Void)?

    private static let releaseDelay: TimeInterval = 120
    /// A cancelled job of another file gives up its view after this time.
    private static let abandonDelay: TimeInterval = 0.25

    private let timeout: TimeInterval
    private let source = SVGWebSource()
    private var view: WKWebView?
    /// The scale of the main screen when the view was made: with another one it would draw fewer
    /// pixels than the page is laid out for.
    private var viewScale: CGFloat = 0
    private var job: SVGWebJob?
    private var geometry: SVGPageGeometry?
    private var startDate = Date()
    private var navigation: WKNavigation?
    private var loadedKey: String?
    private var deadline: Timer?
    private var release: Timer?

    init(timeout: TimeInterval) {
        self.timeout = timeout
    }

    var isBusy: Bool { job != nil }

    func hasLoaded(_ document: SVGDocument) -> Bool { loadedKey == document.key }

    func start(_ job: SVGWebJob) {
        self.job = job
        startDate = Date()
        release?.invalidate()
        release = nil
        deadline = Timer.scheduledTimer(withTimeInterval: timeout, repeats: false) { [weak self] _ in
            guard let self, let job = self.job else { return }
            self.onTimeout?(job)
            self.discardView()
            self.finish(nil)
        }
        let geometry = SVGPageGeometry(job.region)
        self.geometry = geometry
        if geometry.scale != viewScale { discardView() }
        let view = self.view ?? makeView()
        self.view = view
        view.frame = NSRect(origin: .zero, size: geometry.viewSize)
        if hasLoaded(job.document) {
            view.evaluateJavaScript("document.getElementById('i').style.cssText='\(geometry.css)'") { [weak self] _, _ in
                self?.checkAndSnapshot(job, geometry)
            }
        } else {
            loadedKey = nil
            let address = source.serve(job.document.data)
            navigation = view.loadHTMLString("<!doctype html><html><head><style>"
                + "html,body{margin:0;padding:0;background:transparent;overflow:hidden}"
                + "img{position:absolute;display:block}</style></head><body>"
                + "<img id=\"i\" decoding=\"sync\" src=\"\(address)\" style=\"\(geometry.css)\"></body></html>",
                baseURL: SVGWebSource.base)
        }
    }

    /// Frees the view for `next` when it is still drawing a cancelled job of another file.
    func makeRoom(for next: SVGWebJob) {
        guard let job, job.task.isCancelled, job.document.key != next.document.key else { return }
        let wait = max(0, Self.abandonDelay - Date().timeIntervalSince(startDate))
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
            guard let self, self.job === job, !next.task.isCancelled else { return }
            self.discardView()
            self.finish(nil)
        }
    }

    /// Starts the WebKit processes before the first file needs them.
    func warmUp() {
        guard view == nil else { return }
        let view = makeView()
        self.view = view
        view.loadHTMLString("<!doctype html>", baseURL: SVGWebSource.base)
        scheduleRelease()
    }

    private func makeView() -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.suppressesIncrementalRendering = true
        configuration.setURLSchemeHandler(source, forURLScheme: SVGWebSource.scheme)
        let view = WKWebView(frame: .zero, configuration: configuration)
        viewScale = SVGPageGeometry.mainScale
        view.setValue(false, forKey: "drawsBackground")
        view.navigationDelegate = self
        return view
    }

    /// Drops the view with whatever it is doing; the next job gets a new one.
    private func discardView() {
        guard let view else { return }
        view.navigationDelegate = nil
        view.stopLoading()
        // A page busy drawing does not end by itself when its view goes away
        let kill = NSSelectorFromString("_killWebContentProcess")
        if view.responds(to: kill) { view.perform(kill) }
        self.view = nil
        navigation = nil
        loadedKey = nil
    }

    private func finish(_ image: CGImage?) {
        guard let job else { return }
        self.job = nil
        navigation = nil
        deadline?.invalidate()
        deadline = nil
        source.stop()
        job.completion(image)
        onIdle?()
        if !isBusy { scheduleRelease() }
    }

    private func scheduleRelease() {
        release?.invalidate()
        release = Timer.scheduledTimer(withTimeInterval: Self.releaseDelay, repeats: false) { [weak self] _ in
            guard let self, !self.isBusy else { return }
            self.release = nil
            self.view?.navigationDelegate = nil
            self.view = nil
            self.loadedKey = nil
        }
    }

    // MARK: Drawing

    private func checkAndSnapshot(_ job: SVGWebJob, _ geometry: SVGPageGeometry) {
        guard self.job === job, let view else { return }
        // A damaged file loads as a broken image, which would be drawn as an icon
        view.evaluateJavaScript("(function(){var i=document.getElementById('i');return i.complete&&i.naturalWidth>0})()") { [weak self] result, _ in
            guard let self, self.job === job else { return }
            guard result as? Bool == true, !job.task.isCancelled else { return self.finish(nil) }
            let configuration = WKSnapshotConfiguration()
            configuration.rect = CGRect(origin: .zero, size: geometry.regionSize)
            view.takeSnapshot(with: configuration) { [weak self] image, _ in
                guard let self, self.job === job else { return }
                self.finish(image?.cgImage(forProposedRect: nil, context: nil, hints: nil))
            }
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView === view, let job, let geometry, navigation === self.navigation else { return }
        loadedKey = job.document.key
        checkAndSnapshot(job, geometry)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        guard webView === view, navigation === self.navigation else { return }
        finish(nil)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        guard webView === view, navigation === self.navigation else { return }
        finish(nil)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard webView === view else { return }
        discardView()
        finish(nil)
    }
}

/// Where the image goes in the page to show `region`, in CSS pixels. A view outside any window
/// is drawn at the scale of the main screen.
private struct SVGPageGeometry {
    static var mainScale: CGFloat { NSScreen.main?.backingScaleFactor ?? 1 }

    let scale: CGFloat
    let regionSize: CGSize
    let viewSize: CGSize
    let css: String

    init(_ region: SVGRegion) {
        scale = Self.mainScale
        regionSize = CGSize(width: CGFloat(region.width) / scale, height: CGFloat(region.height) / scale)
        viewSize = CGSize(width: regionSize.width.rounded(.up), height: regionSize.height.rounded(.up))
        css = "left:\(-CGFloat(region.x) / scale)px;top:\(-CGFloat(region.y) / scale)px;"
            + "width:\(CGFloat(region.fullWidth) / scale)px;height:\(CGFloat(region.fullHeight) / scale)px"
    }
}

/// Hands the bytes of the file to the page through an address of its own: a large file travels
/// two or three times faster than as a data URL. Every file gets a new address, because WebKit
/// keeps the images it has loaded by address.
private final class SVGWebSource: NSObject, WKURLSchemeHandler {
    static let scheme = "nami-svg"
    static let base = URL(string: "\(scheme)://file/")!
    private static var serial = 0

    private var data = Data()
    private var address = ""

    func serve(_ data: Data) -> String {
        Self.serial += 1
        self.data = data
        address = "\(Self.base.absoluteString)\(Self.serial).svg"
        return address
    }

    func stop() {
        data = Data()
        address = ""
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url, url.absoluteString == address,
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil,
                                             headerFields: ["Content-Type": "image/svg+xml", "Content-Length": "\(data.count)"]) else {
            urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}
}
