import Foundation
import CoreImage
import CoreGraphics
import CoreText
import CoreImage.CIFilterBuiltins

extension ActionRunner {
    func filter(_ step: ActionStep, _ w: inout WorkingImage) throws {
        let img = w.image
        switch step.kind {
        case .gaussianBlur:
            let r = step.number("radius")
            w.image = kit.filterKeepingExtent(img) { $0.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: r]) }

        case .boxBlur:
            let size = Double(step.text("size")) ?? 3
            w.image = kit.filterKeepingExtent(img) { $0.applyingFilter("CIBoxBlur", parameters: [kCIInputRadiusKey: size / 2]) }

        case .motionBlur:
            let r = step.number("radius"), a = step.number("angle") * .pi / 180
            w.image = kit.filterKeepingExtent(img) {
                $0.applyingFilter("CIMotionBlur", parameters: [kCIInputRadiusKey: r, kCIInputAngleKey: a])
            }

        case .sharpen:
            let s = step.number("amount") / 50
            w.image = kit.filterKeepingExtent(img) { $0.applyingFilter("CISharpenLuminance", parameters: [kCIInputSharpnessKey: s]) }

        case .unsharpMask:
            let r = step.number("radius"), amount = step.number("amount") / 100, thr = step.int("threshold")
            if thr <= 0 {
                w.image = kit.filterKeepingExtent(img) {
                    $0.applyingFilter("CIUnsharpMask", parameters: [kCIInputRadiusKey: r, kCIInputIntensityKey: amount])
                }
            } else {
                // With a threshold, only the differences above it are strengthened (Core Image has no such option).
                // The values are those of the file, in its color space and at its depth.
                let blurred = kit.filterKeepingExtent(img) { $0.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: r]) }
                let space = w.editingSpace
                if w.bitsPerComponent > 8 {
                    var a = kit.deepPixels(img, space: space)
                    let b = kit.deepPixels(blurred, space: space)
                    Self.sharpen(&a.data, against: b.data, threshold: thr * 257, amount: amount)
                    w.image = kit.image(from: a)
                } else {
                    var a = kit.pixels(img, space: space)
                    let b = kit.pixels(blurred, space: space)
                    Self.sharpen(&a.data, against: b.data, threshold: thr, amount: amount)
                    w.image = kit.image(from: a)
                }
            }

        case .median:
            let passes = max(1, ((Int(step.text("size")) ?? 3) - 1) / 2)
            var out = img
            for _ in 0..<passes { out = kit.filterKeepingExtent(out) { $0.applyingFilter("CIMedianFilter") } }
            w.image = out

        case .noiseReduction:
            let level = step.number("level") / 100 * 0.1, sharp = step.number("sharpness") / 100 * 2
            w.image = kit.filterKeepingExtent(img) {
                $0.applyingFilter("CINoiseReduction", parameters: ["inputNoiseLevel": level, kCIInputSharpnessKey: sharp])
            }

        case .addNoise:
            let k = CGFloat(step.number("amount") / 100)
            guard let random = CIFilter(name: "CIRandomGenerator")?.outputImage else { return }
            // The generator gives a random alpha too: made opaque, each channel is an even value from 0 to 1.
            var noise = random.settingAlphaOne(in: img.extent)
            if step.bool("monochrome") {
                let v = CIVector(x: 1, y: 0, z: 0, w: 0)
                noise = noise.applyingFilter("CIColorMatrix", parameters: ["inputRVector": v, "inputGVector": v, "inputBVector": v])
            }
            // Noise centered on 0.5: with a linear light blend the result is base + (noise - 0.5)·k.
            noise = noise.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: k / 2, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: k / 2, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: k / 2, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBiasVector": CIVector(x: 0.5 - k / 4, y: 0.5 - k / 4, z: 0.5 - k / 4, w: 1)
            ]).cropped(to: img.extent)
            w.image = kit.onColors(img) { colors in
                kit.inEncoding(colors, space: w.editingSpace) {
                    $0.applyingFilter("CILinearLightBlendMode", parameters: [kCIInputBackgroundImageKey: $0, kCIInputImageKey: noise])
                }
            }

        case .emboss:
            let k = CGFloat(step.number("strength") / 50)
            let weights = CIVector(values: [-k, -k, 0, -k, 1, k, 0, k, k], count: 9)
            w.image = kit.onColors(img) { colors in
                kit.filterKeepingExtent(colors) {
                    $0.applyingFilter("CIConvolutionRGB3X3", parameters: [kCIInputWeightsKey: weights, kCIInputBiasKey: 0])
                }
            }

        case .edgeDetect:
            let intensity: Double
            switch step.text("strength") { case "light": intensity = 1; case "heavy": intensity = 6; default: intensity = 3 }
            w.image = kit.filterKeepingExtent(img) { $0.applyingFilter("CIEdges", parameters: [kCIInputIntensityKey: intensity]) }

        case .erodeDilate:
            let name = step.text("operation") == "dilate" ? "CIMorphologyMaximum" : "CIMorphologyMinimum"
            let r = step.number("radius")
            w.image = kit.filterKeepingExtent(img) { $0.applyingFilter(name, parameters: [kCIInputRadiusKey: r]) }

        case .customMatrix:
            let n = step.text("size") == "5" ? 25 : 9
            var values = step.text("weights").split(whereSeparator: { $0 == "," || $0 == ";" || $0 == " " })
                .compactMap { Double($0) }
            guard values.count == n else { throw NamiConvertError.matrixWeights(n) }
            let sum = values.reduce(0, +)
            if step.bool("normalize"), sum != 0 { values = values.map { $0 / sum } }
            let vec = CIVector(values: values.map { CGFloat($0) }, count: n)
            let name = n == 25 ? "CIConvolutionRGB5X5" : "CIConvolutionRGB3X3"
            let bias = step.number("bias")
            // The weights and the bias are for the colors: on the alpha they would make the image transparent.
            w.image = kit.onColors(img) { colors in
                kit.filterKeepingExtent(colors) {
                    $0.applyingFilter(name, parameters: [kCIInputWeightsKey: vec, kCIInputBiasKey: bias])
                }
            }

        default:
            break
        }
    }

    /// Unsharp mask with a threshold on premultiplied RGBA values: a channel changes only where it differs
    /// from the blurred image by more than the threshold, and never exceeds its alpha.
    static func sharpen<T: FixedWidthInteger & UnsignedInteger>(_ a: inout [T], against b: [T], threshold: Int, amount: Double) {
        let count = min(a.count, b.count)
        a.withUnsafeMutableBufferPointer { pa in
            b.withUnsafeBufferPointer { pb in
                for i in 0..<count where i % 4 != 3 {
                    let d = Int(pa[i]) - Int(pb[i])
                    if abs(d) > threshold {
                        pa[i] = T(min(max(Double(pa[i]) + Double(d) * amount, 0), Double(pa[i | 3])))
                    }
                }
            }
        }
    }

    func overlay(_ step: ActionStep, _ w: inout WorkingImage, file: FileContext) throws {
        let img = w.image
        let canvas = img.extent.size
        switch step.kind {
        case .watermark:
            let path = (step.text("path") as NSString).expandingTildeInPath
            // A vector mark is drawn as large as the picture when it follows its size, so that it
            // is only ever reduced; otherwise at the size its file states.
            let follows = ["relative", "stretch"].contains(step.text("sizing"))
            let side = follows ? min(8_192, max(16, safeInt(max(canvas.width, canvas.height)))) : nil
            guard !path.isEmpty else { throw NamiConvertError.noFileChosen(.watermark) }
            guard var mark = kit.overlayImage(at: URL(fileURLWithPath: path), longestSide: side) else {
                throw NamiConvertError.missingFile(path)
            }
            mark = kit.normalized(mark)
            let mw = mark.extent.width, mh = mark.extent.height
            let opacity = CGFloat(step.number("opacity") / 100)
            // The matrix works on colors not multiplied by their alpha: scaling the alpha alone fades
            // the mark, scaling the colors too would also darken it.
            func faded(_ m: CIImage) -> CIImage {
                m.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: opacity)])
            }
            switch step.text("sizing") {
            case "tile":
                let tile = CIFilter.affineTile()
                tile.inputImage = faded(mark)
                tile.transform = .identity
                guard let tiled = tile.outputImage else { return }
                w.image = tiled.cropped(to: img.extent).composited(over: img)
                return
            case "stretch":
                mark = kit.resize(mark, width: safeInt(canvas.width), height: safeInt(canvas.height), filter: .lanczos, linearLight: true)
                // It covers the whole image: the position and the offsets have nothing to move.
                w.image = faded(mark).composited(over: img).cropped(to: img.extent)
                return
            case "relative":
                let ref: CGFloat
                switch step.text("reference") {
                case "shortestSide": ref = min(canvas.width, canvas.height)
                case "width": ref = canvas.width
                case "height": ref = canvas.height
                default: ref = max(canvas.width, canvas.height)
                }
                // Width = reference × percentage / 100, height in proportion.
                let nw = max(1, safeInt(ref * CGFloat(step.number("percent")) / 100))
                let nh = max(1, safeInt(CGFloat(nw) * mh / mw))
                mark = kit.resize(mark, width: nw, height: nh, filter: .lanczos, linearLight: true)
            default: break
            }
            let o = kit.anchoredOrigin(step.text("anchor"), item: mark.extent.size, canvas: canvas,
                                       dx: CGFloat(step.number("offsetX")), dy: CGFloat(step.number("offsetY")))
            w.image = faded(mark).transformed(by: CGAffineTransform(translationX: o.x, y: o.y)).composited(over: img).cropped(to: img.extent)

        case .text:
            let content = namer.expand(step.text("text"), file: file, outputSize: canvas)
            guard !content.isEmpty, let layer = try renderText(content, step: step, canvas: canvas) else { return }
            let mx = CGFloat(step.number("marginX")), my = CGFloat(step.number("marginY"))
            let anchor = step.text("anchor")
            let dx: CGFloat = anchor.hasSuffix("Right") || anchor == "right" ? -mx : (anchor.hasSuffix("Left") || anchor == "left" ? mx : 0)
            let dy: CGFloat = anchor.hasPrefix("bottom") ? -my : (anchor.hasPrefix("top") ? my : 0)
            let o = kit.anchoredOrigin(anchor, item: layer.extent.size, canvas: canvas, dx: dx, dy: dy)
            w.image = layer.transformed(by: CGAffineTransform(translationX: o.x - layer.extent.minX, y: o.y - layer.extent.minY))
                .composited(over: img).cropped(to: img.extent)

        case .mask:
            let e = img.extent
            var mask: CIImage?
            switch step.text("shape") {
            case "file":
                let path = (step.text("path") as NSString).expandingTildeInPath
                let side = min(8_192, max(16, safeInt(max(e.width, e.height))))
                guard !path.isEmpty else { throw NamiConvertError.noFileChosen(.mask) }
                guard let m = kit.overlayImage(at: URL(fileURLWithPath: path), longestSide: side) else { throw NamiConvertError.missingFile(path) }
                let gray = CIVector(x: 0.299, y: 0.587, z: 0.114, w: 0)
                mask = kit.resize(kit.normalized(m), width: w.width, height: w.height, filter: .bilinear, linearLight: true)
                    .applyingFilter("CIColorMatrix", parameters: ["inputRVector": gray, "inputGVector": gray, "inputBVector": gray])
            case "roundedRectangle":
                let r = min(e.width, e.height) * 0.12
                let inset = e.insetBy(dx: e.width * 0.05, dy: e.height * 0.05)
                mask = kit.shapeMask(width: w.width, height: w.height) { ctx in
                    ctx.addPath(CGPath(roundedRect: inset, cornerWidth: r, cornerHeight: r, transform: nil)); ctx.fillPath()
                }
            default:
                mask = kit.shapeMask(width: w.width, height: w.height) { ctx in
                    ctx.fillEllipse(in: e.insetBy(dx: e.width * 0.05, dy: e.height * 0.05))
                }
            }
            guard var m = mask else { return }
            let feather = step.number("feather")
            if feather > 0 { m = kit.filterKeepingExtent(m) { $0.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: feather / 2]) } }
            if step.bool("invert") { m = m.applyingFilter("CIColorInvert") }
            let bg = step.text("fill") == "color" ? kit.solid(step.color("color"), e) : kit.solid(.clear, e)
            w.image = img.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: bg, kCIInputMaskImageKey: m]).cropped(to: e)

        default:
            break
        }
    }

    /// Draws the text with Core Text in a transparent layer.
    private func renderText(_ string: String, step: ActionStep, canvas: CGSize) throws -> CIImage? {
        var size = CGFloat(step.number("size"))
        switch step.text("sizeUnit") {
        case "percentHeight": size = canvas.height * size / 100
        case "percentWidth": size = canvas.width * size / 100
        case "percentShortest": size = min(canvas.width, canvas.height) * size / 100
        default: break
        }
        size = max(size, 1)
        let name = step.text("font")
        var font = CTFontCreateWithName((name.isEmpty ? "HelveticaNeue" : name) as CFString, size, nil)
        var traits: CTFontSymbolicTraits = []
        if step.bool("bold") { traits.insert(.traitBold) }
        if step.bool("italic") { traits.insert(.traitItalic) }
        if !traits.isEmpty, let styled = CTFontCreateCopyWithSymbolicTraits(font, size, nil, traits, traits) { font = styled }

        let c = step.color("color")
        let opacity = step.number("opacity") / 100
        let fg = CGColor(srgbRed: c.red, green: c.green, blue: c.blue, alpha: c.alpha * opacity)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): fg
        ]
        let lines = string.components(separatedBy: "\n").map { CTLineCreateWithAttributedString(NSAttributedString(string: $0, attributes: attrs)) }
        let ascent = CTFontGetAscent(font), descent = CTFontGetDescent(font), leading = CTFontGetLeading(font)
        let lineHeight = ascent + descent + leading
        let widths = lines.map { CTLineGetTypographicBounds($0, nil, nil, nil) }
        let textW = CGFloat(widths.max() ?? 0), textH = lineHeight * CGFloat(lines.count)
        let pad: CGFloat = step.bool("background") ? size * 0.3 : 0
        let shadowPad: CGFloat = step.bool("shadow") ? CGFloat(step.number("shadowBlur")) * 2 + size * 0.1 : 0
        let layerW = ceil(textW + 2 * (pad + shadowPad)), layerH = ceil(textH + 2 * (pad + shadowPad))
        guard layerW >= 1, layerH >= 1 else { return nil }
        // The layer is drawn in memory: a text too large for it is an error to show, not a text to leave out.
        guard layerW.isFinite, layerH.isFinite, layerW < 40_000, layerH < 40_000, layerW * layerH <= 268_435_456 else {
            throw NamiConvertError.textTooLarge
        }
        let wPx = safeInt(layerW), hPx = safeInt(layerH)
        guard let ctx = CGContext(data: nil, width: wPx, height: hPx, bitsPerComponent: 8, bytesPerRow: 0, space: ColorSpaces.sRGB,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw NamiConvertError.textTooLarge }
        if step.bool("background") {
            let b = step.color("backgroundColor")
            ctx.setFillColor(CGColor(srgbRed: b.red, green: b.green, blue: b.blue, alpha: b.alpha))
            ctx.fill(CGRect(x: shadowPad, y: shadowPad, width: textW + 2 * pad, height: textH + 2 * pad))
        }
        if step.bool("shadow") {
            let s = step.color("shadowColor")
            ctx.setShadow(offset: CGSize(width: size * 0.05, height: -size * 0.05), blur: CGFloat(step.number("shadowBlur")),
                          color: CGColor(srgbRed: s.red, green: s.green, blue: s.blue, alpha: s.alpha))
        }
        for (i, line) in lines.enumerated() {
            let y = CGFloat(hPx) - shadowPad - pad - ascent - CGFloat(i) * lineHeight
            ctx.textPosition = CGPoint(x: shadowPad + pad, y: y)
            CTLineDraw(line, ctx)
        }
        guard let cg = ctx.makeImage() else { return nil }
        var layer = CIImage(cgImage: cg)
        let angle = step.number("angle")
        if angle != 0 {
            layer = layer.transformed(by: CGAffineTransform(rotationAngle: -CGFloat(angle) * .pi / 180))
        }
        return layer
    }
}
