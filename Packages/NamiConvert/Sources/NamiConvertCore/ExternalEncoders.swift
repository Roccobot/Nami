import Foundation
import ImageIO
import CoreGraphics
import Accelerate
import libwebp
import CJXL
import CEncoders

/// Frames ready for the encoder of a library: pixels without premultiplication,
/// color profile to embed and metadata as EXIF and XMP blocks.
struct EncoderInput {
    var frames: [CGImage]
    /// Duration of each frame in seconds (animations only).
    var delays: [Double]
    /// Repetitions of the animation: 0 = forever.
    var loopCount: Int
    var metadata: CGImageMetadata
    var orientation: UInt32
    var dpi: Double = 0
    var width: Int { frames.first?.width ?? 0 }
    var height: Int { frames.first?.height ?? 0 }
    var isAnimated: Bool { frames.count > 1 }
    var isSRGB: Bool { frames.first.map { PixelExtractor.iccProfile(of: $0) == nil } ?? true }

    /// Duration of a frame in milliseconds, inside what every animated format can hold.
    static func milliseconds(_ seconds: Double?) -> Int {
        max(10, Int((GIFSettings.delay(seconds ?? 0.1) * 1000).rounded()))
    }
}

/// RGBA or RGB pixels in memory, without premultiplication, in the color space of the frame.
/// The memory is the one vImage filled: it is not copied, and it is freed with the object.
final class StraightPixels {
    let base: UnsafeMutableRawPointer
    let width: Int
    let height: Int
    let bytesPerRow: Int
    let bits: Int
    let channels: Int
    let hasAlpha: Bool
    var byteCount: Int { bytesPerRow * height }

    init(base: UnsafeMutableRawPointer, width: Int, height: Int, bytesPerRow: Int, bits: Int, channels: Int, hasAlpha: Bool) {
        self.base = base; self.width = width; self.height = height
        self.bytesPerRow = bytesPerRow; self.bits = bits; self.channels = channels; self.hasAlpha = hasAlpha
    }

    deinit { free(base) }
}

enum PixelExtractor {
    /// Color space in which the pixels are read: that of the image when it is RGB, otherwise sRGB.
    static func colorSpace(of image: CGImage) -> CGColorSpace {
        if let cs = image.colorSpace, cs.model == .rgb { return cs }
        return ColorSpaces.sRGB
    }

    /// ICC profile to embed: none for images without a profile and, unless it is asked for, for sRGB,
    /// which WebP, JPEG XL, AVIF and HEIC state without a profile.
    static func iccProfile(of image: CGImage, evenSRGB: Bool = false) -> Data? {
        guard let cs = image.colorSpace, cs.model == .rgb || (evenSRGB && cs.model == .monochrome) else { return nil }
        if !evenSRGB, let name = cs.name as String?, name == (CGColorSpace.sRGB as String) { return nil }
        if CFEqual(cs, CGColorSpaceCreateDeviceRGB()) || CFEqual(cs, CGColorSpaceCreateDeviceGray()) { return nil }
        guard let icc = cs.copyICCData() as Data?, !icc.isEmpty else { return nil }
        return icc
    }

    static func hasAlpha(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return false
        default: return true
        }
    }

    /// Reads the pixels with vImage, which converts format and alpha in a single pass.
    /// With `dropAlpha` it returns only the colors, for images without transparency; with `gray`, one
    /// channel in place of three for a gray image.
    static func pixels(_ image: CGImage, bits: Int, dropAlpha: Bool = false, gray: Bool = false) throws -> StraightPixels {
        let deep = bits > 8
        let oneChannel = gray && image.colorSpace?.model == .monochrome
        let channels = (oneChannel ? 1 : 3) + (dropAlpha ? 0 : 1)
        var info = CGBitmapInfo(rawValue: dropAlpha ? CGImageAlphaInfo.none.rawValue : CGImageAlphaInfo.last.rawValue)
        if deep { info.insert(.byteOrder16Little) }
        guard var format = vImage_CGImageFormat(bitsPerComponent: deep ? 16 : 8, bitsPerPixel: (deep ? 16 : 8) * channels,
                                                colorSpace: oneChannel ? image.colorSpace! : colorSpace(of: image), bitmapInfo: info) else {
            throw NamiConvertError.renderFailed
        }
        var buffer = vImage_Buffer()
        let err = vImageBuffer_InitWithCGImage(&buffer, &format, nil, image, vImage_Flags(kvImageNoFlags))
        guard err == kvImageNoError, let base = buffer.data else {
            free(buffer.data)
            throw NamiConvertError.renderFailed
        }
        return StraightPixels(base: base, width: Int(buffer.width), height: Int(buffer.height), bytesPerRow: buffer.rowBytes,
                              bits: deep ? 16 : 8, channels: channels, hasAlpha: !dropAlpha && hasAlpha(image))
    }
}

