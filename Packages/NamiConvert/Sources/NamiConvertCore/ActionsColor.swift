import Foundation
import CoreImage
import CoreGraphics

/// Formulas of the table-based adjustments (values 0...255). Public for the tests.
public enum ToneMath {
    /// Levels: t = (v - inB)/(inW - inB) in [0,1]; when gamma > 0.01, t = t^(1/gamma);
    /// output = trunc(outB + t·(outW - outB)).
    public static func levels(_ v: Double, inBlack: Double, inWhite: Double, gamma: Double, outBlack: Double, outWhite: Double) -> Double {
        let span = max(inWhite - inBlack, 1)
        var t = min(max((v - inBlack) / span, 0), 1)
        if gamma > 0.01 { t = pow(t, 1 / gamma) }
        return Double(safeInt(outBlack + t * (outWhite - outBlack)))
    }

    /// Brightness and contrast: contrast around 128, then additive brightness.
    public static func brightnessContrast(_ v: Double, brightness: Double, contrast: Double) -> Double {
        let c = contrast * 2 // -254...254
        let f = (259 * (c + 255)) / (255 * (259 - c))
        return (v - 128) * f + 128 + brightness
    }

    public static func posterize(_ v: Double, levels: Int) -> Double {
        let n = Double(max(levels, 2) - 1)
        return (v / 255 * n).rounded() / n * 255
    }

    public static func solarize(_ v: Double, threshold: Double) -> Double { v > threshold ? 255 - v : v }

    /// Ends of the range after clipping `clip` percent of the pixels on each side.
    public static func clippedRange(_ hist: [UInt], clip: Double) -> (low: Int, high: Int) {
        let total = hist.reduce(0, +)
        guard total > 0 else { return (0, 255) }
        let limit = UInt(max(0, safeInt(Double(total) * clip / 100)))
        var acc: UInt = 0, low = 0
        for i in 0..<256 { acc += hist[i]; if acc > limit { low = i; break } }
        acc = 0
        var high = 255
        for i in stride(from: 255, through: 0, by: -1) { acc += hist[i]; if acc > limit { high = i; break } }
        return high > low ? (low, high) : (0, 255)
    }

    /// Monotone interpolation (Fritsch-Carlson) between control points.
    public static func curve(points raw: [(Double, Double)]) -> (Double) -> Double {
        var pts = raw.sorted { $0.0 < $1.0 }
        if pts.isEmpty { return { $0 } }
        if pts.first!.0 > 0 { pts.insert((0, pts.first!.1), at: 0) }
        if pts.last!.0 < 255 { pts.append((255, pts.last!.1)) }
        let n = pts.count
        if n < 2 { return { _ in pts[0].1 } }
        var d = [Double](repeating: 0, count: n - 1)
        for i in 0..<(n - 1) {
            let dx = pts[i + 1].0 - pts[i].0
            d[i] = dx == 0 ? 0 : (pts[i + 1].1 - pts[i].1) / dx
        }
        var m = [Double](repeating: 0, count: n)
        m[0] = d[0]; m[n - 1] = d[n - 2]
        for i in 1..<(n - 1) { m[i] = d[i - 1] * d[i] <= 0 ? 0 : (d[i - 1] + d[i]) / 2 }
        for i in 0..<(n - 1) where d[i] == 0 { m[i] = 0; m[i + 1] = 0 }
        return { x in
            var k = 0
            while k < n - 2 && x > pts[k + 1].0 { k += 1 }
            let x0 = pts[k].0, x1 = pts[k + 1].0, h = x1 - x0
            if h == 0 { return pts[k].1 }
            let t = (x - x0) / h, t2 = t * t, t3 = t2 * t
            return (2 * t3 - 3 * t2 + 1) * pts[k].1 + (t3 - 2 * t2 + t) * h * m[k]
                + (-2 * t3 + 3 * t2) * pts[k + 1].1 + (t3 - t2) * h * m[k + 1]
        }
    }

