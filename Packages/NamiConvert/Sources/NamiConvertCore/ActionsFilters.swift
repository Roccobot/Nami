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
        let count = min(a.count, b.count), block = 1 << 20
        a.withUnsafeMutableBufferPointer { pa in
            b.withUnsafeBufferPointer { pb in
                // Each block is whole pixels, and no value depends on another pixel.
                DispatchQueue.concurrentPerform(iterations: (count + block - 1) / block) { n in
                    for i in n * block..<min((n + 1) * block, count) where i % 4 != 3 {
                        let d = Int(pa[i]) - Int(pb[i])
                        if abs(d) > threshold {
                            pa[i] = T(min(max(Double(pa[i]) + Double(d) * amount, 0), Double(pa[i | 3])))
                        }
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
            let d = distance(step, canvas: canvas, inPixels: { CGSize(width: step.number("offsetX"), height: step.number("offsetY")) })
            let o = kit.anchoredOrigin(step.text("anchor"), item: mark.extent.size, canvas: canvas, dx: d.width, dy: d.height)
            w.image = faded(mark).transformed(by: CGAffineTransform(translationX: o.x, y: o.y)).composited(over: img).cropped(to: img.extent)

        case .text:
            let content = namer.expand(step.text("text"), file: file, outputSize: canvas)
            guard !content.isEmpty, let text = try renderText(content, step: step, canvas: canvas) else { return }
            let anchor = step.text("anchor")
            let d = distance(step, canvas: canvas, inPixels: {
                ImageToolkit.inset(anchor, x: CGFloat(step.number("marginX")), y: CGFloat(step.number("marginY")))
            })
            var o = kit.anchoredOrigin(anchor, item: text.box.size, canvas: canvas, dx: d.width, dy: d.height)
            let top = anchor.hasPrefix("top"), bottom = anchor.hasPrefix("bottom")
            if let band = top ? w.frame?.top : bottom ? w.frame?.bottom : nil, band >= 1 {
                // On a frame, a text at the top or at the bottom is in the middle of the band. A text taller
                // than the band goes over the picture, never out of it.
                let middle = top ? canvas.height - band / 2 : band / 2
                var y = middle - text.box.height / 2
                if top { y = min(y, canvas.height - text.box.height) } else { y = max(y, text.below) }
                o.y = (y - CGFloat(shift(step, "shiftY", canvas: canvas))).rounded()
            } else if bottom, step.text("unit") == "percent" {
                // The text stands on its baseline: the letters that go below it stay in the picture.
                o.y = max(o.y, text.below.rounded(.up))
            }
            w.image = text.layer.transformed(by: CGAffineTransform(translationX: o.x - text.box.minX, y: o.y - text.box.minY))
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

    /// A fine adjustment of a position, in pixels: a share of the longest side.
    private func shift(_ step: ActionStep, _ key: String, canvas: CGSize) -> Double {
        step.text("unit") == "percent" ? Double(max(canvas.width, canvas.height)) * step.number(key) / 100 : 0
    }

    /// How far an anchored object is moved, in screen coordinates: away from the edges by one share
    /// of the longest side, the same on both axes, then by the two adjustments. An action that still
    /// has its measures in pixels gives them itself.
    private func distance(_ step: ActionStep, canvas: CGSize, inPixels: () -> CGSize) -> CGSize {
        guard step.text("unit") == "percent" else { return inPixels() }
        let away = max(canvas.width, canvas.height) * CGFloat(step.number("distance")) / 100
        let d = ImageToolkit.inset(step.text("anchor"), x: away, y: away)
        return CGSize(width: d.width + CGFloat(shift(step, "shiftX", canvas: canvas)),
                      height: d.height + CGFloat(shift(step, "shiftY", canvas: canvas)))
    }

    /// A text drawn in a transparent layer.
    private struct TextLayer {
        var layer: CIImage
        /// The part of the layer that is placed: from the baseline of the last line to the height of
        /// the capitals of the first, or the background when there is one. The shadow is outside.
        var box: CGRect
        /// How far the letters go below the box.
        var below: CGFloat = 0
    }

    /// Draws the text with Core Text.
    private func renderText(_ string: String, step: ActionStep, canvas: CGSize) throws -> TextLayer? {
        let share = CGFloat(step.number("sizePercent")) / 100
        var size: CGFloat
        switch step.text("sizeUnit") {
        case "percentHeight": size = canvas.height * share
        case "percentWidth": size = canvas.width * share
        case "percentShortest": size = min(canvas.width, canvas.height) * share
        case "percentLongest": size = max(canvas.width, canvas.height) * share
        default: size = CGFloat(step.number("size"))
        }
        size = max(size, 1)
        let relative = step.text("unit") == "percent"
        let blur = relative ? size * CGFloat(step.number("shadowSoftness")) / 100 : CGFloat(step.number("shadowBlur"))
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
        let hasGround = step.bool("background"), hasStrips = hasGround && step.text("backgroundShape") != "block"
        let padX: CGFloat = hasStrips ? size * TextStrips.pad : hasGround ? size * 0.3 : 0
        let padY: CGFloat = hasStrips ? size * TextStrips.over : padX
        let shadowPad: CGFloat = step.bool("shadow") ? blur * 2 + size * 0.1 : 0
        let layerW = ceil(textW + 2 * (padX + shadowPad)), layerH = ceil(textH + 2 * (padY + shadowPad))
        guard layerW >= 1, layerH >= 1 else { return nil }
        // The layer is drawn in memory: a text too large for it is an error to show, not a text to leave out.
        guard layerW.isFinite, layerH.isFinite, layerW < 40_000, layerH < 40_000, layerW * layerH <= 268_435_456 else {
            throw NamiConvertError.textTooLarge
        }
        let wPx = safeInt(layerW), hPx = safeInt(layerH)
        guard let ctx = CGContext(data: nil, width: wPx, height: hPx, bitsPerComponent: 8, bytesPerRow: 0, space: ColorSpaces.sRGB,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw NamiConvertError.textTooLarge }
        // The lines of a text on the right or in the middle are aligned the same way.
        let anchor = step.text("anchor").lowercased()
        let column: CGFloat = !relative || anchor.hasSuffix("left") ? 0 : (anchor.hasSuffix("right") ? 1 : 0.5)
        func start(_ i: Int) -> CGFloat { shadowPad + padX + (textW - CGFloat(widths[i])) * column }
        if hasGround {
            let b = step.color("backgroundColor")
            ctx.setFillColor(CGColor(srgbRed: b.red, green: b.green, blue: b.blue, alpha: b.alpha))
            if hasStrips {
                // A line without words has no strip, and parts those around it.
                var groups: [[TextStrips.Row]] = [[]]
                for i in lines.indices {
                    guard widths[i] > 0 else { groups.append([]); continue }
                    let top = shadowPad + padY + CGFloat(i) * lineHeight
                    groups[groups.count - 1].append(TextStrips.Row(left: start(i) - padX, right: start(i) + CGFloat(widths[i]) + padX, top: top, bottom: top + lineHeight))
                }
                ctx.saveGState()
                ctx.translateBy(x: 0, y: CGFloat(hPx))
                ctx.scaleBy(x: 1, y: -1)
                ctx.addPath(TextStrips.path(groups.map { TextStrips.even($0, size: size) }, size: size))
                ctx.fillPath()
                ctx.restoreGState()
            } else {
                ctx.fill(CGRect(x: shadowPad, y: shadowPad, width: textW + 2 * padX, height: textH + 2 * padY))
            }
        }
        if step.bool("shadow") {
            let s = step.color("shadowColor")
            ctx.setShadow(offset: CGSize(width: size * 0.05, height: -size * 0.05), blur: blur,
                          color: CGColor(srgbRed: s.red, green: s.green, blue: s.blue, alpha: s.alpha))
        }
        func baseline(_ i: Int) -> CGFloat { CGFloat(hPx) - shadowPad - padY - ascent - CGFloat(i) * lineHeight }
        for (i, line) in lines.enumerated() {
            ctx.textPosition = CGPoint(x: start(i), y: baseline(i))
            CTLineDraw(line, ctx)
        }
        guard let cg = ctx.makeImage() else { return nil }
        var text = TextLayer(layer: CIImage(cgImage: cg), box: CGRect(x: 0, y: 0, width: wPx, height: hPx))
        if relative {
            if hasGround {
                text.box = CGRect(x: shadowPad, y: shadowPad, width: textW + 2 * padX, height: textH + 2 * padY)
            } else {
                let low = baseline(lines.count - 1)
                text.box = CGRect(x: shadowPad, y: low, width: textW, height: baseline(0) + CTFontGetCapHeight(font) - low)
                text.below = descent
            }
        }
        let angle = step.number("angle")
        if angle != 0 {
            let turn = CGAffineTransform(rotationAngle: -CGFloat(angle) * .pi / 180)
            text = TextLayer(layer: text.layer.transformed(by: turn), box: text.box.applying(turn))
        }
        return text
    }
}