/// Metadata blocks for the containers that do not go through ImageIO.
enum MetadataBlobs {
    /// XMP packet with everything left in the metadata (IPTC included).
    static func xmp(_ md: CGImageMetadata) -> Data? {
        guard !(MetadataBlocks.topLevelPaths(md).isEmpty), let d = CGImageMetadataCreateXMPData(md, nil) as Data?, !d.isEmpty else { return nil }
        return d
    }

    /// EXIF data (from the TIFF header on), generated by ImageIO with a JPEG of 1×1 pixel.
    /// The pixel dimensions are then corrected with the real ones.
    static func exif(_ md: CGImageMetadata, of input: EncoderInput) -> Data? {
        guard MetadataBlocks.topLevelPaths(md).contains(where: { MetadataBlocks.exifPrefixes.contains(MetadataBlocks.prefix($0)) }) else { return nil }
        guard let out = tinyJPEG(md) else { return nil }
        guard var tiff = app1Exif(out) else { return nil }
        patch(&tiff, width: input.width, height: input.height, sRGB: input.isSRGB)
        return tiff
    }

    /// A JPEG of 1×1 pixel written by ImageIO with this metadata: its segments are the ones a JPEG needs.
    private static func tinyJPEG(_ md: CGImageMetadata) -> Data? {
        guard let ctx = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0, space: ColorSpaces.sRGB,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue), let one = ctx.makeImage() else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out as CFMutableData, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImageAndMetadata(dest, one, md, nil)
        return CGImageDestinationFinalize(dest) ? out as Data : nil
    }

    private static let exifHeader: [UInt8] = [0x45, 0x78, 0x69, 0x66, 0, 0]

    /// The segments of a JPEG before its pixels: marker and content, without the two bytes of the length.
    static func segments(_ jpeg: Data) -> [(marker: UInt8, content: Data)] {
        let b = [UInt8](jpeg)
        var found: [(UInt8, Data)] = []
        var i = 2
        while i + 4 <= b.count, b[i] == 0xFF {
            let marker = b[i + 1]
            if marker == 0xDA || marker == 0xD9 { break }
            let len = Int(b[i + 2]) << 8 | Int(b[i + 3])
            let start = i + 4, end = i + 2 + len
            guard end <= b.count, len >= 2 else { break }
            found.append((marker, Data(b[start..<end])))
            i = end
        }
        return found
    }

    /// Extracts the content of the APP1 'Exif\0\0' segment of a JPEG.
    static func app1Exif(_ jpeg: Data) -> Data? {
        segments(jpeg).first { $0.marker == 0xE1 && $0.content.count > 6 && $0.content.prefix(6).elementsEqual(exifHeader) }
            .map { Data($0.content.dropFirst(6)) }
    }

    /// The whole segments that hold EXIF, XMP (long ones too) and IPTC, as ImageIO writes them in a JPEG.
    static func jpegSegments(_ md: CGImageMetadata, of input: EncoderInput) -> Data? {
        guard !MetadataBlocks.topLevelPaths(md).isEmpty, let tiny = tinyJPEG(md) else { return nil }
        var out = Data()
        for (marker, content) in segments(tiny) where marker == 0xE1 || marker == 0xED {
            var content = content
            if content.prefix(6).elementsEqual(exifHeader) {
                var tiff = Data(content.dropFirst(6))
                patch(&tiff, width: input.width, height: input.height, sRGB: input.isSRGB)
                content = Data(exifHeader) + tiff
            }
            let length = content.count + 2
            out.append(contentsOf: [0xFF, marker, UInt8(length >> 8), UInt8(length & 0xFF)])
            out.append(content)
        }
        return out.isEmpty ? nil : out
    }

    /// Rewrites ColorSpace, PixelXDimension and PixelYDimension (0xA001-0xA003) in the EXIF sub-IFD.
    /// EXIF has one value for sRGB and one for every other profile.
    static func patch(_ tiff: inout Data, width: Int, height: Int, sRGB: Bool) {
        var b = [UInt8](tiff)
        guard b.count >= 8 else { return }
        let little = b[0] == 0x49
        func u16(_ o: Int) -> Int { o + 2 <= b.count ? (little ? Int(b[o]) | Int(b[o + 1]) << 8 : Int(b[o]) << 8 | Int(b[o + 1])) : 0 }
        func u32(_ o: Int) -> Int { o + 4 <= b.count ? (little ? u16(o) | u16(o + 2) << 16 : u16(o) << 16 | u16(o + 2)) : 0 }
        func put16(_ o: Int, _ v: Int) { if little { b[o] = UInt8(v & 0xFF); b[o + 1] = UInt8(v >> 8 & 0xFF) } else { b[o] = UInt8(v >> 8 & 0xFF); b[o + 1] = UInt8(v & 0xFF) } }
        func put32(_ o: Int, _ v: Int) { if little { put16(o, v & 0xFFFF); put16(o + 2, v >> 16) } else { put16(o, v >> 16); put16(o + 2, v & 0xFFFF) } }
        func entries(_ ifd: Int) -> [(tag: Int, type: Int, at: Int)] {
            guard ifd > 0, ifd + 2 <= b.count else { return [] }
            return (0..<u16(ifd)).compactMap { k in
                let e = ifd + 2 + k * 12
                return e + 12 <= b.count ? (u16(e), u16(e + 2), e) : nil
            }
        }
        guard let exifIFD = entries(u32(4)).first(where: { $0.tag == 0x8769 }).map({ u32($0.at + 8) }) else { return }
        for e in entries(exifIFD) where e.tag == 0xA001 && e.type == 3 { put16(e.at + 8, sRGB ? 1 : 0xFFFF) }
        for e in entries(exifIFD) where e.tag == 0xA002 || e.tag == 0xA003 {
            let v = e.tag == 0xA002 ? width : height
            if e.type == 3 { put16(e.at + 8, min(v, 0xFFFF)); put16(e.at + 10, 0) } else if e.type == 4 { put32(e.at + 8, v) }
        }
        tiff = Data(b)
    }
}

