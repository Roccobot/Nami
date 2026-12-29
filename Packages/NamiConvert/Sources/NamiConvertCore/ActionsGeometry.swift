import Foundation
import CoreImage
import CoreGraphics
import ImageIO

/// Computes the size of the Resize action. Public so that it can be tested and reused
/// in the interface.
public enum ResizeMath {
    /// Rounding: adds 0.5 and truncates.
    static func r(_ x: Double) -> Int { safeInt(x + 0.5) }

    /// Final size in pixels. Returns nil when there is nothing to resize.
    public static func targetSize(source: CGSize, mode: String, unit: String, width: Double, height: Double,
                                  megapixels: Double, keepRatio: Bool, followOrientation: Bool, dpi: Double) -> CGSize? {
        let W = Double(source.width), H = Double(source.height)
        guard W > 0, H > 0 else { return nil }
        let res = dpi > 0 ? dpi : 72
        func toPixels(_ v: Double, side: Double) -> Double {
            switch unit {
            case "percent": return Double(safeInt((side * v + 50) / 100))
            case "inches": return Double(safeInt(v * res + 0.5))
            case "centimeters": return Double(safeInt(v / 2.54 * res + 0.5))
            case "millimeters": return Double(safeInt(v / 25.4 * res + 0.5))
            default: return v.rounded()
            }
        }
        var w = toPixels(width, side: W)
        var h = toPixels(height, side: H)
        if mode == "longestSide" || mode == "shortestSide" {
            // A single value: as a percentage, it refers to the side it applies to.
            if unit == "percent" {
                let side = mode == "longestSide" ? max(W, H) : min(W, H)
                w = toPixels(width, side: side)
            }
            h = w
        }
        if followOrientation, mode == "fit", w > 0, h > 0 {
            if (H > W) != (h > w) && w != h { swap(&w, &h) }
        }
        var outW: Int, outH: Int
        switch mode {
        case "fill", "fit":
            if !keepRatio {
                outW = w > 0 ? safeInt(w) : safeInt(W); outH = h > 0 ? safeInt(h) : safeInt(H)
                break
            }
            if w <= 0 && h <= 0 { return nil }
            if w <= 0 { outW = r(h * W / H); outH = safeInt(h); break }
            if h <= 0 { outW = safeInt(w); outH = r(w * H / W); break }
            let hByW = r(w * H / W), wByH = r(h * W / H)
            if mode == "fit" {
                if Double(hByW) <= h { (outW, outH) = (safeInt(w), hByW) } else { (outW, outH) = (wByH, safeInt(h)) }
            } else {
                if Double(hByW) >= h { (outW, outH) = (safeInt(w), hByW) } else { (outW, outH) = (wByH, safeInt(h)) }
            }
        case "longestSide":
            let v = w
            if W <= H { (outW, outH) = (r(v * W / H), safeInt(v)) } else { (outW, outH) = (safeInt(v), r(v * H / W)) }
        case "shortestSide":
            let v = w
            if W >= H { (outW, outH) = (r(v * W / H), safeInt(v)) } else { (outW, outH) = (safeInt(v), r(v * H / W)) }
        case "megapixels":
            let p = megapixels * 1_000_000
            outW = safeInt((p * W / H).squareRoot())
            outH = safeInt(Double(outW) * H / W)
        case "width":
            outW = safeInt(w); outH = r(w * H / W)
        case "height":
            outH = safeInt(h); outW = r(h * W / H)
        default:
            return nil
        }
        // A side that rounds to nothing is one pixel: a very thin image is resized all the same.
        guard outW >= 0, outH >= 0, outW + outH > 0 else { return nil }
        return CGSize(width: max(outW, 1), height: max(outH, 1))
    }

    /// The 'reduction only / enlargement only' rule.
    public static func shouldResize(source: CGSize, target: CGSize, scaling: String) -> Bool {
        switch scaling {
        case "reduceOnly": return source.width > target.width || source.height > target.height
        case "enlargeOnly": return source.width < target.width || source.height < target.height
        default: return true
        }
    }

