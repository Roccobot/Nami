import Foundation
import CoreImage
import CoreGraphics

/// More actions.
extension ActionRunner {
    /// Returns true when the action is handled here.
    func extra(_ step: ActionStep, _ w: inout WorkingImage, file: FileContext) throws -> Bool {
        let img = w.image
        let space = w.editingSpace
        switch step.kind {
        case .aspectPad:
            guard var ratio = ResizeMath.aspectRatio(step.text("ratio")) else {
                throw NamiConvertError.invalidParameter(step.text("ratio"))
            }
            let W = Double(w.width), H = Double(w.height)
            switch step.text("orientation") {
            case "landscape": ratio = max(ratio, 1 / ratio)
            case "portrait": ratio = min(ratio, 1 / ratio)
            default: if (W >= H) != (ratio >= 1) { ratio = 1 / ratio }
            }
            var nw = W, nh = H
            if W / H < ratio { nw = (H * ratio).rounded() } else { nh = (W / ratio).rounded() }
            let canvas = CGRect(x: 0, y: 0, width: nw, height: nh)
            let o = kit.anchoredOrigin("center", item: w.size, canvas: canvas.size)
            w.image = img.transformed(by: CGAffineTransform(translationX: o.x, y: o.y))
                .composited(over: kit.solid(step.color("color"), canvas)).cropped(to: canvas)

        case .deskew:
            // The angle is measured on a small copy: one scale for both sides, so that a very tall or very
            // wide scan stays small as well.
            let k = min(1, 900 / Double(w.width), 4_000 / Double(w.height))
            let small = kit.resize(img, width: max(1, safeInt(Double(w.width) * k)), height: max(1, safeInt(Double(w.height) * k)),
                                   filter: .bilinear, linearLight: false)
            let angle = Deskew.estimateAngle(kit.pixels(small), maxAngle: step.number("maxAngle"))
            guard abs(angle) >= 0.05 else { return true }
            var rot = ActionStep(.rotate, params: ["angle": .number(-angle), "smooth": .bool(true), "background": .color(step.color("background"))])
            rot.isEnabled = true
            try geometry(rot, &w)

        case .blurredFrame:
            let W = CGFloat(w.width), H = CGFloat(w.height)
            var canvas: CGSize
            switch step.text("canvas") {
            case "sameAsImage": canvas = CGSize(width: W, height: H)
            case "custom": canvas = CGSize(width: max(2, step.number("width")), height: max(2, step.number("height")))
            default: canvas = CGSize(width: max(W, H), height: max(W, H))
            }
            let rect = CGRect(origin: .zero, size: canvas)
            // Background: the image fills the canvas, blurred.
            let fill = max(canvas.width / W, canvas.height / H)
            var bg = kit.resize(img, width: safeInt((W * fill).rounded(.up)), height: safeInt((H * fill).rounded(.up)), filter: .bilinear, linearLight: false)
            bg = bg.transformed(by: CGAffineTransform(translationX: (canvas.width - bg.extent.width) / 2, y: (canvas.height - bg.extent.height) / 2))
            let blur = step.number("blur") * Double(max(canvas.width, canvas.height)) / 1000
            bg = bg.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: blur]).cropped(to: rect)
            // Foreground: the whole image, inside the margins.
            let m = CGFloat(step.number("margin")) / 100
            let box = CGSize(width: canvas.width * (1 - 2 * m), height: canvas.height * (1 - 2 * m))
            let fit = min(box.width / W, box.height / H)
            let fg = kit.resize(img, width: max(1, safeInt(W * fit)), height: max(1, safeInt(H * fit)), filter: .lanczos, linearLight: false)
            let o = kit.anchoredOrigin("center", item: fg.extent.size, canvas: canvas)
            w.image = fg.transformed(by: CGAffineTransform(translationX: o.x, y: o.y)).composited(over: bg).cropped(to: rect)
            w.frame = FrameBands(top: canvas.height - o.y - fg.extent.height, bottom: o.y,
                                 left: o.x, right: canvas.width - o.x - fg.extent.width)