// MARK: - WebP (libwebp)

private extension WebPPresetKind {
    var value: WebPPreset {
        switch self {
        case .standard: return WEBP_PRESET_DEFAULT
        case .picture: return WEBP_PRESET_PICTURE
        case .photo: return WEBP_PRESET_PHOTO
        case .drawing: return WEBP_PRESET_DRAWING
        case .icon: return WEBP_PRESET_ICON
        case .text: return WEBP_PRESET_TEXT
        }
    }
}

enum WebPEncoder {
    static func encode(_ input: EncoderInput, settings unchecked: WebPSettings) throws -> Data {
        let settings = unchecked.normalized
        guard !input.frames.isEmpty else { throw NamiConvertError.writeFailed }
        var config = WebPConfig()
        // The preset comes first: it sets the values that the choices below may change.
        guard WebPConfigPreset(&config, settings.preset.value, Float(settings.quality)) != 0 else { throw NamiConvertError.writeFailed }
        config.lossless = settings.lossless ? 1 : 0
        config.quality = Float(settings.quality)
        config.method = Int32(settings.method)
        config.thread_level = 1
        // Lossless: the colors under the transparent pixels stay those of the original.
        if settings.lossless {
            config.exact = 1
        } else {
            config.filter_strength = Int32(settings.filterStrength)
            config.filter_sharpness = Int32(settings.filterSharpness)
            config.use_sharp_yuv = settings.sharpYUV ? 1 : 0
            if settings.targetSize > 0 {
                config.target_size = Int32(clamping: settings.targetSize * 1000 / input.frames.count)
                config.pass = 6
            }
        }
        guard WebPValidateConfig(&config) != 0 else { throw NamiConvertError.writeFailed }

        var bitstream: Data
        if input.isAnimated {
            var opts = WebPAnimEncoderOptions()
            guard WebPAnimEncoderOptionsInit(&opts) != 0 else { throw NamiConvertError.writeFailed }
            opts.anim_params.loop_count = Int32(GIFSettings.loops(input.loopCount))
            opts.allow_mixed = 0
            guard let enc = WebPAnimEncoderNew(Int32(clamping: input.width), Int32(clamping: input.height), &opts) else {
                throw NamiConvertError.writeFailed
            }
            defer { WebPAnimEncoderDelete(enc) }
            var timestamp = 0
            for (i, frame) in input.frames.enumerated() {
                var pic = try picture(frame, input: input)
                defer { WebPPictureFree(&pic) }
                guard WebPAnimEncoderAdd(enc, &pic, Int32(clamping: timestamp), &config) != 0 else { throw NamiConvertError.writeFailed }
                timestamp += EncoderInput.milliseconds(input.delays[safe: i])
            }
            guard WebPAnimEncoderAdd(enc, nil, Int32(clamping: timestamp), nil) != 0 else { throw NamiConvertError.writeFailed }
            var out = WebPData()
            WebPDataInit(&out)
            defer { WebPDataClear(&out) }
            guard WebPAnimEncoderAssemble(enc, &out) != 0, let bytes = out.bytes else { throw NamiConvertError.writeFailed }
            bitstream = Data(bytes: bytes, count: out.size)
        } else {
            var pic = try picture(input.frames[0], input: input)
            defer { WebPPictureFree(&pic) }
            var writer = WebPMemoryWriter()
            WebPMemoryWriterInit(&writer)
            defer { WebPMemoryWriterClear(&writer) }
            let ok: Int32 = withUnsafeMutablePointer(to: &writer) { wp in
                pic.writer = WebPMemoryWrite
                pic.custom_ptr = UnsafeMutableRawPointer(wp)
                return WebPEncode(&config, &pic)
            }
            guard ok != 0, let mem = writer.mem else { throw NamiConvertError.writeFailed }
            bitstream = Data(bytes: mem, count: writer.size)
        }
        return try addChunks(bitstream, input: input)
    }