    public static func parsePoints(_ s: String) -> [(Double, Double)] {
        s.split(separator: ";").compactMap { pair in
            let v = pair.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            return v.count == 2 && v[0].isFinite && v[1].isFinite ? (v[0], v[1]) : nil
        }
    }
}

extension ActionRunner {
    func color(_ step: ActionStep, _ w: inout WorkingImage) throws {
        let img = w.image
        // Encoded values are read and written in the space of the file, not in sRGB: see `ColorSpaces.editing`.
        let space = w.editingSpace
        switch step.kind {
        case .grayscale:
            let r = CGFloat(step.number("red")), g = CGFloat(step.number("green")), b = CGFloat(step.number("blue"))
            let v = CIVector(x: r, y: g, z: b, w: 0)
            w.image = kit.inEncoding(img, space: space) {
                $0.applyingFilter("CIColorMatrix", parameters: ["inputRVector": v, "inputGVector": v, "inputBVector": v])
            }

        case .reduceColors:
            var p = kit.pixels(img, space: space)
            Quantizer.reduce(&p, colors: step.int("colors"), dither: step.text("dither") == "floydSteinberg")
            w.image = kit.image(from: p)

        case .bitDepth:
            w.bitsPerComponent = step.text("depth") == "16" ? 16 : 8

        case .replaceColor, .colorToTransparent:
            // The match is made on 8-bit sRGB values, the scale in which the color and the tolerance are given.
            // Only the matching pixels change: the others keep their depth and their colors.
            let base = kit.normalized(img)
            let p = kit.pixels(base)
            let src = step.kind == .replaceColor ? step.color("source") : step.color("color")
            let tol = step.kind == .replaceColor ? step.int("tolerance") : Int((step.number("tolerance") * 2.55).rounded())
            let sr = Int(src.red * 255), sg = Int(src.green * 255), sb = Int(src.blue * 255)
            var mask = [UInt8](repeating: 0, count: p.width * p.height)
            var found = false
            p.data.withUnsafeBufferPointer { d in
                for i in 0..<mask.count {
                    let o = i * 4
                    let a = Int(d[o + 3])
                    guard a > 0 else { continue }
                    // Values without premultiplication, to compare the real color.
                    let r = Int(d[o]) * 255 / a, g = Int(d[o + 1]) * 255 / a, b = Int(d[o + 2]) * 255 / a
                    if abs(r - sr) <= tol && abs(g - sg) <= tol && abs(b - sb) <= tol { mask[i] = 255; found = true }
                }
            }
            guard found else { return }
            let replacement: CIImage
            if step.kind == .colorToTransparent {
                replacement = kit.solid(.clear, base.extent)
            } else {
                // The new color takes the transparency of the image.
                var target = step.color("target")
                target.alpha = 1
                replacement = kit.solid(target, base.extent)
                    .applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: base])
            }
            w.image = kit.replacing(base, with: replacement, where: mask, width: p.width, height: p.height)

        case .swapChannels:
            let x = CIVector(x: 1, y: 0, z: 0, w: 0), y = CIVector(x: 0, y: 1, z: 0, w: 0), z = CIVector(x: 0, y: 0, z: 1, w: 0)
            let order: [CIVector]
            switch step.text("order") {
            case "rbg": order = [x, z, y]
            case "brg": order = [z, x, y]
            case "grb": order = [y, x, z]
            case "gbr": order = [y, z, x]
            default: order = [z, y, x] // bgr
            }
            w.image = img.applyingFilter("CIColorMatrix", parameters: ["inputRVector": order[0], "inputGVector": order[1], "inputBVector": order[2]])

        case .invert:
            w.image = kit.applyLUT(img, all: kit.lut { 255 - $0 }, space: space)

        case .sepia:
            w.image = img.applyingFilter("CISepiaTone", parameters: [kCIInputIntensityKey: step.number("intensity") / 100])

        case .threshold:
            let level = step.number("level") / 255
            let v = CIVector(x: 0.299, y: 0.587, z: 0.114, w: 0)
            w.image = kit.inEncoding(img, space: space) {
                $0.applyingFilter("CIColorMatrix", parameters: ["inputRVector": v, "inputGVector": v, "inputBVector": v])
                    .applyingFilter("CIColorThreshold", parameters: ["inputThreshold": level])
            }

