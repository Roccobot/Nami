import Foundation
import CoreGraphics

/// Estimates the memory a file takes while it is converted, from its size and from the chain of actions,
/// before any pixel is read. The estimate decides how many files are worked on together; it refuses nothing.
enum MemoryEstimate {
    /// Largest area the image takes along the chain, in pixels, and the size it has at the end.
    /// The steps are followed with the same rules the actions use; where the result depends on the
    /// pixels (automatic crop, deskew), the larger outcome is taken.
    static func sizes(source: CGSize, dpi: Double, steps: [ActionStep]) -> (peak: Double, final: CGSize) {
        func usable(_ v: Double) -> Double { v.isFinite ? max(1, v) : 1 }
        var W = usable(Double(source.width)), H = usable(Double(source.height))
        var resolution = dpi
        var peak = W * H

        func set(_ w: Double, _ h: Double) {
            W = usable(w); H = usable(h)
            peak = max(peak, W * H)
        }
        /// A rotation by an angle that is not a right one: the canvas grows to the box around the image.
        func rotate(_ degrees: Double, autoCrop: Bool) {
            let t = degrees * .pi / 180, c = abs(cos(t)), s = abs(sin(t))
            let boxW = W * c + H * s, boxH = W * s + H * c
            peak = max(peak, boxW * boxH)
            if autoCrop {
                let k = ResizeMath.rotationCropScale(width: W, height: H, degrees: degrees)
                set(W * k, H * k)
            } else {
                set(boxW, boxH)
            }
        }

        for step in steps where step.isEnabled {
            switch step.kind {
            case .resize:
                let size = CGSize(width: W, height: H)
                if let target = ResizeMath.targetSize(
                    source: size, mode: step.text("mode"), unit: step.text("unit"),
                    width: step.number("width"), height: step.number("height"), megapixels: step.number("megapixels"),
                    keepRatio: step.bool("keepRatio"), followOrientation: step.bool("followOrientation"), dpi: resolution),
                   ResizeMath.shouldResize(source: size, target: target, scaling: step.text("scaling")) {
                    set(Double(target.width), Double(target.height))
                }

            case .crop:
                func measure(_ key: String, _ side: Double) -> Double {
                    step.text("unit") == "percent" ? (side * step.number(key + "Percent") / 100).rounded() : Double(step.int(key))
                }
                if step.text("method") == "edges" {
                    set(W - measure("left", W) - measure("right", W), H - measure("top", H) - measure("bottom", H))
                } else {
                    set(min(W, measure("width", W)), min(H, measure("height", H)))
                }

            case .canvasResize:
                switch step.text("mode") {
                case "squareLongest": set(max(W, H), max(W, H))
                case "squareShortest": set(min(W, H), min(W, H))
                default:
                    var w = step.number("width"), h = step.number("height")
                    if step.text("unit") == "percent" { w = (W * w / 100).rounded(); h = (H * h / 100).rounded() }
                    if step.text("mode") == "relative" { set(W + w, H + h) } else { set(w, h) }
                }

            case .rotate:
                let apply = step.text("apply")
                if (apply == "portraitOnly" && !(H > W)) || (apply == "landscapeOnly" && !(W > H)) { break }
                var angle = step.number("angle")
                if !step.bool("smooth") { angle = angle.rounded(.towardZero) }
                let turn = (angle.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
                if turn == 90 || turn == 270 {
                    set(H, W)
                } else if turn != 0 && turn != 180 {
                    rotate(angle, autoCrop: step.bool("autoCrop"))
                }

            case .losslessRotate:
                if OrientationMath.code(forTransform: step.text("transform")) >= 5 { set(H, W) }

            case .deskew:
                rotate(step.number("maxAngle"), autoCrop: false)

            case .addBorder:
                if step.bool("enlargeCanvas") {
                    let b = Double(ResizeMath.borderWidth(step, width: W, height: H))
                    set(W + 2 * b, H + 2 * b)
                }

            case .aspectPad:
                guard var ratio = ResizeMath.aspectRatio(step.text("ratio")) else { break }
                switch step.text("orientation") {
                case "landscape": ratio = max(ratio, 1 / ratio)
                case "portrait": ratio = min(ratio, 1 / ratio)
                default: if (W >= H) != (ratio >= 1) { ratio = 1 / ratio }
                }
                if W / H < ratio { set((H * ratio).rounded(), H) } else { set(W, (W / ratio).rounded()) }

            case .blurredFrame:
                var canvasW = max(W, H), canvasH = max(W, H)
                switch step.text("canvas") {
                case "sameAsImage": canvasW = W; canvasH = H
                case "custom": canvasW = max(2, step.number("width")); canvasH = max(2, step.number("height"))
                default: break
                }
                // The blurred ground is the image enlarged until it covers the canvas.
                let fill = max(canvasW / W, canvasH / H)
                peak = max(peak, W * fill * H * fill)
                set(canvasW, canvasH)

            case .setResolution:
                let d = step.number("dpi")
                if step.bool("keepPrintSize"), resolution > 0, d != resolution {
                    let f = d / resolution
                    set((W * f).rounded(), (H * f).rounded())
                }
                resolution = d

            default:
                break
            }
        }
        return (peak, CGSize(width: W, height: H))
    }

    /// Bytes per pixel that the encoders heavier than the drawing need while they write, the frame included.
    private static func encoderBytes(_ format: OutputFormat) -> Double {
        switch format {
        case .libavif, .libheif: return 44
        case .jpegli: return 20
        default: return 0
        }
    }

    /// Bytes for a file: the working copies of the largest size along the chain (decoded pixels,
    /// half-float tiles, the rendered frame), plus the frames of an animation after the first, which
    /// stay in memory together until the file is written.
    static func bytes(source: CGSize, dpi: Double, frames: Int, deep: Bool, steps: [ActionStep], format: OutputFormat) -> UInt64 {
        let s = sizes(source: source, dpi: dpi, steps: steps)
        let last = Double(s.final.width) * Double(s.final.height)
        // The libraries take the pixels in a second buffer, without premultiplication.
        let copies: Double = format.isWrittenByLibrary ? 2 : 1
        let perFrame = last * (deep && format.writesSixteenBits ? 8 : 4) * copies
        let total = max(s.peak * 16, last * encoderBytes(format)) + Double(max(frames, 1) - 1) * perFrame
        guard total.isFinite, total >= 0 else { return .max }
        return total >= 1.8e19 ? .max : UInt64(total)
    }
}