    private static func picture(_ image: CGImage, input: EncoderInput) throws -> WebPPicture {
        // Every frame has the size of the canvas: the frames are fitted to it before they get here.
        guard image.width == input.width, image.height == input.height else { throw NamiConvertError.renderFailed }
        let px = try PixelExtractor.pixels(image, bits: 8)
        var pic = WebPPicture()
        guard WebPPictureInit(&pic) != 0 else { throw NamiConvertError.writeFailed }
        pic.use_argb = 1
        pic.width = Int32(clamping: px.width)
        pic.height = Int32(clamping: px.height)
        // libwebp copies the pixels: the buffer must live until the import returns.
        let ok: Int32 = withExtendedLifetime(px) {
            let bytes = px.base.assumingMemoryBound(to: UInt8.self)
            return px.hasAlpha ? WebPPictureImportRGBA(&pic, bytes, Int32(clamping: px.bytesPerRow))
                               : WebPPictureImportRGBX(&pic, bytes, Int32(clamping: px.bytesPerRow))
        }
        guard ok != 0 else { WebPPictureFree(&pic); throw NamiConvertError.writeFailed }
        return pic
    }

    /// Color profile (ICCP), EXIF and XMP with libwebpmux.
    private static func addChunks(_ bitstream: Data, input: EncoderInput) throws -> Data {
        let icc = input.frames.first.flatMap { PixelExtractor.iccProfile(of: $0) }
        let exif = MetadataBlobs.exif(input.metadata, of: input)
        let xmp = MetadataBlobs.xmp(input.metadata)
        if icc == nil && exif == nil && xmp == nil { return bitstream }
        return try bitstream.withUnsafeBytes { raw -> Data in
            var data = WebPData(bytes: raw.bindMemory(to: UInt8.self).baseAddress, size: raw.count)
            guard let mux = WebPMuxCreate(&data, 1) else { throw NamiConvertError.writeFailed }
            defer { WebPMuxDelete(mux) }
            func set(_ fourcc: String, _ blob: Data?) throws {
                guard let blob = blob else { return }
                let err = blob.withUnsafeBytes { b -> WebPMuxError in
                    var chunk = WebPData(bytes: b.bindMemory(to: UInt8.self).baseAddress, size: b.count)
                    return WebPMuxSetChunk(mux, fourcc, &chunk, 1)
                }
                guard err == WEBP_MUX_OK else { throw NamiConvertError.writeFailed }
            }
            try set("ICCP", icc)
            try set("EXIF", exif)
            try set("XMP ", xmp)
            var out = WebPData()
            WebPDataInit(&out)
            defer { WebPDataClear(&out) }
            guard WebPMuxAssemble(mux, &out) == WEBP_MUX_OK, let bytes = out.bytes else { throw NamiConvertError.writeFailed }
            return Data(bytes: bytes, count: out.size)
        }
    }
}

