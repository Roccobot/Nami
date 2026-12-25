import Foundation
import CoreImage
import CoreGraphics
import Accelerate

/// How the frames of a file become pixels. It is decided on the first frame and holds for all of them when
/// the format has one canvas: an animation has one color space, one depth and one kind of pixel.
struct RenderPlan {
    /// Space of the values written in the buffer.
    var space: CGColorSpace
    /// Space the image declares: a device space when the file must carry no profile.
    var label: CGColorSpace
    /// 16 bits per channel.
    var deep: Bool
    var gray: Bool
    var intent: CGColorRenderingIntent
    /// A gray picture was asked of a format written as RGB: the colors are reduced to their light.
    var lightOnly = false
}

/// Pixels of a rendered frame in memory owned by the module: rows without padding, premultiplied alpha,
/// 16-bit values in the byte order of the Mac. One buffer per frame, never copied: it becomes the image.
final class RawFrame {
    private(set) var bytes: UnsafeMutableRawPointer
    let width: Int
    let height: Int
    /// 4 (RGBA), 2 (gray and alpha) or 1 (gray).
    private(set) var channels: Int
    let deep: Bool
    /// No pixel is transparent, not even in part.
    var isOpaque = false
    private var owned = true

    var bytesPerPixel: Int { channels * (deep ? 2 : 1) }
    var rowBytes: Int { width * bytesPerPixel }
    var byteCount: Int { rowBytes * height }

    init(width: Int, height: Int, channels: Int, deep: Bool) throws {
        let (pixels, o1) = width.multipliedReportingOverflow(by: height)
        let (count, o2) = pixels.multipliedReportingOverflow(by: channels * (deep ? 2 : 1))
        guard width > 0, height > 0, !o1, !o2, let p = calloc(count, 1) else { throw NamiConvertError.imageTooLarge }
        bytes = p
        self.width = width; self.height = height; self.channels = channels; self.deep = deep
    }

    deinit { if owned { free(bytes) } }

    /// Core Image format of the buffer.
    var ciFormat: CIFormat {
        switch channels {
        case 1: return deep ? .L16 : .L8
        case 2: return deep ? .LA16 : .LA8
        default: return deep ? .RGBA16 : .RGBA8
        }
    }

    /// Looks at the alpha of every pixel: true when none is transparent, not even in part.
    func scanOpaque() -> Bool {
        let n = width * height
        switch (channels, deep) {
        case (1, _):
            return true
        case (4, false):
            // vImage counts the values of the four channels in one pass: the last one is the alpha.
            var buffer = vImage_Buffer(data: bytes, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: rowBytes)
            var red = [vImagePixelCount](repeating: 0, count: 256)
            var green = red, blue = red, alpha = red
            let error: vImage_Error = red.withUnsafeMutableBufferPointer { c0 in
                green.withUnsafeMutableBufferPointer { c1 in
                    blue.withUnsafeMutableBufferPointer { c2 in
                        alpha.withUnsafeMutableBufferPointer { c3 in
                            var table: [UnsafeMutablePointer<vImagePixelCount>?] = [c0.baseAddress, c1.baseAddress, c2.baseAddress, c3.baseAddress]
                            return table.withUnsafeMutableBufferPointer {
                                vImageHistogramCalculation_ARGB8888(&buffer, $0.baseAddress!, vImage_Flags(kvImageNoFlags))
                            }
                        }
                    }
                }
            }
            if error == kvImageNoError { return alpha[255] == vImagePixelCount(n) }
            let p = bytes.assumingMemoryBound(to: UInt32.self)
            for i in 0..<n where p[i] >> 24 != 0xFF { return false }
            return true
        case (4, true):
            let p = bytes.assumingMemoryBound(to: UInt64.self)
            for i in 0..<n where p[i] >> 48 != 0xFFFF { return false }
            return true
        case (2, false):
            let p = bytes.assumingMemoryBound(to: UInt16.self)
            for i in 0..<n where p[i] >> 8 != 0xFF { return false }
            return true
        default:
            let p = bytes.assumingMemoryBound(to: UInt32.self)
            for i in 0..<n where p[i] >> 16 != 0xFFFF { return false }
            return true
        }
    }

    /// Gray and alpha become gray alone: the gray values move to the front of the buffer, which gets shorter.
    private func dropGrayAlpha() {
        guard channels == 2, owned else { return }
        let n = width * height
        if deep {
            let p = bytes.assumingMemoryBound(to: UInt16.self)
            for i in 0..<n { p[i] = p[2 * i] }
        } else {
            let p = bytes.assumingMemoryBound(to: UInt8.self)
            for i in 0..<n { p[i] = p[2 * i] }
        }
        channels = 1
        if let shorter = realloc(bytes, byteCount) { bytes = shorter }
    }