        case .convertProfile:
            w.outputColorSpace = try ColorSpaces.named(step.text("profile"), path: step.text("path"))
            switch step.text("intent") {
            case "relativeColorimetric": w.renderingIntent = .relativeColorimetric
            case "saturation": w.renderingIntent = .saturation
            case "absoluteColorimetric": w.renderingIntent = .absoluteColorimetric
            default: w.renderingIntent = .perceptual
            }
            w.stripProfile = false

        case .assignProfile:
            // The pixel numbers stay those of the original, from 0 to 1 as a file holds them: only their meaning changes.
            let target = try ColorSpaces.named(step.text("profile"), path: step.text("path"))
            let src = w.sourceColorSpace.model == .rgb ? w.sourceColorSpace : ColorSpaces.sRGB
            if target.model == .rgb {
                guard let relabeled = kit.normalized(img).matchedFromWorkingSpace(to: src)?.applyingFilter("CIColorClamp")
                    .matchedToWorkingSpace(from: target) else { throw NamiConvertError.renderFailed }
                w.image = relabeled
            }
            w.sourceColorSpace = target
            w.outputColorSpace = target
            w.stripProfile = false

        default:
            break
        }
    }

    func adjust(_ step: ActionStep, _ w: inout WorkingImage) throws {
        let img = w.image
        // The tone tables work on the encoded values of the file, in its own color space.
        let space = w.editingSpace
        switch step.kind {
        case .brightnessContrast:
            let b = step.number("brightness"), c = step.number("contrast")
            w.image = kit.applyLUT(img, all: kit.lut { ToneMath.brightnessContrast($0, brightness: b, contrast: c) }, space: space)

        case .gamma:
            let g = max(step.number("gamma"), 0.01)
            w.image = kit.applyLUT(img, all: kit.lut { 255 * pow($0 / 255, 1 / g) }, space: space)

        case .exposure:
            w.image = img.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: step.number("stops")])

        case .hueSaturationLightness:
            var out = img
            let hue = step.number("hue"), sat = step.number("saturation"), light = step.number("lightness")
            if hue != 0 { out = out.applyingFilter("CIHueAdjust", parameters: [kCIInputAngleKey: hue * .pi / 180]) }
            if sat != 0 { out = out.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1 + sat / 100]) }
            if light != 0 {
                let l = light / 100
                out = kit.applyLUT(out, all: kit.lut { l > 0 ? $0 + (255 - $0) * l : $0 * (1 + l) }, space: space)
            }
            w.image = out

        case .vibrance:
            w.image = img.applyingFilter("CIVibrance", parameters: [kCIInputAmountKey: step.number("amount") / 100])

        case .levels:
            let inB = step.number("inputBlack"), inW = step.number("inputWhite"), gamma = step.number("gamma")
            let outB = step.number("outputBlack"), outW = step.number("outputWhite")
            let f = kit.lut { ToneMath.levels($0, inBlack: inB, inWhite: inW, gamma: gamma, outBlack: outB, outWhite: outW) }
            w.image = applyPerChannel(img, channel: step.text("channel"), f, space: space)

        case .curves:
            let fn = ToneMath.curve(points: ToneMath.parsePoints(step.text("points")))
            w.image = applyPerChannel(img, channel: step.text("channel"), kit.lut(fn), space: space)

        case .autoLevels, .autoContrast:
            let p = kit.pixels(img, space: space)
            let h = kit.histograms(p)
            let clip = step.number("clip")
            if step.kind == .autoLevels {
                // Per channel, clipping the chosen percentage on each side.
                let luts = h.map { hist -> [Float] in
                    let r = ToneMath.clippedRange(hist, clip: clip)
                    return kit.lut { Double($0 - Double(r.low)) * 255 / Double(r.high - r.low) }
                }
                w.image = kit.applyLUT(img, red: luts[0], green: luts[1], blue: luts[2], space: space)
            } else {
                var sum = [UInt](repeating: 0, count: 256)
                for c in 0..<3 { for i in 0..<256 { sum[i] += h[c][i] } }
                let r = ToneMath.clippedRange(sum, clip: clip)
                w.image = kit.applyLUT(img, all: kit.lut { ($0 - Double(r.low)) * 255 / Double(r.high - r.low) }, space: space)
            }

        case .equalize:
            let p = kit.pixels(img, space: space)
            let luts = kit.histograms(p).map { hist -> [Float] in
                let total = Double(hist.reduce(0, +))
                var acc = 0.0
                var lut = [Float](repeating: 0, count: 256)
                for i in 0..<256 { acc += Double(hist[i]); lut[i] = Float(total > 0 ? acc / total : Double(i) / 255) }
                return lut
            }
            w.image = kit.applyLUT(img, red: luts[0], green: luts[1], blue: luts[2], space: space)

        case .colorBalance:
            let r = step.number("red"), g = step.number("green"), b = step.number("blue")
            w.image = kit.applyLUT(img, red: kit.lut { $0 + r }, green: kit.lut { $0 + g }, blue: kit.lut { $0 + b }, space: space)

        case .temperatureTint:
            let t = step.number("temperature"), tint = step.number("tint")
            // Positive value = warmer. CITemperatureAndTint warms the image when the 'neutral' is colder than the target.
            w.image = img.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": CIVector(x: 6500 + t * 40, y: tint),
                "inputTargetNeutral": CIVector(x: 6500, y: 0)])

        case .shadowsHighlights:
            let s = step.number("shadows") / 100, hl = step.number("highlights") / 100
            w.image = img.applyingFilter("CIHighlightShadowAdjust", parameters: [
                "inputShadowAmount": s, "inputHighlightAmount": min(max(1 - hl, 0), 1)])

        case .posterize:
            let n = step.int("levels")
            w.image = kit.applyLUT(img, all: kit.lut { ToneMath.posterize($0, levels: n) }, space: space)

        case .solarize:
            let t = step.number("threshold")
            w.image = kit.applyLUT(img, all: kit.lut { ToneMath.solarize($0, threshold: t) }, space: space)

        default:
            break
        }
    }

    private func applyPerChannel(_ img: CIImage, channel: String, _ lut: [Float], space: CGColorSpace) -> CIImage {
        let id = kit.lut { $0 }
        switch channel {
        case "red": return kit.applyLUT(img, red: lut, green: id, blue: id, space: space)
        case "green": return kit.applyLUT(img, red: id, green: lut, blue: id, space: space)
        case "blue": return kit.applyLUT(img, red: id, green: id, blue: lut, space: space)
        default: return kit.applyLUT(img, all: lut, space: space)
        }
    }
}

