import XCTest
import CoreGraphics
import ImageIO
@testable import NamiAnnotateCore

enum Sample {
    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    /// A picture made here: a sky, a sea and stripes, which show a blur well.
    static func photo(_ width: Int, _ height: Int, space: CGColorSpace = sRGB, deep: Bool = false, hole: Bool = false) -> CGImage {
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | (deep ? CGBitmapInfo.byteOrder16Little.rawValue : 0)
        let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: deep ? 16 : 8, bytesPerRow: 0, space: space, bitmapInfo: info)!
        let w = CGFloat(width), h = CGFloat(height)
        let colors = [Ink(0x143647), Ink(0x6F8D92), Ink(0xF0C08A), Ink(0x28506B)].map { $0.color() }
        let gradient = CGGradient(colorsSpace: sRGB, colors: colors as CFArray, locations: [0, 0.45, 0.5, 1])!
        c.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: h), options: [])
        c.setFillColor(Ink(0xF4EAD9).color())
        for i in 0..<8 { c.fill(CGRect(x: w * (0.05 + CGFloat(i) * 0.03), y: h * 0.1, width: w * 0.012, height: h * 0.3)) }
        if hole { c.clear(CGRect(x: w * 0.4, y: h * 0.3, width: w * 0.3, height: h * 0.4)) }
        return c.makeImage()!
    }

    static func mark(_ kind: Mark.Kind, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, words: String = "", _ change: (inout Look) -> Void = { _ in }) -> Mark {
        var m = Mark(kind, look: .standard(kind.family), center: CGPoint(x: x, y: y), size: CGSize(width: w, height: h), words: words)
        change(&m.look)
        m.settle()
        return m
    }

    /// A few marks of several kinds, as on a real photo.
    static func marks() -> [Mark] {
        var arrow = Mark(.arrow, look: .standard(.shape), points: [CGPoint(x: 0.623, y: 0.175), CGPoint(x: 0.45, y: 0.224)])
        arrow.bend = CGPoint(x: 0.523, y: 0.176)
        arrow.look.width = 0.008
        let line = Mark(.line, look: .standard(.shape), points: [CGPoint(x: 0.1, y: 0.08), CGPoint(x: 0.35, y: 0.12)])
        let free = Mark(.freehand, look: .standard(.shape), points: (0...40).map { CGPoint(x: 0.1 + CGFloat($0) * 0.006, y: 0.25 + 0.03 * sin(CGFloat($0) / 4)) })
        return [line, free,
                mark(.ellipse, 0.72, 0.267, 0.14, 0.14) { $0.width = 0.005; $0.isDashed = false; $0.fill = nil; $0.ink = .white },
                mark(.rectangle, 0.5, 0.45, 0.2, 0.1, words: "Vela"),
                mark(.panel, 0.18, 0.533, 0.28, 0.167, words: "Rientro previsto\nalle 19:40"), arrow,
                mark(.text, 0.7, 0.08, 0, 0, words: "Vento di nord-ovest\nforza 4") { $0.face = "Grandstander"; $0.isBold = true; $0.size = 0.042; $0.hasGround = true },
                mark(.pill, 0.75, 0.543, 0.31, 0.079, words: "Rotta consigliata")]
    }

    /// The bytes of an image in sRGB, 4 for each pixel.
    static func bytes(_ image: CGImage) -> [UInt8] {
        var b = [UInt8](repeating: 0, count: image.width * image.height * 4)
        b.withUnsafeMutableBytes { p in
            let c = CGContext(data: p.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                              space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return b
    }

    static func pixel(_ image: CGImage, _ x: Int, _ y: Int) -> [Int] {
        let b = bytes(image), i = (y * image.width + x) * 4
        return b[i..<i + 4].map(Int.init)
    }

    /// Mean difference between two images, in steps of 255.
    static func difference(_ a: CGImage, _ b: CGImage) -> Double {
        let p = bytes(a), q = bytes(b)
        guard p.count == q.count else { return 255 }
        return zip(p, q).reduce(0.0) { $0 + abs(Double($1.0) - Double($1.1)) } / Double(p.count)
    }

    /// The picture with its marks, in this many pixels for the longest side.
    static func drawn(_ marks: [Mark], on photo: Photo, side: CGFloat, pictures: Pictures = Pictures()) -> CGImage {
        let canvas = Canvas(around: CGRect(origin: .zero, size: photo.frame), scale: side, space: photo.space)!
        let painter = Painter(photo: photo, pictures: pictures)
        painter.drawPhoto(on: canvas)
        painter.draw(marks, on: canvas)
        return canvas.context.makeImage()!
    }

    static func scaled(_ image: CGImage, _ width: Int, _ height: Int) -> CGImage {
        let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.interpolationQuality = .high
        c.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return c.makeImage()!
    }

    /// Keeps an image to look at, in the folder of `NAMI_SHOTS`.
    static func keep(_ image: CGImage, _ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["NAMI_SHOTS"], let data = Editor.png(image) else { return }
        try? data.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
    }
}