    /// Reads an aspect ratio: two numbers (`16:9`, `16/9`, `16x9`, `16×9`) or one (`1.5`, `1,5`).
    /// Returns nil when the text is not a ratio above zero.
    public static func aspectRatio(_ text: String) -> Double? {
        func number(_ s: Substring) -> Double? {
            guard let v = Double(s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")),
                  v.isFinite, v > 0 else { return nil }
            return v
        }
        let parts = text.lowercased().split(omittingEmptySubsequences: false, whereSeparator: { ":/x×".contains($0) })
        let ratio: Double?
        switch parts.count {
        case 1: ratio = number(parts[0])
        case 2: ratio = number(parts[0]).flatMap { a in number(parts[1]).map { a / $0 } }
        default: ratio = nil
        }
        guard let r = ratio, r.isFinite, r > 0 else { return nil }
        return r
    }

    /// Thickness in pixels of the frame of the Border action: a share of the longest side, the same
    /// on the four sides, never less than a pixel.
    static func borderWidth(_ step: ActionStep, width: Double, height: Double) -> Int {
        guard step.text("unit") == "percent" else { return step.int("width") }
        return max(1, safeInt((max(width, height) * step.number("thickness") / 100).rounded()))
    }

    /// Factor of the automatic crop after a rotation: a centered rectangle with the original proportions.
    public static func rotationCropScale(width W: Double, height H: Double, degrees: Double) -> Double {
        let t = degrees * .pi / 180
        let c = abs(cos(t)), s = abs(sin(t))
        return min(W / (W * c + H * s), H / (W * s + H * c))
    }
}

/// EXIF orientations as 2×2 matrices on coordinates with y pointing down.
enum OrientationMath {
    private static let table: [UInt32: [Int]] = [
        1: [1, 0, 0, 1], 2: [-1, 0, 0, 1], 3: [-1, 0, 0, -1], 4: [1, 0, 0, -1],
        5: [0, 1, 1, 0], 6: [0, -1, 1, 0], 7: [0, -1, -1, 0], 8: [0, 1, -1, 0]
    ]

    static func matrix(_ o: UInt32) -> [Int] { table[o] ?? table[1]! }

    /// Applies `first`, then `then`.
    static func compose(_ first: UInt32, then: UInt32) -> UInt32 {
        let a = matrix(then), b = matrix(first)
        let m = [a[0] * b[0] + a[1] * b[2], a[0] * b[1] + a[1] * b[3],
                 a[2] * b[0] + a[3] * b[2], a[2] * b[1] + a[3] * b[3]]
        return table.first(where: { $0.value == m })?.key ?? 1
    }

    /// The orientation that undoes this one: the two quarter turns undo each other, the others undo themselves.
    static func inverse(_ o: CGImagePropertyOrientation) -> CGImagePropertyOrientation {
        switch o {
        case .right: return .left
        case .left: return .right
        default: return o
        }
    }