/// Color reduction: median cut on a 15-bit histogram, with optional Floyd-Steinberg dithering.
enum Quantizer {
    /// The colors a picture is reduced to.
    struct Palette {
        var colors: [(Int, Int, Int)]
        /// The place in `colors` of the nearest one to each color of 15 bits (see `key`).
        var nearest: [UInt8]
    }

    /// The place of a color among the ones of 15 bits: five for each channel.
    @inline(__always)
    static func key<T: BinaryInteger>(_ r: T, _ g: T, _ b: T) -> Int { Int(r >> 3) << 10 | Int(g >> 3) << 5 | Int(b >> 3) }

    static func reduce(_ p: inout ImageToolkit.Pixels, colors: Int, dither: Bool) {
        let palette = self.palette(of: p, colors: colors), w = p.width, h = p.height
        p.data.withUnsafeMutableBufferPointer { data in
            palette.colors.withUnsafeBufferPointer { colors in
                palette.nearest.withUnsafeBufferPointer { nearest in
                    let paint = Paint(data: data, colors: colors, nearest: nearest)
                    if dither { return diffuse(paint, width: w, height: h) }
                    DispatchQueue.concurrentPerform(iterations: h) { y in
                        for o in stride(from: y * w * 4, to: (y + 1) * w * 4, by: 4) {
                            _ = paint(o, Int32(data[o]), Int32(data[o + 1]), Int32(data[o + 2]))
                        }
                    }
                }
            }
        }
    }