    /// The frame as an image. With `opaque` the image has no alpha channel, so the file has none either.
    /// The memory passes to the image: the frame cannot be used afterwards.
    func makeImage(space: CGColorSpace, opaque: Bool) throws -> CGImage {
        guard owned else { throw NamiConvertError.renderFailed }
        if channels == 2 && opaque { dropGrayAlpha() }
        let bits = deep ? 16 : 8
        var info: UInt32
        switch channels {
        case 1: info = CGImageAlphaInfo.none.rawValue
        case 2: info = CGImageAlphaInfo.premultipliedLast.rawValue
        default: info = (opaque ? CGImageAlphaInfo.noneSkipLast : CGImageAlphaInfo.premultipliedLast).rawValue
        }
        if deep { info |= CGBitmapInfo.byteOrder16Little.rawValue }
        guard let provider = CGDataProvider(dataInfo: nil, data: bytes, size: byteCount,
                                            releaseData: { _, data, _ in free(UnsafeMutableRawPointer(mutating: data)) }) else {
            throw NamiConvertError.renderFailed
        }
        owned = false
        guard let image = CGImage(width: width, height: height, bitsPerComponent: bits, bitsPerPixel: bits * channels,
                                  bytesPerRow: rowBytes, space: space, bitmapInfo: CGBitmapInfo(rawValue: info),
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else {
            throw NamiConvertError.renderFailed
        }
        return image
    }
}

extension ImageToolkit {
    /// Renders `image` into `frame`, in the color space given. Returns true when the pixels are known to
    /// have no transparency without looking at them.
    @discardableResult
    func render(_ image: CIImage, from rect: CGRect, into frame: RawFrame, space: CGColorSpace) throws -> Bool {
        let format = frame.ciFormat
        if rendersDirectly(format) {
            context.render(image, toBitmap: frame.bytes, rowBytes: frame.rowBytes, bounds: rect, format: format, colorSpace: space)
            return false
        }
        return try renderThroughImage(image, from: rect, into: frame, space: space)
    }

    /// The way round for a kind of pixel that Core Image does not write into a buffer on this Mac: it makes
    /// an image, and its rows are copied.
    func renderThroughImage(_ image: CIImage, from rect: CGRect, into frame: RawFrame, space: CGColorSpace) throws -> Bool {
        guard let cg = context.createCGImage(image, from: rect, format: frame.ciFormat, colorSpace: space),
              cg.width == frame.width, cg.height == frame.height, cg.bitsPerPixel == frame.bytesPerPixel * 8,
              let data = cg.dataProvider?.data, let source = CFDataGetBytePtr(data) else {
            throw NamiConvertError.renderFailed
        }
        let stride = cg.bytesPerRow, row = frame.rowBytes
        guard stride >= row, CFDataGetLength(data) >= stride * (frame.height - 1) + row else { throw NamiConvertError.renderFailed }
        for y in 0..<frame.height { memcpy(frame.bytes + y * row, source + y * stride, row) }
        switch cg.alphaInfo {
        case .none, .noneSkipLast, .noneSkipFirst: return true
        default: return false
        }
    }

    /// Core Image writes this kind of pixel straight into a buffer. It is tried once, on two pixels, and
    /// remembered: a format that is not supported would leave the buffer as it was, without an error.
    func rendersDirectly(_ format: CIFormat) -> Bool {
        probeLock.lock(); defer { probeLock.unlock() }
        if let known = directFormats[format.rawValue] { return known }
        let result = probe(format)
        directFormats[format.rawValue] = result
        return result
    }

    private func probe(_ format: CIFormat) -> Bool {
        let colors: Int, alpha: Bool, deep: Bool
        switch format {
        case .RGBA8: (colors, alpha, deep) = (3, true, false)
        case .RGBA16: (colors, alpha, deep) = (3, true, true)
        case .LA8: (colors, alpha, deep) = (1, true, false)
        case .LA16: (colors, alpha, deep) = (1, true, true)
        case .L8: (colors, alpha, deep) = (1, false, false)
        case .L16: (colors, alpha, deep) = (1, false, true)
        default: return false
        }
        let sample = deep ? 2 : 1
        let pixel = (colors + (alpha ? 1 : 0)) * sample
        // A mid gray, opaque, next to a transparent pixel.
        let gray = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1)).cropped(to: CGRect(x: 0, y: 0, width: 1, height: 1))
        let clear = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: CGRect(x: 1, y: 0, width: 1, height: 1))
        let image = gray.composited(over: clear)
        var buffer = [UInt8](repeating: 0x55, count: pixel * 2)
        let space = colors == 1 ? ColorSpaces.gray : ColorSpaces.sRGB
        buffer.withUnsafeMutableBytes {
            context.render(image, toBitmap: $0.baseAddress!, rowBytes: pixel * 2, bounds: CGRect(x: 0, y: 0, width: 2, height: 1),
                           format: format, colorSpace: space)
        }
        func value(_ index: Int) -> Int {
            let o = index * sample
            return deep ? (Int(buffer[o]) | Int(buffer[o + 1]) << 8) >> 8 : Int(buffer[o])
        }
        for c in 0..<colors where !(32...224).contains(value(c)) { return false }
        if alpha && value(colors) != 0xFF { return false }
        // The transparent pixel is all zeros (premultiplied); without an alpha channel it is black.
        return buffer[pixel...].allSatisfy { $0 == 0 }
    }
}