// MARK: - JPEG XL (libjxl)

enum JXLEncoder {
    static func encode(_ input: EncoderInput, settings unchecked: JPEGXLSettings, threads: Int) throws -> Data {
        let settings = unchecked.normalized
        guard let enc = JxlEncoderCreate(nil) else { throw NamiConvertError.writeFailed }
        defer { JxlEncoderDestroy(enc) }
        let runner = JxlThreadParallelRunnerCreate(nil, max(1, threads))
        defer { if let r = runner { JxlThreadParallelRunnerDestroy(r) } }
        if let r = runner { try check(JxlEncoderSetParallelRunner(enc, JxlThreadParallelRunner, r)) }

        guard let first = input.frames.first else { throw NamiConvertError.writeFailed }
        let bits = first.bitsPerComponent > 8 ? 16 : 8
        let alpha = PixelExtractor.hasAlpha(first)
        let icc = PixelExtractor.iccProfile(of: first)

        var info = JxlBasicInfo()
        JxlEncoderInitBasicInfo(&info)
        info.xsize = UInt32(clamping: input.width)
        info.ysize = UInt32(clamping: input.height)
        info.bits_per_sample = UInt32(bits)
        info.num_color_channels = 3
        info.alpha_bits = alpha ? UInt32(bits) : 0
        info.num_extra_channels = alpha ? 1 : 0
        info.uses_original_profile = settings.lossless ? JXL_TRUE : JXL_FALSE
        info.orientation = JxlOrientation(rawValue: JxlOrientation.RawValue(min(max(input.orientation, 1), 8)))
        if input.isAnimated {
            info.have_animation = JXL_TRUE
            info.animation.tps_numerator = 1000
            info.animation.tps_denominator = 1
            info.animation.num_loops = UInt32(GIFSettings.loops(input.loopCount))
        }
        let exif = MetadataBlobs.exif(input.metadata, of: input)
        let xmp = MetadataBlobs.xmp(input.metadata)
        if exif != nil || xmp != nil { try check(JxlEncoderUseBoxes(enc)) }
        try check(JxlEncoderSetBasicInfo(enc, &info))
        if alpha {
            var eci = JxlExtraChannelInfo()
            JxlEncoderInitExtraChannelInfo(JXL_CHANNEL_ALPHA, &eci)
            eci.bits_per_sample = UInt32(bits)
            try check(JxlEncoderSetExtraChannelInfo(enc, 0, &eci))
        }
        if let icc = icc {
            try icc.withUnsafeBytes { try check(JxlEncoderSetICCProfile(enc, $0.bindMemory(to: UInt8.self).baseAddress, $0.count)) }
        } else {
            var ce = JxlColorEncoding()
            JxlColorEncodingSetToSRGB(&ce, JXL_FALSE)
            try check(JxlEncoderSetColorEncoding(enc, &ce))
        }
        // EXIF in JPEG XL: 4 bytes of offset (zero) before the TIFF header.
        if let exif = exif { try addBox(enc, "Exif", Data([0, 0, 0, 0]) + exif) }
        if let xmp = xmp { try addBox(enc, "xml ", xmp) }
        if exif != nil || xmp != nil { JxlEncoderCloseBoxes(enc) }

        guard let fs = JxlEncoderFrameSettingsCreate(enc, nil) else { throw NamiConvertError.writeFailed }
        try check(JxlEncoderFrameSettingsSetOption(fs, JXL_ENC_FRAME_SETTING_EFFORT, Int64(settings.effort)))
        if settings.lossless {
            try check(JxlEncoderSetFrameLossless(fs, JXL_TRUE))
        } else {
            // Full quality gives distance 0, which libjxl takes as lossless and refuses here: the
            // smallest distance of the scale is used.
            try check(JxlEncoderSetFrameDistance(fs, max(JxlEncoderDistanceFromQuality(Float(settings.quality)), 0.1)))
        }

        var format = JxlPixelFormat(num_channels: alpha ? 4 : 3, data_type: bits > 8 ? JXL_TYPE_UINT16 : JXL_TYPE_UINT8,
                                    endianness: JXL_LITTLE_ENDIAN, align: 0)
        for (i, frame) in input.frames.enumerated() {
            // Every frame has the size and the channels of the first one.
            guard frame.width == input.width, frame.height == input.height else { throw NamiConvertError.renderFailed }
            let px = try PixelExtractor.pixels(frame, bits: bits, dropAlpha: !alpha)
            format.align = px.bytesPerRow
            if input.isAnimated {
                var header = JxlFrameHeader()
                JxlEncoderInitFrameHeader(&header)
                header.duration = UInt32(EncoderInput.milliseconds(input.delays[safe: i]))
                try check(JxlEncoderSetFrameHeader(fs, &header))
            }
            // libjxl copies the pixels: the buffer must live until the call returns.
            try withExtendedLifetime(px) {
                try check(JxlEncoderAddImageFrame(fs, &format, px.base, px.byteCount))
            }
        }
        JxlEncoderCloseInput(enc)

        var out = Data(count: 1 << 16)
        var written = 0
        while true {
            var status = JXL_ENC_ERROR
            out.withUnsafeMutableBytes { raw in
                var next: UnsafeMutablePointer<UInt8>? = raw.bindMemory(to: UInt8.self).baseAddress! + written
                var avail = raw.count - written
                status = JxlEncoderProcessOutput(enc, &next, &avail)
                written = raw.count - avail
            }
            if status == JXL_ENC_NEED_MORE_OUTPUT {
                out.count *= 2
            } else if status == JXL_ENC_SUCCESS {
                break
            } else {
                throw NamiConvertError.writeFailed
            }
        }
        out.count = written
        return out
    }

