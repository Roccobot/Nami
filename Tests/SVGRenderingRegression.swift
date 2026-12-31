// Run with: python3 Tests/run_svg_rendering_regression.py
import Cocoa
import Metal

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
    check(SVGDocument.headerSize(data) == NSImage(data: data)!.size, "Size from the root tag: \(name)")
}
for width in ["10mm", "2.5cm", "1in", "10pt", "10pc", "10em", "1.5ex", "10rem", "40Q", "10vw", "10 MM", "+7", ".5in", "1e2", "1.2E1mm", "-5", "-5mm", "0", "50%", "33.3 %", "150%", "0%", "-50%"] {
    let data = Data("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(width)\" height=\"30\" viewBox=\"0 0 80 60\"><path d=\"M0 0h5v5z\"/></svg>".utf8)
    let (read, native) = (SVGDocument.headerSize(data), NSImage(data: data)!.size)
    check(read != nil && abs(read!.width - native.width) < 0.01 && abs(read!.height - native.height) < 0.01, "Width of \(width) as NSImage: \(String(describing: read)) instead of \(native)")
}
check(SVGDocument.headerSize(Data(#"<svg width="wide" height="10"/>"#.utf8)) == nil, "A width that is no length is left to AppKit")
for side in ["1e-20", "1e30", "0", "nan", "1e400"] {
    let url = file("Lato \(side)", "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(side)\" height=\"\(side)\"><path d=\"M0 0h40v30z\"/></svg>")
    let size = SVGDocument.size(of: url)
    check(size.map { (0.001...10_000_000).contains($0.width) && (0.001...10_000_000).contains($0.height) } ?? true, "A side of \(side) gives a size that can be drawn, or none: \(String(describing: size))")
    _ = SVGRenderer.thumbnail(of: url, size: nil)
}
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
let small = SVGRenderer.thumbnail(of: colored, size: NSSize(width: 100, height: 75))!, wide = SVGRenderer.thumbnail(of: colored, size: NSSize(width: 500, height: 375))!
check(SVGRenderer.isLargeEnough(small, for: NSSize(width: 100, height: 75)) && !SVGRenderer.isLargeEnough(small, for: NSSize(width: 500, height: 375)) && SVGRenderer.isLargeEnough(wide, for: NSSize(width: 500, height: 375)), "A thumbnail is made again for larger cells")
check(SVGRenderer.isBetter(wide, than: small) && !SVGRenderer.isBetter(small, than: wide) && SVGRenderer.isBetter(small, than: nil), "The larger thumbnail stays")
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
// Turned over while zoomed, the part on screen is another one and is drawn again
holder.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
canvas.show(plain, quarterTurns: 0, isMirrored: false, placeholder: nil, isReloading: false)
wait(10) { canvasLayers[0].contents is IOSurface }
holder.frame = NSRect(x: 0, y: 0, width: 12_000, height: 9_000)
canvas.imageViewDidMove()
wait(10) { canvasLayers[4].contents is IOSurface && !canvasLayers[4].isHidden }
let first = canvasLayers[4].contents as! IOSurface
canvas.setMirrored(true)
wait(10) { (canvasLayers[4].contents as! IOSurface) !== first }
check((canvasLayers[4].contents as! IOSurface) !== first, "A zoomed drawing is drawn again when it is mirrored")
// Nothing is drawn for a view that is closed, and opening it again draws the file
holder.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
holder.isHidden = true
let unseen = file("Mai visto", "\(head43)\(quarters)</svg>")
canvas.show(unseen, quarterTurns: 0, isMirrored: false, placeholder: nil, isReloading: false)
wait(0.6) { false }
check(canvasLayers[0].contents == nil && SVGRenderer.base(of: SVGDocument.load(unseen)!) == nil, "Nothing is drawn for a hidden view")
holder.isHidden = false
wait(5) { canvasLayers[0].contents is IOSurface }
check(corners(composite(holder.layer!, holder.frame.size)), is: "rgby", "The drawing comes when the view is shown")
// A drawing refused because an older one of the same file never ends is asked again
let blocked = file("Occupato", "\(head43)\(quarters)</svg>")
let blockedDocument = SVGDocument.load(blocked)!
SVGDocument.longestDrawing = 0.1
let ticket = blockedDocument.beginDrawing()!
usleep(150_000)
check(blockedDocument.isBusy && blockedDocument.beginDrawing() == nil, "A file that keeps AppKit busy is left alone")
canvas.show(blocked, quarterTurns: 0, isMirrored: false, placeholder: nil, isReloading: false)
wait(1.5) { false }
check(!(canvasLayers[0].contents is IOSurface), "Nothing to show in the meantime")
blockedDocument.endDrawing(ticket)
SVGDocument.longestDrawing = 10
wait(3) { canvasLayers[0].contents is IOSurface }
check(corners(composite(holder.layer!, holder.frame.size)), is: "rgby", "The drawing comes as soon as the file is free")
// The copies made to draw a file in parallel stay only while a large view shows it
let copied = file("Copie del disegno", "\(head43)\(quarters)<circle r=\"9\"/></svg>")
let copiedDocument = SVGDocument.load(copied)!
/// Three threads draw the file at once, and give back their copies.
func borrowThree() { _ = copiedDocument.withRepresentation { _ in copiedDocument.withRepresentation { _ in copiedDocument.withRepresentation { _ in } } } }
func keptCopies() -> Int { (Mirror(reflecting: copiedDocument).children.first { $0.label == "idleReps" }!.value as! [NSImageRep]).count }
func showCopied() {
    canvas.show(copied, quarterTurns: 0, isMirrored: false, placeholder: nil, isReloading: false)
    wait(5) { canvasLayers[0].contents is IOSurface }
    wait(0.3) { false }
    borrowThree()
}
borrowThree()
check(keptCopies(), is: 1, "One copy is enough for a file that no large view shows")
showCopied()
check(keptCopies() >= 3, "The large view keeps the copies of its file: \(keptCopies())")
holder.isHidden = true
wait(0.5) { false }
check(keptCopies(), is: 1, "The copies are freed when the large view is closed")
holder.isHidden = false
showCopied()
check(keptCopies() >= 3, "The copies are kept again when it is opened: \(keptCopies())")
canvas.show(colored, quarterTurns: 0, isMirrored: false, placeholder: nil, isReloading: false)
wait(0.5) { false }
check(keptCopies(), is: 1, "The copies are freed when another file is shown")
canvas.clear()
check(canvas.isHidden && canvas.image == nil && canvasLayers.allSatisfy { $0.contents == nil }, "The canvas lets everything go")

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
// The limit is for what the copies add: AppKit reads a long file without them
SVGDocument.maxElements = 1000
let long = SVGDocument.load(file("Lungo", head43 + String(repeating: "<path d=\"M0 0h1v1z\"/>", count: 1500) + "</svg>"))!
let multiplied = SVGDocument.load(file("Lungo con copie", "\(head43)<g id=\"a\">" + String(repeating: "<path d=\"M0 0h1v1z\"/>", count: 600) + "</g><use href=\"#a\"/></svg>"))!
SVGDocument.maxElements = 1_000_000
check(long.engine == .appKit && !long.isTooLargeForAppKit, "A long file without copies stays with AppKit")
check(multiplied.engine == .webKit && multiplied.isTooLargeForAppKit, "The same limit holds for a file with copies")
// Copies of copies one inside the other, read on a thread with a small stack
let chain = file("Catena", "\(head43)<g id=\"n0\"><path d=\"M0 0h9v9z\"/></g>" + (1...50_000).map { "<g id=\"n\($0)\"><use href=\"#n\($0 - 1)\"/></g>" }.joined() + "</svg>")
var chainIsRead = false
DispatchQueue.global(qos: .utility).async {
    let document = SVGDocument.load(chain)
    DispatchQueue.main.async { chainIsRead = document?.isTooLargeForAppKit == true }
}
wait(10) { chainIsRead }
check(chainIsRead, "A long chain of copies goes to WebKit")
check(SVGDocument.load(plain)!.maxCopies, is: 8, "A light file may be parsed by several threads")
let many = file("Tanti elementi", head43 + String(repeating: "<path d=\"M0 0h1v1z\"/>", count: 300_000) + "</svg>")
check(SVGDocument.load(many)!.maxCopies, is: 1, "A file with many elements is parsed once")
let before = footprint()
var answers: [String: (image: NSImage?, seconds: Double)] = [:]
var late: [String: NSImage] = [:]
let observer = NotificationCenter.default.addObserver(forName: SVGRenderer.thumbnailDidRender, object: nil, queue: nil) { note in
    late[(note.object as! URL).lastPathComponent] = note.userInfo![SVGRenderer.imageKey] as? NSImage
}
func askThumbnail(_ url: URL, listedAs alias: URL? = nil) {
    let start = CACurrentMediaTime()
    DispatchQueue.global(qos: .userInitiated).async {
        let image = SVGRenderer.thumbnail(of: url, size: nil, listedAs: alias)
        DispatchQueue.main.async { answers[url.lastPathComponent] = (image, CACurrentMediaTime() - start) }
    }
}
for url in heavy { askThumbnail(url) }
wait(0.5) { false }
// Both background web views are taken: a file for AppKit does not notice, a file for WebKit gets
// a draft and is drawn as soon as one is free, and the large view has a web view of its own.
let other = file("Altro testo", "\(head43)<text x=\"40\" y=\"200\" font-size=\"60\">Altro</text></svg>")
let linked = file("Collegato", "\(head43)<text x=\"40\" y=\"200\" font-size=\"60\">Alias</text></svg>")
let alias = folder.appendingPathComponent("Alias di Collegato")
askThumbnail(sprites)
askThumbnail(other)
askThumbnail(linked, listedAs: alias)
let start = CACurrentMediaTime()
check(drawn(written, SVGRegion(wholeWidth: 1000, height: 750)) != nil && CACurrentMediaTime() - start < 1.5, "The large view does not wait for heavy thumbnails")
wait(8) { answers.count == 5 }
check(answers.count == 5, "No thumbnail blocks the grid")
check(answers[sprites.lastPathComponent]!.seconds < 1 && answers[sprites.lastPathComponent]!.image != nil, "A light file does not wait for the heavy ones")
check(answers[other.lastPathComponent]!.image is SVGDraftImage, "A file for WebKit gets a draft in the meantime")
check(heavy.allSatisfy { answers[$0.lastPathComponent]!.image == nil && answers[$0.lastPathComponent]!.seconds < 4 }, "A file that cannot be drawn gives up")
wait(15) { late[other.lastPathComponent] != nil }
check(late[other.lastPathComponent] != nil && !(late[other.lastPathComponent] is SVGDraftImage), "The draft is replaced by WebKit's drawing")
wait(5) { late[alias.lastPathComponent] != nil }
check(late[alias.lastPathComponent] != nil && late[linked.lastPathComponent] == nil, "A late thumbnail has the name of the alias")
check(SVGRenderer.isBetter(late[other.lastPathComponent]!, than: answers[other.lastPathComponent]!.image), "WebKit's drawing takes the place of the draft")
check(!SVGRenderer.isBetter(answers[other.lastPathComponent]!.image!, than: late[other.lastPathComponent]!), "A draft does not take the place of WebKit's drawing")
check(footprint() - before < 400, "Heavy files take no memory in the app: \(footprint() - before) MB")
NotificationCenter.default.removeObserver(observer)

// With an arrow key held down only the last files asked for are drawn in advance
let passed = (0..<60).map { file("Vicino \($0)", "\(head43)\(shapes24)<circle r=\"\($0)\"/></svg>") }
for url in passed { SVGRenderer.preload(url, within: CGSize(width: 1600, height: 1200)) }
func isPreloaded(_ url: URL) -> Bool { SVGDocument.cached(url).map { SVGRenderer.base(of: $0) != nil } ?? false }
wait(10) { passed.suffix(8).allSatisfy(isPreloaded) }
check(passed.suffix(8).allSatisfy(isPreloaded), "The last neighbors are drawn in advance")
check(passed.dropLast(8).filter(isPreloaded).count < 20, "The files already passed are not: \(passed.dropLast(8).filter(isPreloaded).count)")

// A file saved again is read again
let changing = file("Che cambia", "\(head43)<rect width=\"400\" height=\"300\" fill=\"#f00\"/></svg>")
check(drawn(changing, SVGRegion(wholeWidth: 40, height: 30))!.color(0.5, 0.5) == [255, 0, 0, 255], "Read the file")
_ = file("Che cambia", "\(head43)<rect width=\"400\" height=\"300\" fill=\"#0000ff\"/></svg>")
check(drawn(changing, SVGRegion(wholeWidth: 40, height: 30))!.color(0.5, 0.5) == [0, 0, 255, 255], "Read the file again once saved")

// The name of the artboard, as each program writes it
func artboard(_ root: String, _ content: String = "") -> String? {
    ArtboardName.read(Data("<?xml version=\"1.0\"?><!-- Generator -->\n<svg xmlns=\"http://www.w3.org/2000/svg\" \(root)>\(content)<path d=\"M0 0h1v1z\"/></svg>".utf8))
}
let inkscape = "xmlns:inkscape=\"http://www.inkscape.org/namespaces/inkscape\" xmlns:sodipodi=\"http://sodipodi.sourceforge.net/DTD/sodipodi-0.dtd\" id=\"svg1\""
func pages(_ content: String) -> String { "<sodipodi:namedview id=\"namedview1\">\(content)</sodipodi:namedview>" }
check(artboard("viewBox=\"0 0 10 10\"", "<title>Copertina</title><g><title>Un livello</title></g>"), is: "Copertina", "Sketch and Illustrator: the title of the root")
check(artboard("id=\"Layer_1\" data-name=\"Layer 1\"", "<title>256</title>"), is: "256", "Illustrator: the title before the name of the layer")
check(artboard("id=\"b\" data-name=\"Luna &amp; onda\""), is: "Luna & onda", "Illustrator: a layer with a name of its own")
check(artboard("id=\"Luna_x5F_e_x5F_onda_x26_sole\""), is: "Luna_e_onda&sole", "Illustrator: the id, with its codes read")
check(artboard("id=\"ps_x5F_app.svg\""), is: "ps_app", "Illustrator: the id made from the name of a file")
check(artboard("aria-label=\"Marchio\" id=\"svg1\""), is: "Marchio", "The aria-label of the root")
check(artboard(inkscape, "<title>Titolo del documento</title>" + pages("<inkscape:page id=\"page1\" inkscape:label=\"Fronte\"/><inkscape:page id=\"page2\" inkscape:label=\"Retro\"/>")), is: "Fronte",
      "Inkscape: the label of the first page before the title")
check(artboard(inkscape, "<title>Biglietto</title>" + pages("<inkscape:page id=\"page1\"/><inkscape:page id=\"page2\" inkscape:label=\"Retro\"/>")), is: "Biglietto",
      "Inkscape: the title when the first page has no label")
check(artboard("", "<defs/><g id=\"a\"/><title>  Due\n   righe </title>"), is: "Due righe", "A title after other elements, on one line")
check(artboard("", "<title><![CDATA[A < B]]></title>"), is: "A < B", "A title written as CDATA")
check(artboard("id=\"marchio-2026\""), is: "marchio-2026", "An id that is a name")
check(artboard("", "<g><title>Un livello</title></g>"), is: nil, "The title of a group is not the one of the artboard")
check(artboard("viewBox=\"0 0 10 10\""), is: nil, "No name at all")
check(ArtboardName.read(Data("<html><title>Pagina web</title></html>".utf8)), is: nil, "A file that is not an SVG")
check(ArtboardName.read(Data()), is: nil, "An Illustrator file, which is not read as text")
check(ArtboardName.read("<svg xmlns=\"http://www.w3.org/2000/svg\"><title>Wide</title></svg>".data(using: .utf16)!), is: "Wide", "A file in UTF-16")
for name in ["Artboard 1", "Artboard 3 copy 2", "Artboard Copy", "Artboard 1@2x", "Tavola da disegno 1", "Tavola_da_disegno_1_copia", "Senza titolo-1", "Untitled", "Untitled-3.svg",
             "unnamed", "senza nome", "Layer 1", "Livello_1", "Page 1", "Frame 12", "Zeichenfläche 1", "Plan de travail 2", "01 Artboard", "-", " "] {
    check(artboard("", "<title>\(name)</title>"), is: nil, "A name given by the program shows nothing: \(name)")
}
check(artboard("id=\"onda\"", "<title>Artboard 1</title>"), is: nil, "The name of a layer does not take the place of a generic one")
for id in ["Layer_1", "Livello_1", "Layer_1_1_", "svg1", "SVGRoot", "Artboard", "Tavola_da_disegno_1", "Isolation_Mode", "icons", "I_C_O_N_S", "content", "b",
           "uuid-3f2a", "3f2a8c1e-77aa-4b0c-9d1e-0123456789ab"] {
    check(artboard("id=\"\(id)\""), is: nil, "An id given by the program shows nothing: \(id)")
}
check(artboard("id=\"a\" data-name=\"Livello 1\""), is: nil, "A generic layer does not leave its place to a shortened id")
let titled = file("Con nome", "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 400 300\"><title>Con nome vero</title><rect width=\"400\" height=\"300\"/></svg>")
check(SVGDocument.load(titled)!.artboardName, is: "Con nome vero", "The document has the name")
let namedCanvas = SVGCanvasView(frame: CGRect(x: 0, y: 0, width: 200, height: 150))
var hasAnswered = false
namedCanvas.onContentChange = { if namedCanvas.artboardName != nil { hasAnswered = true } }
namedCanvas.show(titled, quarterTurns: 0, isMirrored: false, placeholder: nil, isReloading: false)
wait(5) { hasAnswered }
check(hasAnswered && namedCanvas.artboardName == "Con nome vero", "The view of the drawing tells when the name is known")
namedCanvas.clear()
check(namedCanvas.artboardName, is: nil, "No name is left for the next image")

// Where the name goes: the y axis is upwards
let nameRoom = CGRect(x: 0, y: 0, width: 1000, height: 700)
func tag(_ artboard: CGRect, width: CGFloat = 120, taken: [CGRect] = []) -> CGRect? { ArtboardNameView.frame(width: width, above: artboard, in: nameRoom, taken: taken) }
let height = ArtboardNameView.height, gap = ArtboardNameView.gap, margin = ArtboardNameView.margin
check(tag(CGRect(x: 200, y: 100, width: 600, height: 400)), is: CGRect(x: 200, y: 500 + gap, width: 120, height: height), "Above the top left corner, outside the artboard")
check(tag(CGRect(x: 200, y: 100, width: 60, height: 40)), is: CGRect(x: 200, y: 140 + gap, width: 120, height: height), "The same size for a small artboard")
check(tag(CGRect(x: 0, y: 100, width: 1000, height: 400))?.minX, is: margin, "A margin on an artboard as wide as the view")
check(tag(CGRect(x: -50, y: 100, width: 1100, height: 400))?.minX, is: margin - 50, "It goes out of the view with its corner")
check(tag(CGRect(x: -500, y: 100, width: 1500, height: 400)), is: nil, "Not there once the corner is far on the left")
check(tag(CGRect(x: 200, y: 0, width: 600, height: 700)), is: nil, "No room above an artboard as tall as the view")
check(tag(CGRect(x: 200, y: 0, width: 600, height: 700 - gap - height - margin)) != nil && tag(CGRect(x: 200, y: 0, width: 600, height: 701 - gap - height - margin)) == nil, "The least room it needs")
check(tag(CGRect(x: 200, y: -900, width: 600, height: 800)), is: nil, "Not there for an artboard below the view")
check(tag(CGRect(x: 920, y: 100, width: 600, height: 400))?.width, is: 80 - margin, "Cut before the right edge")
check(tag(CGRect(x: 970, y: 100, width: 600, height: 400)), is: nil, "Not there when it would be cut to nothing")
check(tag(CGRect(x: 10, y: 0, width: 600, height: 660), taken: [CGRect(x: 15, y: 657, width: 90, height: 28)]), is: nil, "Not over the stars of the rating")

// Files that keep AppKit busy for seconds have a queue of their own: last, because they go on drawing
let gradient = "<defs><radialGradient id=\"g\"><stop offset=\"0\" stop-color=\"red\"/><stop offset=\"1\" stop-color=\"blue\" stop-opacity=\".1\"/></radialGradient></defs>"
let slow = head43 + gradient + (0..<10_000).map { "<circle cx=\"\($0 % 400)\" cy=\"\($0 % 300)\" r=\"400\" fill=\"url(#g)\"/>" }.joined() + "</svg>"
let slowFiles = (0..<ProcessInfo.processInfo.activeProcessorCount).map { file("Lento \($0)", slow) }
let simpleFiles = (0..<8).map { file("Semplice \($0)", "\(head43)\(quarters)<circle r=\"\($0)\"/></svg>") }
check(SVGDocument.load(slowFiles[0])!.isHeavy && !SVGDocument.load(simpleFiles[0])!.isHeavy, "Heavy files are told from simple ones")
answers = [:]
for url in slowFiles { askThumbnail(url) }
wait(1) { false }
for url in simpleFiles { askThumbnail(url) }
wait(5) { simpleFiles.allSatisfy { answers[$0.lastPathComponent] != nil } }
let longest = simpleFiles.map { answers[$0.lastPathComponent]?.image == nil ? 99 : answers[$0.lastPathComponent]!.seconds }.max()!
check(longest < 2, String(format: "Simple files do not wait for the heavy ones: %.1f s", longest))
check(slowFiles.contains { answers[$0.lastPathComponent] == nil }, "The heavy files were still drawing")

try? FileManager.default.removeItem(at: folder)
print("SVG rendering regression: \(checks) checks passed")
