// Run with: python3 Tests/run_svg_rendering_regression.py
import Cocoa
import Metal
import WebKit

setbuf(stdout, nil)
// WebKit and the layers need an application, with no icon and no window on screen
NSApplication.shared.setActivationPolicy(.prohibited)

var checks = 0
func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        print("FAILED: \(message)")
        exit(1)
    }
    checks += 1
}
func check<T: Equatable>(_ value: T, is expected: T, _ message: String) {
    check(value == expected, "\(message): \(value) instead of \(expected)")
}
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("nami-svg-checks-\(UUID())")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
func file(_ name: String, _ svg: String) -> URL {
    let url = folder.appendingPathComponent(name + ".svg")
    try! Data(svg.utf8).write(to: url)
    return url
}

// MARK: The file as AppKit draws it
func pixels(_ image: NSImage) -> [UInt8] {
    let width = 512, height = 512
    var result = [UInt8](repeating: 0, count: width * height * 4)
    guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        preconditionFailure("Cannot rasterize SVG")
    }
    result.withUnsafeMutableBytes { buffer in
        let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                                bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
    }
    return result
}
// Render only the fixture's original fallback group, without introducing another CSS target.
func referencePixels(_ svg: String) -> [UInt8] {
    let start = svg.range(of: "<switch>")!.lowerBound
    let end = svg.range(of: "</foreignObject>")!.upperBound
    let reference = svg.replacingCharacters(in: start..<end, with: "")
        .replacingOccurrences(of: "</switch>", with: "")
    return pixels(NSImage(data: Data(reference.utf8))!)
}
func normalizedPixels(_ svg: String) -> [UInt8] {
    let data = svgDataForNativeRendering(Data(svg.utf8))
    return pixels(NSImage(data: data)!)
}

let fixture = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
let expected = referencePixels(fixture)
check(stride(from: 3, to: expected.count, by: 4).filter { expected[$0] > 0 }.count > 60_000,
      "Reference silhouette must contain visible geometry")