    static func palette(of p: ImageToolkit.Pixels, colors: Int) -> Palette {
        let n = max(2, min(colors, 256))
        let hist = histogram(p)
        struct Box { var keys: [Int] }
        var boxes = [Box(keys: (0..<32_768).filter { hist[$0] > 0 })]
        func comp(_ k: Int, _ c: Int) -> Int { (k >> (10 - 5 * c)) & 31 }
        while boxes.count < n {
            // Splits the box with the widest range.
            var best = -1, bestRange = 0, bestChannel = 0
            for (i, b) in boxes.enumerated() where b.keys.count > 1 {
                for c in 0..<3 {
                    var lo = 31, hi = 0
                    for k in b.keys { let v = comp(k, c); lo = min(lo, v); hi = max(hi, v) }
                    if hi - lo > bestRange { bestRange = hi - lo; best = i; bestChannel = c }
                }
            }
            if best < 0 { break }
            var keys = boxes[best].keys
            keys.sort { comp($0, bestChannel) < comp($1, bestChannel) }
            let total = keys.reduce(UInt64(0)) { $0 + UInt64(hist[$1]) }
            var acc: UInt64 = 0, cut = 1
            for (i, k) in keys.enumerated() { acc += UInt64(hist[k]); if acc * 2 >= total { cut = max(1, min(i + 1, keys.count - 1)); break } }
            boxes[best] = Box(keys: Array(keys[..<cut]))
            boxes.append(Box(keys: Array(keys[cut...])))
        }
        var palette: [(Int, Int, Int)] = boxes.map { b in
            var r: UInt64 = 0, g: UInt64 = 0, bl: UInt64 = 0, t: UInt64 = 0
            for k in b.keys {
                let wgt = UInt64(hist[k]); t += wgt
                r += UInt64(comp(k, 0) * 8 + 4) * wgt; g += UInt64(comp(k, 1) * 8 + 4) * wgt; bl += UInt64(comp(k, 2) * 8 + 4) * wgt
            }
            return t == 0 ? (0, 0, 0) : (Int(r / t), Int(g / t), Int(bl / t))
        }
        if palette.isEmpty { palette = [(0, 0, 0)] }
        var nearest = [UInt8](repeating: 0, count: 32_768)
        for k in 0..<32_768 {
            let r = comp(k, 0) * 8 + 4, g = comp(k, 1) * 8 + 4, b = comp(k, 2) * 8 + 4
            var best = 0, bestD = Int.max
            for (i, c) in palette.enumerated() {
                let d = (r - c.0) * (r - c.0) + (g - c.1) * (g - c.1) + (b - c.2) * (b - c.2)
                if d < bestD { bestD = d; best = i }
            }
            nearest[k] = UInt8(best)
        }
        return Palette(colors: palette, nearest: nearest)
    }

    /// How many pixels have each color of 15 bits.
    private static func histogram(_ p: ImageToolkit.Pixels) -> [UInt32] {
        let size = 32_768, parts = 8, h = p.height, row = p.width * 4
        // Every part of the picture has a histogram of its own, and the first one takes the sum.
        var hist = [UInt32](repeating: 0, count: size * parts)
        hist.withUnsafeMutableBufferPointer { hist in
            p.data.withUnsafeBufferPointer { data in
                DispatchQueue.concurrentPerform(iterations: parts) { n in
                    for o in stride(from: h * n / parts * row, to: h * (n + 1) / parts * row, by: 4) {
                        hist[n * size + key(data[o], data[o + 1], data[o + 2])] += 1
                    }
                }
            }
            for i in size..<size * parts { hist[i % size] += hist[i] }
        }
        return Array(hist[..<size])
    }

    /// Gives a pixel the color of the palette nearest to some values.
    private struct Paint {
        let data: UnsafeMutableBufferPointer<UInt8>
        let colors: UnsafeBufferPointer<(Int, Int, Int)>
        let nearest: UnsafeBufferPointer<UInt8>