        case .desaturate:
            w.image = kit.inEncoding(img, space: space) { $0.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0]) }

        case .extractChannel:
            let v: CIVector
            switch step.text("channel") {
            case "green": v = CIVector(x: 0, y: 1, z: 0, w: 0)
            case "blue": v = CIVector(x: 0, y: 0, z: 1, w: 0)
            case "alpha": v = CIVector(x: 0, y: 0, z: 0, w: 1)
            default: v = CIVector(x: 1, y: 0, z: 0, w: 0)
            }
            let src = step.text("channel") == "alpha" ? img.premultiplyingAlpha().unpremultiplyingAlpha() : img
            w.image = kit.inEncoding(src, space: space) {
                $0.applyingFilter("CIColorMatrix", parameters: ["inputRVector": v, "inputGVector": v, "inputBVector": v,
                                                                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                                                                "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 1)])
            }.cropped(to: img.extent)

        case .removeAlpha:
            w.image = img.composited(over: kit.solid(step.color("color"), img.extent)).cropped(to: img.extent)

        case .clearTransparent:
            // Only the pixels that are transparent to the eye change: the others keep their depth and their colors.
            let base = kit.normalized(img)
            let p = kit.pixels(base)
            var mask = [UInt8](repeating: 0, count: p.width * p.height)
            var found = false
            for i in 0..<mask.count where p.data[i * 4 + 3] < 3 { mask[i] = 255; found = true }
            guard found else { return true }
            w.image = kit.replacing(base, with: kit.solid(.clear, base.extent), where: mask, width: p.width, height: p.height)

        case .monoMixer:
            let r = CGFloat(step.number("red") / 100), g = CGFloat(step.number("green") / 100), b = CGFloat(step.number("blue") / 100)
            let v = CIVector(x: r, y: g, z: b, w: 0)
            w.image = kit.inEncoding(img, space: space) {
                $0.applyingFilter("CIColorMatrix", parameters: ["inputRVector": v, "inputGVector": v, "inputBVector": v])
            }

        case .normalize:
            // Stretches the tones to the full range without clipping pixels, equally on the three channels.
            let h = kit.histograms(kit.pixels(img, space: space))
            var sum = [UInt](repeating: 0, count: 256)
            for c in 0..<3 { for i in 0..<256 { sum[i] += h[c][i] } }
            let r = ToneMath.clippedRange(sum, clip: 0)
            w.image = kit.applyLUT(img, all: kit.lut { ($0 - Double(r.low)) * 255 / Double(r.high - r.low) }, space: space)

        case .blackWhitePoints:
            let b = step.number("black"), wh = max(step.number("white"), b + 1)
            w.image = kit.applyLUT(img, all: kit.lut { ToneMath.levels($0, inBlack: b, inWhite: wh, gamma: 1, outBlack: 0, outWhite: 255) },
                                   space: space)

        case .autoWhiteBalance:
            // Gray world: the channel means move to their common mean, leaving out saturated pixels.
            let p = kit.pixels(img, space: space)
            var s = [0.0, 0.0, 0.0], n = 0.0
            for i in stride(from: 0, to: p.data.count, by: 4) {
                let r = p.data[i], g = p.data[i + 1], b = p.data[i + 2]
                if max(r, g, b) < 250 && min(r, g, b) > 5 { s[0] += Double(r); s[1] += Double(g); s[2] += Double(b); n += 1 }
            }
            guard n > 0 else { return true }
            let mean = s.map { $0 / n }, gray = (mean[0] + mean[1] + mean[2]) / 3
            let k = step.number("strength") / 100
            let f = mean.map { 1 + (gray / max($0, 1) - 1) * k }
            w.image = kit.applyLUT(img, red: kit.lut { $0 * f[0] }, green: kit.lut { $0 * f[1] }, blue: kit.lut { $0 * f[2] }, space: space)

        case .soften:
            let r = step.number("amount") / 100 * 2
            guard r > 0 else { return true }
            w.image = kit.filterKeepingExtent(img) { $0.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: r]) }

        case .enhanceDetails:
            let a = step.number("amount") / 100
            w.image = kit.filterKeepingExtent(img) {
                $0.applyingFilter("CIUnsharpMask", parameters: [kCIInputRadiusKey: 1.0, kCIInputIntensityKey: a])
            }

        case .qrCode:
            // When a placeholder stays empty (for example no GPS), the code is not added.
            guard let content = namer.expandStrict(step.text("text"), file: file, outputSize: w.size), !content.isEmpty,
                  let gen = CIFilter(name: "CIQRCodeGenerator") else { return true }
            gen.setValue(Data(content.utf8), forKey: "inputMessage")
            gen.setValue(step.text("correction"), forKey: "inputCorrectionLevel")
            guard var qr = gen.outputImage else { return true }
            let fg = kit.ciColor(step.color("color")), bg = kit.ciColor(step.color("background"))
            qr = qr.applyingFilter("CIFalseColor", parameters: ["inputColor0": fg, "inputColor1": bg])
            let side = max(1, min(w.size.width, w.size.height) * CGFloat(step.number("percent")) / 100)
            let scale = max(1, (side / qr.extent.width).rounded(.down))
            qr = qr.samplingNearest().transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            let anchor = step.text("anchor"), m = CGFloat(step.number("margin"))
            let d = ImageToolkit.inset(anchor, x: m, y: m)
            let o = kit.anchoredOrigin(anchor, item: qr.extent.size, canvas: w.size, dx: d.width, dy: d.height)
            w.image = qr.transformed(by: CGAffineTransform(translationX: o.x, y: o.y)).composited(over: img).cropped(to: img.extent)

        default:
            return false
        }
        return true
    }
}

/// Estimates the tilt of a scan: the angle that makes the profiles of the text lines sharpest.
enum Deskew {
    static func estimateAngle(_ p: ImageToolkit.Pixels, maxAngle: Double) -> Double {
        var dark: [(Double, Double)] = []
        let w = p.width, h = p.height
        for y in stride(from: 0, to: h, by: 1) {
            for x in stride(from: 0, to: w, by: 1) {
                let i = (y * w + x) * 4
                let lum = 0.299 * Double(p.data[i]) + 0.587 * Double(p.data[i + 1]) + 0.114 * Double(p.data[i + 2])
                if lum < 128 { dark.append((Double(x), Double(y))) }
            }
        }
        guard dark.count > 50 else { return 0 }
        func score(_ deg: Double) -> Double {
            let t = deg * .pi / 180, s = sin(t), c = cos(t)
            var bins = [Double](repeating: 0, count: h * 2 + w)
            for (x, y) in dark {
                let r = safeInt(-x * s + y * c) + w
                if r >= 0 && r < bins.count { bins[r] += 1 }
            }
            return bins.reduce(0) { $0 + $1 * $1 }
        }
        var best = 0.0, bestScore = score(0)
        var step = 1.0
        var lo = -maxAngle, hi = maxAngle
        for _ in 0..<3 {
            var a = lo
            while a <= hi + 1e-9 {
                let sc = score(a)
                if sc > bestScore { bestScore = sc; best = a }
                a += step
            }
            lo = best - step; hi = best + step; step /= 5
        }
        return best
    }
}