for path in CommandLine.arguments.dropFirst() {
    let url = URL(fileURLWithPath: path)
    let document = SVGDocument.load(url)!
    check(document.engine == .appKit, "A file without text stays with AppKit")
    check(document.size == NSSize(width: 512, height: 512), "Keep SVG dimensions")
    document.withRepresentation { rep in
        let image = NSImage(size: document.size)
        image.addRepresentation(rep)
        check(pixels(image) == expected, "Illustrator fallback must match reference geometry: \(path)")
        check(!(rep is NSBitmapImageRep), "Keep vector representation for zooming")
    }
}
let fixed = svgDataForNativeRendering(Data(fixture.utf8))
check(svgDataForNativeRendering(fixed) == fixed, "Normalization must be idempotent")
for (name, content) in [
    ("space between tspans", #"<text x="10" y="80" font-size="50"><tspan>A</tspan> <tspan>B</tspan></text>"#),
    ("group opacity", "<style>g { opacity: 0.5 }</style>"),
    ("group translation", "<style>g { transform: translate(20px, 0) }</style>")
] {
    let svg = fixture.replacingOccurrences(of: "<switch>", with: content + "<switch>")
    check(normalizedPixels(svg) == referencePixels(svg), "Preserve \(name)")
}
// A transform on the switch must still apply to the fallback.
let transform = "transform=\"translate(10,0)\""
let transformed = fixture.replacingOccurrences(of: "<switch>", with: "<switch \(transform)>")
let transformedReference = fixture.replacingOccurrences(of: "<g ", with: "<g \(transform) ")
check(normalizedPixels(transformed) == referencePixels(transformedReference), "Keep the switch transform")
for (name, input) in [
    ("ordinary SVG", "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"32\" height=\"32\"><rect width=\"32\" height=\"32\"/></svg>"),
    ("different extension", fixture.replacingOccurrences(of: "requiredExtensions=\"&ns_ai;\"", with: "requiredExtensions=\"urn:other\"")),
    ("conditional fallback", fixture.replacingOccurrences(of: "<g i:extraneous", with: "<g systemLanguage=\"fr\" i:extraneous")),
    ("conditional switch", fixture.replacingOccurrences(of: "<switch>", with: "<switch requiredFeatures=\"urn:unsupported\">")),
    ("extra branch", fixture.replacingOccurrences(of: "</switch>", with: "<g/></switch>")),
    ("foreign namespace", fixture.replacingOccurrences(of: "http://www.w3.org/2000/svg", with: "urn:not-svg"))
] {
    let data = Data(input.utf8)
    check(svgDataForNativeRendering(data) == data, "Preserve \(name) byte-for-byte")
}
// Ensure XML namespace prefixes do not prevent recognition of the wrapper.
let prefixed = fixture.replacingOccurrences(of: "xmlns:x=", with: "xmlns:s=\"http://www.w3.org/2000/svg\" xmlns:x=")
    .replacingOccurrences(of: "<switch>", with: "<s:switch>")
    .replacingOccurrences(of: "</switch>", with: "</s:switch>")
check(normalizedPixels(prefixed) == expected, "Recognize prefixed SVG switch elements")
let localNamespace = fixture
    .replacingOccurrences(of: "<switch>", with: #"<switch xmlns:s="http://www.w3.org/2000/svg">"#)
    .replacingOccurrences(of: "<g ", with: "<s:g ")
    .replacingOccurrences(of: "</g>", with: "</s:g>")
check(normalizedPixels(localNamespace) == expected, "Keep the fallback's locally declared namespace")
for (encoding, name): (String.Encoding, String) in [(.utf16LittleEndian, "UTF-16LE"), (.utf16BigEndian, "UTF-16BE")] {
    let wideFixture = fixture.replacingOccurrences(of: "encoding=\"UTF-8\"", with: "encoding=\"\(name)\"")
    let data = wideFixture.data(using: encoding)!
    let normalized = svgDataForNativeRendering(data)
    check(normalized != data, "Wide-encoded SVG must not skip normalization")
    check(pixels(NSImage(data: normalized)!) == expected, "Keep rendering for wide-encoded SVG")
}
// A transparent image is valid and must remain transparent.
let empty = Data("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"512\" height=\"512\"/>".utf8)
check(svgDataForNativeRendering(empty) == empty, "Preserve intentionally empty SVG")
check(pixels(NSImage(data: empty)!).allSatisfy { $0 == 0 }, "Empty SVG stays transparent")

// MARK: Size

for (name, head) in [
    ("plain numbers", #"<svg xmlns="http://www.w3.org/2000/svg" width="320" height="200">"#),
    ("pixels", #"<svg xmlns="http://www.w3.org/2000/svg" width="320px" height="200px" viewBox="0 0 32 20">"#),
    ("viewBox alone", #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="10 20 320.5 200">"#),
    ("percentages", #"<svg xmlns="http://www.w3.org/2000/svg" width="100%" height="100%" viewBox="0,0,24,24">"#),
    ("prologue", "<?xml version='1.0'?><!-- <svg width=\"1\"> --><!DOCTYPE svg [<!ENTITY a \"<svg>\">]>\n<svg xmlns='http://www.w3.org/2000/svg' height='7' width='9'>")
] {
    let data = Data((head + "<path d=\"M0 0h5v5z\"/></svg>").utf8)
    check(SVGHeader.size(data) == NSImage(data: data)!.size, "Size from the root tag: \(name)")
}
check(SVGHeader.size(Data(#"<svg width="10mm" height="10mm"/>"#.utf8)) == nil, "Other units are left to AppKit")
for value in [Double.nan, .infinity, -.infinity, -5, 0, 0.2, 1e300] {
    let region = SVGRegion(wholeWidth: value, height: value)
    check((1...Int(SVGRegion.longestSide)).contains(region.width) && region.pixels > 0, "A side of \(value) pixels stays in range")
}

// MARK: Drawing

/// The pixels of a bitmap, as RGBA rows from the top.
struct Pixels {
    let width: Int, height: Int
    var bytes: [UInt8]

    init(_ image: CGImage) {
        width = image.width
        height = image.height
        bytes = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: SVGBitmap.colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    }

    /// The color at a share of the width and of the height, from the top left corner.
    func color(_ x: Double, _ y: Double) -> [UInt8] {
        let i = (min(height - 1, Int(y * Double(height))) * width + min(width - 1, Int(x * Double(width)))) * 4
        return Array(bytes[i..<(i + 4)])
    }

    func count(where test: ([UInt8]) -> Bool) -> Int {
        stride(from: 0, to: bytes.count, by: 4).reduce(0) { $0 + (test(Array(bytes[$1..<($1 + 4)])) ? 1 : 0) }
    }

    func crop(_ region: SVGRegion) -> [UInt8] {
        (region.y..<(region.y + region.height)).flatMap { bytes[(($0 * width + region.x) * 4)..<(($0 * width + region.x + region.width) * 4)] }
    }
}
func wait(_ limit: Double, until isDone: () -> Bool) {
    let end = Date().addingTimeInterval(limit)
    while !isDone() && Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.002)) }
}
func drawn(_ url: URL, _ region: SVGRegion) -> Pixels? {
    var result: SVGBitmap?, isDone = false
    SVGRenderer.render(SVGDocument.load(url)!, region, priority: .large) { result = $0; isDone = true }
    wait(20) { isDone }
    return result.flatMap { $0.makeImage() }.map(Pixels.init)
}
let shapes24 = (0..<24).map { "<circle cx=\"\($0 * 17 % 400)\" cy=\"\($0 * 31 % 300)\" r=\"\(20 + $0)\" fill=\"hsl(\($0 * 15),80%,50%)\" fill-opacity=\"0.7\"/>" }.joined()
let head43 = #"<svg xmlns="http://www.w3.org/2000/svg" width="400" height="300">"#
let plain = file("Forme", "\(head43)\(shapes24)</svg>")
let written = file("Forme e testo", "\(head43)\(shapes24)<text x=\"40\" y=\"200\" font-size=\"60\">Nami <tspan fill=\"#ff0000\">rosso</tspan></text></svg>")
let shadow = file("Ombra", "\(head43)<filter id=\"f\" x=\"-50%\" width=\"300%\"><feDropShadow dx=\"60\" dy=\"0\" stdDeviation=\"0\" flood-color=\"#00ff00\"/></filter><rect x=\"50\" y=\"50\" width=\"100\" height=\"100\" filter=\"url(#f)\"/></svg>")
check(SVGDocument.load(plain)!.engine == .appKit, "Shapes stay with AppKit")
check(SVGDocument.load(written)!.engine == .webKit && SVGDocument.load(shadow)!.engine == .webKit, "Text and drop shadows go to WebKit")
let part = SVGRegion(fullWidth: 1600, fullHeight: 1200, x: 330, y: 270, width: 700, height: 500)
for url in [plain, written] {
    let name = url.lastPathComponent
    let whole = drawn(url, SVGRegion(wholeWidth: 1600, height: 1200))!
    let detail = drawn(url, part)!
    check(whole.width == 1600 && whole.height == 1200 && detail.width == 700 && detail.height == 500, "Exact size: \(name)")
    let crop = whole.crop(part)
    let far = zip(crop, detail.bytes).filter { abs(Int($0) - Int($1)) > 8 }.count
    check(Double(far) / Double(crop.count) < 0.001, "The visible part is the same part of the whole drawing: \(name), \(far) channels differ")
}
check(drawn(written, SVGRegion(wholeWidth: 800, height: 600))!.count { $0[0] > 250 && $0[1] < 5 && $0[2] < 5 && $0[3] == 255 } > 500, "Keep the color of a <tspan>")
check(drawn(shadow, SVGRegion(wholeWidth: 400, height: 300))!.color(0.45, 0.35) == [0, 255, 0, 255], "Draw a drop shadow")

// AppKit refuses a file with a picture over 10 MB in it.
var noise = [UInt8](repeating: 255, count: 2000 * 1500 * 4)
var seed: UInt32 = 1
for i in noise.indices where i % 4 != 3 { seed = seed &* 1_664_525 &+ 1_013_904_223; noise[i] = UInt8(seed >> 24) }
let photo = CGContext(data: &noise, width: 2000, height: 1500, bitsPerComponent: 8, bytesPerRow: 8000, space: SVGBitmap.colorSpace,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.makeImage()!
let png = NSBitmapImageRep(cgImage: photo).representation(using: .png, properties: [:])!
check(png.count > 8_000_000, "The picture is large enough")
let large = file("Foto", "\(head43)<image width=\"400\" height=\"300\" href=\"data:image/png;base64,\(png.base64EncodedString())\"/></svg>")
check(drawn(large, SVGRegion(wholeWidth: 400, height: 300))!.count { $0[3] == 255 } == 120_000, "Draw a file with a large picture in it")

// MARK: Large view

let device = MTLCreateSystemDefaultDevice()!, metal = device.makeCommandQueue()!
/// A layer tree composited as the window server does, without a window.
func composite(_ layer: CALayer, _ size: CGSize) -> Pixels {
    let (width, height) = (Int(size.width), Int(size.height))
    let description = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
    description.usage = [.renderTarget, .shaderRead]
    description.storageMode = .shared
    let texture = device.makeTexture(descriptor: description)!
    let renderer = CARenderer(mtlTexture: texture, options: [kCARendererMetalCommandQueue: metal, kCARendererColorSpace: SVGBitmap.colorSpace])
    let owner = layer.superlayer, root = CALayer()
    root.frame = CGRect(origin: .zero, size: size)
    // The texture has its first row at the bottom of the layers
    root.setAffineTransform(CGAffineTransform(scaleX: 1, y: -1))
    layer.removeFromSuperlayer()
    root.addSublayer(layer)
    let top = CALayer()
    top.frame = root.frame
    top.addSublayer(root)
    renderer.layer = top
    renderer.bounds = top.frame
    CATransaction.flush()
    renderer.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
    renderer.addUpdate(renderer.bounds)
    renderer.render()
    renderer.endFrame()
    let buffer = metal.makeCommandBuffer()!
    buffer.commit()
    buffer.waitUntilCompleted()
    usleep(30_000)
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    texture.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
    renderer.layer = nil
    layer.removeFromSuperlayer()
    owner?.addSublayer(layer)
    return Pixels(CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: SVGBitmap.colorSpace,
                            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!.makeImage()!)
}
/// The corners from the top left, clockwise: r, g, b, y for the colors of the test drawing.
func corners(_ image: Pixels) -> String {
    [(0.1, 0.1), (0.9, 0.1), (0.9, 0.9), (0.1, 0.9)].map { x, y in
        switch image.color(x, y).map({ $0 > 128 }) {
        case [true, false, false, true]: return "r"
        case [false, true, false, true]: return "g"
        case [false, false, true, true]: return "b"
        case [true, true, false, true]: return "y"
        default: return "?"
        }
    }.joined()
}
let probe = CALayer(), upper = CALayer()
probe.frame = CGRect(x: 0, y: 0, width: 40, height: 40)
probe.backgroundColor = CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)
upper.frame = CGRect(x: 0, y: 20, width: 40, height: 20)
upper.backgroundColor = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
probe.addSublayer(upper)
check(corners(composite(probe, probe.frame.size)), is: "rrbb", "The composited picture is upright")

let quarters = #"<rect width="200" height="150" fill="red"/><rect x="200" width="200" height="150" fill="lime"/><rect x="200" y="150" width="200" height="150" fill="blue"/><rect y="150" width="200" height="150" fill="yellow"/>"#
let colored = file("Quadranti", "\(head43)\(quarters)</svg>")
let coloredText = file("Quadranti e testo", "\(head43)\(quarters)<text x=\"190\" y=\"150\" font-size=\"9\">a</text></svg>")
// Views build their layers only in a window; this one is never shown
let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
window.isReleasedWhenClosed = false
let clip = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 400))
clip.wantsLayer = true
window.contentView!.addSubview(clip)
let holder = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
holder.wantsLayer = true
clip.addSubview(holder)
let canvas = SVGCanvasView(frame: holder.bounds)
holder.addSubview(canvas)
/// The layers of the canvas that hold pixels: four pieces and the detail.
var canvasLayers: [CALayer] { canvas.layer!.sublayers![0].sublayers! }
// An Illustrator file is a PDF inside, and takes the same way
let illustrator = folder.appendingPathComponent("Quadranti.ai")
var page = CGRect(x: 0, y: 0, width: 400, height: 300)
let pdf = CGContext(illustrator as CFURL, mediaBox: &page, nil)!
pdf.beginPDFPage(nil)
for (x, y, red, green, blue) in [(0, 150, 1, 0, 0), (200, 150, 0, 1, 0), (200, 0, 0, 0, 1), (0, 0, 1, 1, 0)] as [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] {
    pdf.setFillColor(CGColor(srgbRed: red, green: green, blue: blue, alpha: 1))
    pdf.fill(CGRect(x: x, y: y, width: 200, height: 150))
}
pdf.endPDFPage()
pdf.closePDF()
check(SVGDocument.load(illustrator)?.engine == .appKit && SVGDocument.size(of: illustrator) == page.size, "Read an Illustrator file")
let thumbnail = SVGRenderer.thumbnail(of: colored, size: nil)!
check(thumbnail.size == NSSize(width: 400, height: 300) && thumbnail.representations[0] is NSBitmapImageRep, "A thumbnail is a bitmap with the size of the file")
for url in [colored, coloredText, illustrator] {
    let name = url.lastPathComponent
    for (turns, isMirrored, expected) in [(0, false, "rgby"), (1, false, "yrgb"), (2, false, "byrg"), (3, false, "gbyr"),
                                          (0, true, "gryb"), (1, true, "rybg")] {
        holder.frame = turns % 2 == 1 ? NSRect(x: 0, y: 0, width: 300, height: 400) : NSRect(x: 0, y: 0, width: 400, height: 300)
        canvas.show(url, quarterTurns: turns, isMirrored: isMirrored, placeholder: thumbnail, isReloading: true)
        window.displayIfNeeded()
        check(corners(composite(holder.layer!, holder.frame.size)), is: expected, "Placeholder with \(turns) turns\(isMirrored ? ", mirrored" : ""): \(name)")
        wait(10) { canvasLayers[0].contents is IOSurface }
        check(canvasLayers[0].contents is IOSurface, "The drawing takes the place of the thumbnail: \(name)")
        check(corners(composite(holder.layer!, holder.frame.size)), is: expected, "Drawing with \(turns) turns\(isMirrored ? ", mirrored" : ""): \(name)")
        let exported = canvas.image!
        check(exported.size == holder.frame.size, "The image handed to the other tools has the size of the turned file")
        check(corners(Pixels(exported.cgImage(forProposedRect: nil, context: nil, hints: nil)!)), is: expected, "The image handed to the other tools is turned alike: \(name)")
    }
    // Zoom far in around a point: at once on the main thread, then sharp in the visible part only
    holder.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
    canvas.show(url, quarterTurns: 0, isMirrored: false, placeholder: nil, isReloading: false)
    var slowest = 0.0
    for _ in 0..<30 {
        let start = CACurrentMediaTime()
        holder.frame = NSRect(x: 200 - (200 - holder.frame.minX) * 1.15, y: 150 - (150 - holder.frame.minY) * 1.15,
                              width: holder.frame.width * 1.15, height: holder.frame.height * 1.15)
        canvas.imageViewDidMove()
        CATransaction.flush()
        slowest = max(slowest, CACurrentMediaTime() - start)
        RunLoop.main.run(until: Date().addingTimeInterval(0.004))
    }
    check(slowest < 0.016, String(format: "A step of the zoom fits in a frame: %.1f ms", slowest * 1000))
    wait(10) { canvasLayers[4].contents is IOSurface && !canvasLayers[4].isHidden }
    guard let surface = canvasLayers[4].contents as? IOSurface else { preconditionFailure("No sharp part after the zoom: \(name)") }
    check(surface.width < 3000 && surface.height < 3000, "Only the visible part is drawn: \(surface.width) x \(surface.height)")
    let near = composite(clip.layer!, clip.frame.size)
    check(corners(near), is: "rgby", "The sharp part lies where the drawing has it: \(name)")
    let edge = (0..<400).filter { let c = near.bytes[((60 * 400 + $0) * 4)..<((60 * 400 + $0) * 4 + 4)].map { Int($0) }; return min(c[0], c[1]) > 20 }.count
    check(edge <= 2, "Edges are sharp after the zoom: \(edge) mixed pixels, \(name)")
}
canvas.clear()
check(canvas.isHidden && canvas.image == nil && canvasLayers.allSatisfy { $0.contents == nil }, "The canvas lets everything go")

// MARK: Quick Look

for (name, root, size) in [
    ("an icon is enlarged", #"width="24" height="24""#, CGSize(width: 640, height: 640)),
    ("viewBox alone", #"viewBox="0 0 24 12""#, CGSize(width: 640, height: 320)),
    ("millimeters", #"width="210mm" height="297mm" viewBox="0 0 2100 2970""#, CGSize(width: 453, height: 640)),
    ("em, with an e that is no exponent", #"width="10em" height="5em""#, CGSize(width: 640, height: 320)),
    ("exponents", #"width="1e2" height="2e2""#, CGSize(width: 320, height: 640)),
    ("percentages", #"width="100%" height="100%" viewBox="5 5 300 100""#, CGSize(width: 640, height: 213)),
    ("a size between the two limits stays", #"width="900" height="700""#, CGSize(width: 900, height: 700)),
    ("a large drawing fits the screen", #"width="3000" height="2000""#, CGSize(width: 1200, height: 800)),
    ("a tall one too", #"width="1000" height="5000""#, CGSize(width: 160, height: 800)),
    ("no size at all", "", CGSize(width: 640, height: 640)),
    ("nonsense", #"width="-3" height="0" viewBox="a b""#, CGSize(width: 640, height: 640))
] {
    let data = Data("<svg xmlns=\"http://www.w3.org/2000/svg\" \(root)></svg>".utf8)
    check(SVGPreviewPage.size(for: data), is: size, "The size of the preview, \(name)")
}

let packed = folder.appendingPathComponent("Compresso.svg")
try Data(contentsOf: plain).write(to: packed)
let gzip = Process()
gzip.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
gzip.arguments = [packed.path]
try gzip.run()
gzip.waitUntilExit()
let compressed = try Data(contentsOf: packed.appendingPathExtension("gz"))
check(SVGPreviewPage.unpacked(compressed) == (try! Data(contentsOf: plain)), "Unpack an .svgz")
check(SVGPreviewPage.unpacked(compressed.prefix(30)) == compressed.prefix(30) && SVGPreviewPage.unpacked(Data(fixture.utf8)) == Data(fixture.utf8), "Leave damaged and ordinary files as they are")

/// Stands in for Quick Look: the page asks it for the drawing.
final class PreviewHost: NSObject, WKURLSchemeHandler, WKNavigationDelegate {
    var data = Data()
    var isLoaded = false
    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        task.didReceive(URLResponse(url: task.request.url!, mimeType: "image/svg+xml", expectedContentLength: data.count, textEncodingName: nil))
        task.didReceive(data)
        task.didFinish()
    }
    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { isLoaded = true }
}
/// The page at the size it asks for, and whether it needs scroll bars.
func preview(_ svg: String) -> (image: Pixels, scrolls: Bool) {
    let host = PreviewHost(), configuration = WKWebViewConfiguration()
    host.data = Data(svg.utf8)
    configuration.setURLSchemeHandler(host, forURLScheme: "cid")
    let view = WKWebView(frame: CGRect(origin: .zero, size: SVGPreviewPage.size(for: host.data)), configuration: configuration)
    view.navigationDelegate = host
    view.loadHTMLString(SVGPreviewPage.html, baseURL: URL(string: "cid:page"))
    wait(10) { host.isLoaded }
    var scrolls: Bool?, image: NSImage?
    view.evaluateJavaScript("document.documentElement.scrollWidth>innerWidth||document.documentElement.scrollHeight>innerHeight") { answer, _ in scrolls = answer as? Bool }
    view.takeSnapshot(with: nil) { snapshot, _ in image = snapshot }
    wait(10) { scrolls != nil && image != nil }
    return (Pixels(image!.cgImage(forProposedRect: nil, context: nil, hints: nil)!), scrolls!)
}
for (name, root) in [("no viewBox", #"width="40" height="30""#), ("viewBox alone", #"viewBox="0 0 40 30""#), ("larger than the screen", #"width="4000" height="3000" viewBox="0 0 40 30""#)] {
    let shown = preview("<svg xmlns=\"http://www.w3.org/2000/svg\" \(root)><rect width=\"20\" height=\"15\" fill=\"red\"/><rect x=\"20\" width=\"20\" height=\"15\" fill=\"lime\"/><rect x=\"20\" y=\"15\" width=\"20\" height=\"15\" fill=\"blue\"/><rect y=\"15\" width=\"20\" height=\"15\" fill=\"yellow\"/><rect x=\"60\" width=\"40\" height=\"30\"/></svg>")
    check(corners(shown.image), is: "rgby", "The first artboard fills the preview, \(name)")
    check(!shown.scrolls, "The preview has no scroll bars, \(name)")
}
let ground = preview("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"24\" height=\"24\"/>").image
let grays = Set(stride(from: 0, to: ground.bytes.count, by: 4).map { ground.bytes[$0] })
check(grays.allSatisfy { (0x80...0xB0).contains($0) } && grays.count >= 2, "Black and white both show on the checkerboard")

// MARK: Files too heavy to draw

func footprint() -> Int {
    var info = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / 4)
    _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
    return Int(info.phys_footprint) / 1_048_576
}
/// Ten million copies of a square, written in two kilobytes.
let copies = (1...7).map { level in "<g id=\"a\(level)\">" + (0..<10).map { "<use href=\"#a\(level - 1)\" x=\"\($0 * level)\"/>" }.joined() + "</g>" }.joined()
let endless = "\(head43)<defs><g id=\"a0\"><path d=\"M0 0h9v9z\"/></g>\(copies)</defs><use href=\"#a7\"/>"
let heavy = [file("Pesante 1", endless + "</svg>"), file("Pesante 2", endless + "<text y=\"50\">a</text></svg>")]
let sprites = file("Copie", "\(head43)<defs><g id=\"a\"><rect width=\"9\" height=\"9\"/></g></defs>" + (0..<500).map { "<use href=\"#a\" x=\"\($0 % 40 * 10)\" y=\"\($0 / 40 * 10)\"/>" }.joined() + "</svg>")
check(heavy.allSatisfy { SVGDocument.load($0)!.isTooLargeForAppKit }, "Copies that multiply are recognized")
check(!SVGDocument.load(sprites)!.isTooLargeForAppKit && SVGDocument.load(sprites)!.engine == .appKit, "Ordinary copies stay with AppKit")
let before = footprint()
var answers: [String: (image: NSImage?, seconds: Double)] = [:]
var late: [String: NSImage] = [:]
let observer = NotificationCenter.default.addObserver(forName: SVGRenderer.thumbnailDidRender, object: nil, queue: nil) { note in
    late[(note.object as! URL).lastPathComponent] = note.userInfo![SVGRenderer.imageKey] as? NSImage
}
func askThumbnail(_ url: URL) {
    let start = CACurrentMediaTime()
    DispatchQueue.global(qos: .userInitiated).async {
        let image = SVGRenderer.thumbnail(of: url, size: nil)
        DispatchQueue.main.async { answers[url.lastPathComponent] = (image, CACurrentMediaTime() - start) }
    }
}
for url in heavy { askThumbnail(url) }
wait(0.5) { false }
// Both background web views are taken: a file for AppKit does not notice, a file for WebKit gets
// a draft and is drawn as soon as one is free, and the large view has a web view of its own.
let other = file("Altro testo", "\(head43)<text x=\"40\" y=\"200\" font-size=\"60\">Altro</text></svg>")
askThumbnail(sprites)
askThumbnail(other)
let start = CACurrentMediaTime()
check(drawn(written, SVGRegion(wholeWidth: 1000, height: 750)) != nil && CACurrentMediaTime() - start < 1.5, "The large view does not wait for heavy thumbnails")
wait(8) { answers.count == 4 }
check(answers.count == 4, "No thumbnail blocks the grid")
check(answers[sprites.lastPathComponent]!.seconds < 1 && answers[sprites.lastPathComponent]!.image != nil, "A light file does not wait for the heavy ones")
check(answers[other.lastPathComponent]!.image is SVGDraftImage, "A file for WebKit gets a draft in the meantime")
check(heavy.allSatisfy { answers[$0.lastPathComponent]!.image == nil && answers[$0.lastPathComponent]!.seconds < 4 }, "A file that cannot be drawn gives up")
wait(15) { late[other.lastPathComponent] != nil }
check(late[other.lastPathComponent] != nil && !(late[other.lastPathComponent] is SVGDraftImage), "The draft is replaced by WebKit's drawing")
check(footprint() - before < 400, "Heavy files take no memory in the app: \(footprint() - before) MB")
NotificationCenter.default.removeObserver(observer)

// A file saved again is read again
let changing = file("Che cambia", "\(head43)<rect width=\"400\" height=\"300\" fill=\"#f00\"/></svg>")
check(drawn(changing, SVGRegion(wholeWidth: 40, height: 30))!.color(0.5, 0.5) == [255, 0, 0, 255], "Read the file")
_ = file("Che cambia", "\(head43)<rect width=\"400\" height=\"300\" fill=\"#0000ff\"/></svg>")
check(drawn(changing, SVGRegion(wholeWidth: 40, height: 30))!.color(0.5, 0.5) == [0, 0, 255, 255], "Read the file again once saved")

try? FileManager.default.removeItem(at: folder)
print("SVG rendering regression: \(checks) checks passed")