    private static func addBox(_ enc: OpaquePointer, _ type: String, _ data: Data) throws {
        try type.withCString { box in
            try data.withUnsafeBytes { raw in
                try check(JxlEncoderAddBox(enc, box, raw.bindMemory(to: UInt8.self).baseAddress, raw.count, JXL_FALSE))
            }
        }
    }

    private static func check(_ s: JxlEncoderStatus) throws {
        guard s == JXL_ENC_SUCCESS else { throw NamiConvertError.writeFailed }
    }
}

// MARK: - JPEG, PNG, AVIF and HEIC with more options (jpegli, libpng, libavif, libheif)

enum LibraryEncoder {
    /// Writes a single image with the library of the format.
    static func encode(_ input: EncoderInput, format: OutputFormat, settings: FormatSettings, threads: Int) throws -> Data {
        guard let frame = input.frames.first else { throw NamiConvertError.writeFailed }
        let settings = settings.normalized
        let px = try PixelExtractor.pixels(frame, bits: frame.bitsPerComponent > 8 ? 16 : 8, dropAlpha: !format.supportsAlpha || !PixelExtractor.hasAlpha(frame),
                                           gray: format.writesGray)
        let container = format == .jpegli || format == .libpng
        let icc = PixelExtractor.iccProfile(of: frame, evenSRGB: container)
        let segments = format == .jpegli ? MetadataBlobs.jpegSegments(input.metadata, of: input) : nil
        let exif = format == .jpegli ? nil : MetadataBlobs.exif(input.metadata, of: input)
        let xmp = format == .jpegli ? nil : MetadataBlobs.xmp(input.metadata)

        var file = nami_file()
        let ok: Int32 = withExtendedLifetime(px) {
            withBytes(icc) { icc in withBytes(exif) { exif in withBytes(xmp) { xmp in withBytes(segments) { segments in
                var image = nami_image()
                image.pixels = UnsafeRawPointer(px.base)
                image.width = UInt32(px.width)
                image.height = UInt32(px.height)
                image.row_bytes = px.bytesPerRow
                image.channels = Int32(px.channels)
                image.bits = Int32(px.bits)
                image.orientation = Int32(input.orientation)
                image.dpi = input.dpi
                image.icc = icc.baseAddress; image.icc_size = icc.count
                image.exif = exif.baseAddress; image.exif_size = exif.count
                image.xmp = xmp.baseAddress; image.xmp_size = xmp.count
                image.segments = segments.baseAddress; image.segments_size = segments.count
                image.threads = Int32(max(1, threads))
                return run(&image, format: format, settings: settings, file: &file)
            } } } }
        }
        guard ok != 0, let data = file.data, file.size > 0 else {
            free(file.data)
            throw NamiConvertError.writeFailed
        }
        return Data(bytesNoCopy: data, count: file.size, deallocator: .free)
    }