        /// `o` is where the pixel starts. The pixels are premultiplied: none of its values exceeds its alpha.
        /// Returns the color of the palette.
        @inline(__always)
        func callAsFunction(_ o: Int, _ r: Int32, _ g: Int32, _ b: Int32) -> (Int, Int, Int) {
            let c = colors[Int(nearest[key(r, g, b)])], alpha = Int(data[o + 3])
            data[o] = UInt8(min(c.0, alpha)); data[o + 1] = UInt8(min(c.1, alpha)); data[o + 2] = UInt8(min(c.2, alpha))
            return c
        }
    }

    /// The error of a channel on its way to the next pixels, in sixteenths.
    private struct Spread {
        /// What goes to the pixel on the right, and what is summed so far for the pixels below, on the left and under.
        var right: Int32 = 0, left: Int32 = 0, under: Int32 = 0

        /// Shares the error of a pixel out (7, 3, 5 and 1 sixteenths). Returns what the pixel below on the left gets.
        @inline(__always)
        mutating func add(_ d: Int32) -> Int32 {
            let done = left + d * 3
            right = d * 7; left = under + d * 5; under = d
            return done
        }
    }

    /// Floyd-Steinberg dithering. The error of a pixel goes to the one on its right and to three of the row
    /// below, so a pixel waits for the one on its left and for the row above, up to one pixel further. The
    /// picture is cut in bands of rows and every band in tiles, which move one pixel to the left at each row:
    /// the tiles that have what they wait for are done together, with the result of a pixel after the other.
    private static func diffuse(_ paint: Paint, width w: Int, height h: Int) {
        let rows = 64, side = 256
        let bands = (h + rows - 1) / rows, tiles = (w + rows - 1 + side - 1) / side
        // The errors for the row below, for each band: three values for a pixel, one pixel to the right, as
        // the first ones are of a pixel outside. The first band reads zeros.
        let line = (w + 1) * 3
        var errors = [Int32](repeating: 0, count: (bands + 1) * line)
        // Where each row is, from one tile to the next.
        var spreads = [Spread](repeating: Spread(), count: h * 3)
        let data = paint.data
        errors.withUnsafeMutableBufferPointer { errors in
            spreads.withUnsafeMutableBufferPointer { spreads in
                // A tile comes after the one on its left and after the next one of the band above.
                for wave in 0..<tiles + 2 * (bands - 1) {
                    let first = wave < tiles ? 0 : (wave - tiles) / 2 + 1, last = min(bands - 1, wave / 2)
                    DispatchQueue.concurrentPerform(iterations: last - first + 1) { n in
                        let band = first + n, tile = wave - 2 * band
                        let below = errors.baseAddress! + (band + 1) * line
                        for y in band * rows..<min((band + 1) * rows, h) {
                            let moved = y - band * rows
                            let start = max(tile * side - moved, 0), end = min((tile + 1) * side - moved, w)
                            guard start < end else { continue }
                            let above = moved == 0 ? below - line : below
                            var red = spreads[y * 3], green = spreads[y * 3 + 1], blue = spreads[y * 3 + 2]
                            for x in start..<end {
                                let o = (y * w + x) * 4, e = x * 3
                                let r = min(max(Int32(data[o]) + (above[e + 3] + red.right) / 16, 0), 255)
                                let g = min(max(Int32(data[o + 1]) + (above[e + 4] + green.right) / 16, 0), 255)
                                let b = min(max(Int32(data[o + 2]) + (above[e + 5] + blue.right) / 16, 0), 255)
                                let c = paint(o, r, g, b)
                                below[e] = red.add(r - Int32(c.0))
                                below[e + 1] = green.add(g - Int32(c.1))
                                below[e + 2] = blue.add(b - Int32(c.2))
                            }
                            spreads[y * 3] = red; spreads[y * 3 + 1] = green; spreads[y * 3 + 2] = blue
                            if end == w { below[w * 3] = red.left; below[w * 3 + 1] = green.left; below[w * 3 + 2] = blue.left }
                        }
                    }
                }
            }
        }
    }
}