    static func code(forTransform t: String) -> UInt32 {
        switch t {
        case "rotate90": return 6
        case "rotate180": return 3
        case "rotate270": return 8
        case "flipHorizontal": return 2
        case "flipVertical": return 4
        default: return 1
        }
    }
}

extension ActionRunner {
    func geometry(_ step: ActionStep, _ w: inout WorkingImage) throws {
        let img = w.image
        switch step.kind {
        case .resize:
            guard let target = ResizeMath.targetSize(
                source: w.size, mode: step.text("mode"), unit: step.text("unit"),
                width: step.number("width"), height: step.number("height"), megapixels: step.number("megapixels"),
                keepRatio: step.bool("keepRatio"), followOrientation: step.bool("followOrientation"), dpi: w.dpi)
            else { return }
            guard ResizeMath.shouldResize(source: w.size, target: target, scaling: step.text("scaling")) else { return }
            let f = ImageToolkit.Resample(rawValue: step.text("filter")) ?? .lanczos
            w.image = kit.resize(img, width: safeInt(target.width), height: safeInt(target.height), filter: f, linearLight: step.bool("linearLight"))

        case .crop:
            let W = CGFloat(w.width), H = CGFloat(w.height)
            var rectTop: CGRect
            /// A measure of the crop in pixels, along a side of the picture.
            func measure(_ key: String, of side: CGFloat) -> CGFloat {
                step.text("unit") == "percent" ? (side * CGFloat(step.number(key + "Percent")) / 100).rounded() : CGFloat(step.int(key))
            }
            if step.text("method") == "edges" {
                let t = measure("top", of: H), b = measure("bottom", of: H)
                let l = measure("left", of: W), r = measure("right", of: W)
                // Cuts that meet leave nothing: a rectangle of negative size would be read backwards.
                guard W - l - r >= 1, H - t - b >= 1 else { throw NamiConvertError.emptyResult }
                rectTop = CGRect(x: l, y: t, width: W - l - r, height: H - t - b)
            } else {
                let cw = measure("width", of: W), ch = measure("height", of: H)
                let o = kit.anchoredOrigin(step.text("anchor"), item: CGSize(width: cw, height: ch), canvas: CGSize(width: W, height: H),
                                           dx: measure("x", of: W), dy: measure("y", of: H))
                // anchoredOrigin returns Core Image coordinates: here they are measured from the top.
                rectTop = CGRect(x: o.x, y: H - o.y - ch, width: cw, height: ch)
            }
            let ciRect = CGRect(x: rectTop.minX, y: H - rectTop.maxY, width: rectTop.width, height: rectTop.height)
                .intersection(img.extent).integral
            guard !ciRect.isNull, ciRect.width >= 1, ciRect.height >= 1 else { throw NamiConvertError.emptyResult }
            w.image = kit.normalized(img.cropped(to: ciRect))

        case .autoCrop:
            let p = kit.pixels(img)
            let ref: [Int]
            func px(_ x: Int, _ y: Int) -> [Int] { let i = (y * p.width + x) * 4; return [Int(p.data[i]), Int(p.data[i + 1]), Int(p.data[i + 2]), Int(p.data[i + 3])] }
            switch step.text("reference") {
            case "topRight": ref = px(p.width - 1, 0)
            case "bottomLeft": ref = px(0, p.height - 1)
            case "bottomRight": ref = px(p.width - 1, p.height - 1)
            case "color":
                let c = step.color("color")
                ref = [Int(c.red * 255 * c.alpha), Int(c.green * 255 * c.alpha), Int(c.blue * 255 * c.alpha), Int(c.alpha * 255)]
            default: ref = px(0, 0)
            }
            let tol = step.int("tolerance")
            func matches(_ x: Int, _ y: Int) -> Bool {
                let i = (y * p.width + x) * 4
                for k in 0..<4 where abs(Int(p.data[i + k]) - ref[k]) > tol { return false }
                return true
            }
            func rowUniform(_ y: Int) -> Bool { (0..<p.width).allSatisfy { matches($0, y) } }
            func colUniform(_ x: Int, _ y0: Int, _ y1: Int) -> Bool { (y0...y1).allSatisfy { matches(x, $0) } }
            var top = 0, bottom = p.height - 1
            while top < bottom && rowUniform(top) { top += 1 }
            while bottom > top && rowUniform(bottom) { bottom -= 1 }
            var left = 0, right = p.width - 1
            while left < right && colUniform(left, top, bottom) { left += 1 }
            while right > left && colUniform(right, top, bottom) { right -= 1 }
            if top == 0 && left == 0 && bottom == p.height - 1 && right == p.width - 1 { return }
            let H = p.height
            let rect = CGRect(x: left, y: H - 1 - bottom, width: right - left + 1, height: bottom - top + 1)
            w.image = kit.normalized(kit.normalized(img).cropped(to: rect))

        case .canvasResize:
            let W = Double(w.width), H = Double(w.height)
            var nw = W, nh = H
            switch step.text("mode") {
            case "squareLongest": nw = max(W, H); nh = nw
            case "squareShortest": nw = min(W, H); nh = nw
            default:
                var vw = step.number("width"), vh = step.number("height")
                if step.text("unit") == "percent" { vw = (W * vw / 100).rounded(); vh = (H * vh / 100).rounded() }
                if step.text("mode") == "relative" { nw = W + vw; nh = H + vh } else { nw = vw; nh = vh }
            }
            guard nw >= 1, nh >= 1 else { throw NamiConvertError.emptyResult }
            let canvas = CGSize(width: nw.rounded(), height: nh.rounded())
            let o = kit.anchoredOrigin(step.text("anchor"), item: w.size, canvas: canvas)
            let placed = img.transformed(by: CGAffineTransform(translationX: o.x, y: o.y))
            let rect = CGRect(origin: .zero, size: canvas)
            w.image = placed.composited(over: kit.solid(step.color("color"), rect)).cropped(to: rect)

        case .rotate:
            let portrait = w.height > w.width, landscape = w.width > w.height
            switch step.text("apply") {
            case "portraitOnly" where !portrait: return
            case "landscapeOnly" where !landscape: return
            default: break
            }
            var angle = step.number("angle")
            if !step.bool("smooth") { angle = angle.rounded(.towardZero) }
            let norm = ((angle.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360)
            // Right angles: exact rotation, without resampling.
            if [0, 90, 180, 270].contains(norm) {
                switch norm {
                case 90: w.image = kit.normalized(img.oriented(.right))
                case 180: w.image = kit.normalized(img.oriented(.down))
                case 270: w.image = kit.normalized(img.oriented(.left))
                default: break
                }
                return
            }
            // Positive angle = clockwise, as in photography apps.
            let rad = -angle * .pi / 180
            let c = CGPoint(x: img.extent.midX, y: img.extent.midY)
            let t = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: rad).translatedBy(x: -c.x, y: -c.y)
            var src = step.bool("smooth") ? img : img.samplingNearest()
            src = src.transformed(by: t)
            let bounds = src.extent.integral
            var out = src.composited(over: kit.solid(step.color("background"), bounds)).cropped(to: bounds)
            if step.bool("autoCrop") {
                let s = ResizeMath.rotationCropScale(width: Double(w.width), height: Double(w.height), degrees: angle)
                let cw = (Double(w.width) * s).rounded(.down), ch = (Double(w.height) * s).rounded(.down)
                out = out.cropped(to: CGRect(x: bounds.midX - cw / 2, y: bounds.midY - ch / 2, width: cw, height: ch).integral)
            }
            w.image = kit.normalized(out)

        case .mirror:
            if step.text("direction") == "vertical" {
                w.image = kit.normalized(img.oriented(.downMirrored))
            } else {
                w.image = kit.normalized(img.oriented(.upMirrored))
            }

        case .autoOrient:
            if w.orientation != .up {
                w.image = kit.normalized(img.oriented(w.orientation))
                w.orientation = .up
            }

        case .losslessRotate:
            // Outside the lossless path (see Pipeline), the pixels are rotated.
            let code = OrientationMath.code(forTransform: step.text("transform"))
            guard let turn = CGImagePropertyOrientation(rawValue: code) else { break }
            // The turn is the one the person sees. With an orientation still in the tag, the pixels
            // are turned as shown, then put back as the tag expects them.
            var turned = img
            if w.orientation != .up { turned = turned.oriented(w.orientation) }
            turned = turned.oriented(turn)
            if w.orientation != .up { turned = turned.oriented(OrientationMath.inverse(w.orientation)) }
            w.image = kit.normalized(turned)

        case .addBorder:
            let b = CGFloat(ResizeMath.borderWidth(step, width: Double(w.width), height: Double(w.height)))
            let color = step.color("color"), e = img.extent
            let soft = step.number("softEdge")
            let old = w.frame ?? FrameBands(top: 0, bottom: 0, left: 0, right: 0)
            if step.bool("enlargeCanvas") {
                let rect = CGRect(x: 0, y: 0, width: e.width + 2 * b, height: e.height + 2 * b)
                let ground = kit.solid(color, rect)
                // The color of the frame fills the transparent parts of the picture too.
                let placed = img.transformed(by: CGAffineTransform(translationX: b, y: b))
                w.image = kit.framed(placed.clampedToExtent().cropped(to: rect).composited(over: ground), inner: e.offsetBy(dx: b, dy: b),
                                     ground: ground, canvas: rect, softness: soft)
                w.frame = FrameBands(top: old.top + b, bottom: old.bottom + b, left: old.left + b, right: old.right + b)
            } else {
                w.image = kit.framed(img, inner: e.insetBy(dx: b, dy: b), ground: kit.solid(color, e), canvas: e, softness: soft)
                w.frame = FrameBands(top: max(old.top, b), bottom: max(old.bottom, b), left: max(old.left, b), right: max(old.right, b))
            }

        case .roundCorners:
            let e = img.extent
            let short = min(e.width, e.height)
            let asked = step.text("unit") == "percent" ? short * CGFloat(step.number("radiusPercent")) / 100 : CGFloat(step.int("radius"))
            let r = min(asked, short / 2)
            guard let mask = kit.shapeMask(width: w.width, height: w.height, draw: { ctx in
                ctx.addPath(CGPath(roundedRect: e, cornerWidth: r, cornerHeight: r, transform: nil)); ctx.fillPath()
            }) else { return }
            let bg = step.text("fill") == "color" ? kit.solid(step.color("color"), e) : kit.solid(.clear, e)
            w.image = img.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: bg, kCIInputMaskImageKey: mask]).cropped(to: e)

        default:
            break
        }
    }
}