    private static func run(_ image: inout nami_image, format: OutputFormat, settings: FormatSettings, file: inout nami_file) -> Int32 {
        switch format {
        case .jpegli:
            let s = settings.jpegli
            var c = nami_jpegli_settings(quality: Int32(s.quality), chroma: s.chroma.code, progressive: s.progressive ? 1 : 0,
                                         optimize_huffman: s.optimizeHuffman ? 1 : 0,
                                         adaptive_quantization: s.adaptiveQuantization ? 1 : 0, smoothing: Int32(s.smoothing))
            return nami_encode_jpegli(&image, &c, &file)
        case .libpng:
            let s = settings.libpng
            let filters: [PNGFilter: Int32] = [.none: 0, .sub: 1, .up: 2, .average: 3, .paeth: 4, .adaptive: 5]
            var c = nami_png_settings(level: Int32(s.level), filter: filters[s.filter] ?? 5, interlaced: s.interlaced ? 1 : 0)
            return nami_encode_png(&image, &c, &file)
        case .libavif:
            let s = settings.libavif
            var c = nami_avif_settings(quality: Int32(s.quality), lossless: s.lossless ? 1 : 0, chroma: s.chroma.code,
                                       depth: Int32(s.bits(source: Int(image.bits))), speed: Int32(s.speed))
            return nami_encode_avif(&image, &c, &file)
        case .libheif:
            let s = settings.libheif
            return s.preset.rawValue.withCString { preset in
                s.tune.rawValue.withCString { tune in
                    var c = nami_heic_settings(quality: Int32(s.quality), lossless: s.lossless ? 1 : 0, chroma: s.chroma.code,
                                               depth: Int32(s.bits(source: Int(image.bits))), preset: preset, tune: tune)
                    return nami_encode_heic(&image, &c, &file)
                }
            }
        default:
            return 0
        }
    }

    private static func withBytes<T>(_ data: Data?, _ body: (UnsafeBufferPointer<UInt8>) -> T) -> T {
        (data ?? Data()).withUnsafeBytes { body($0.bindMemory(to: UInt8.self)) }
    }
}

private extension ChromaSubsampling {
    var code: Int32 {
        switch self {
        case .full: return Int32(NAMI_CHROMA_444)
        case .half: return Int32(NAMI_CHROMA_422)
        case .quarter: return Int32(NAMI_CHROMA_420)
        }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
