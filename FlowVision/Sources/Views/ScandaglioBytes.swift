//
//  ScandaglioBytes.swift
//  Nami
//
//  Scandaglio: color mode, encoding and animation of an image, read from the header bytes of the
//  file the way AIV reads them (JPEG, PNG, GIF, WebP). Nothing is decoded: only headers and chunk
//  lengths are read, and compressed data is skipped.
//

import Foundation

/// How an image stores its colors.
struct ScandaglioColours {
    enum Model {
        case grey, greyAlpha, rgb, rgba, indexed, cmyk, lab

        var channels: Int {
            switch self {
            case .grey, .indexed: return 1
            case .greyAlpha: return 2
            case .rgb, .lab: return 3
            case .rgba, .cmyk: return 4
            }
        }
    }
    let model: Model
    let bitsPerChannel: Int?
    /// Number of palette entries, only for `.indexed`.
    let palette: Int?
    let transparent: Bool

    /// Bits of one pixel; not written for a palette, where a pixel is an index.
    var bitsPerPixel: Int? {
        model == .indexed ? nil : bitsPerChannel.map { $0 * model.channels }
    }
}

/// How a JPEG or PNG is encoded.
struct ScandaglioEncoding {
    let codec: String
    let bits: Int?
    /// Chroma subsampling (`4:2:0`), only for a JPEG with three components.
    let chroma: String?
    /// Progressive JPEG or interlaced PNG.
    let interlaced: Bool
}

/// Frames and total duration of an animated image.
struct ScandaglioMotion {
    let frames: Int
    let durationMs: Int

    var fps: Double? { durationMs > 0 ? Double(frames) * 1000 / Double(durationMs) : nil }
}

struct ScandaglioHeader {
    var colours: ScandaglioColours?
    var encoding: ScandaglioEncoding?
    var motion: ScandaglioMotion?
}

enum ScandaglioBytes {

    private static let maxChunks = 512
    private static let maxFrames = 100_000

    /// Reads the header of `url`; formats other than JPEG, PNG, GIF and WebP give an empty result.
    static func header(of url: URL) -> ScandaglioHeader {
        guard let stream = ByteStream(url: url), let head = stream.bytes(12) else { return ScandaglioHeader() }
        if head[0] == 0xFF && head[1] == 0xD8 {
            return jpeg(stream, head: head)
        }
        if head[0] == 0x89 && head[1] == 0x50 && head[2] == 0x4E && head[3] == 0x47 {
            return png(stream)
        }
        if head[0] == 0x47 && head[1] == 0x49 && head[2] == 0x46 {
            return gif(stream, head: head)
        }
        if head[0..<4] == [0x52, 0x49, 0x46, 0x46] && head[8..<12] == [0x57, 0x45, 0x42, 0x50] {
            return webp(stream)
        }
        return ScandaglioHeader()
    }

    // MARK: JPEG

    /// Walks the segments up to the SOF, which can sit far from the start (EXIF and thumbnail
    /// in APP1, ICC profiles in APP2). C4, C8 and CC are not SOF markers.
    private static func jpeg(_ s: ByteStream, head: [UInt8]) -> ScandaglioHeader {
        s.rewind(to: 2, from: head)
        let sofMarkers: Set<Int> = [0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF]
        var result = ScandaglioHeader()
        while true {
            guard var marker = s.byte().map(Int.init) else { return result }
            if marker != 0xFF { continue }
            while marker == 0xFF {
                guard let next = s.byte() else { return result }
                marker = Int(next)
            }
            if marker == 0xD9 || marker == 0xDA {
                result.encoding = ScandaglioEncoding(codec: "JPEG", bits: nil, chroma: nil, interlaced: false)
                return result
            }
            if (0xD0...0xD8).contains(marker) || marker == 0x01 { continue }
            guard let two = s.bytes(2) else { return result }
            let length = (Int(two[0]) << 8 | Int(two[1])) - 2
            if length < 0 { return result }
            if !sofMarkers.contains(marker) {
                guard s.skip(length) else { return result }
                continue
            }
            guard let body = s.bytes(length) else { return result }
            let bits = body.first.map(Int.init).flatMap { $0 > 0 ? $0 : nil }
            let components = body.count > 5 ? Int(body[5]) : 0
            var chroma: String?
            if components == 3 && body.count >= 15 {
                let factors = (0..<3).map { at -> (Int, Int) in
                    let f = Int(body[6 + at * 3 + 1])
                    return (f >> 4, f & 0x0F)
                }
                let (lumaH, lumaV) = factors[0]
                let wide = factors.dropFirst().allSatisfy { $0.0 > 0 && lumaH / $0.0 >= 2 }
                let tall = factors.dropFirst().allSatisfy { $0.1 > 0 && lumaV / $0.1 >= 2 }
                chroma = wide && tall ? "4:2:0" : wide ? "4:2:2" : tall ? "4:4:0" : "4:4:4"
            }
            let progressive = [0xC2, 0xC6, 0xCA, 0xCE].contains(marker)
            result.encoding = ScandaglioEncoding(codec: "JPEG", bits: bits, chroma: chroma, interlaced: progressive)
            // Four components are CMYK, also when the file stores them as YCCK.
            let model: ScandaglioColours.Model? = components == 1 ? .grey : components == 3 ? .rgb : components == 4 ? .cmyk : nil
            if let model {
                result.colours = ScandaglioColours(model: model, bitsPerChannel: bits, palette: nil, transparent: false)
            }
            return result
        }
    }

    // MARK: PNG

    /// IHDR is always first; PLTE and tRNS come before the first IDAT. A tRNS declares
    /// transparency also on RGB and grey images, and per entry on a palette.
    private static func png(_ s: ByteStream) -> ScandaglioHeader {
        // 12 bytes read: signature (8) and the length of IHDR (4).
        guard let ihdr = s.bytes(4 + 13 + 4), String(bytes: ihdr[0..<4], encoding: .ascii) == "IHDR" else {
            return ScandaglioHeader()
        }
        let bits = Int(ihdr[12])
        let colourType = Int(ihdr[13])
        let interlaced = ihdr[16] != 0
        var result = ScandaglioHeader()
        result.encoding = ScandaglioEncoding(codec: "PNG", bits: bits > 0 ? bits : nil, chroma: nil, interlaced: interlaced)
        let model: ScandaglioColours.Model
        switch colourType {
        case 0: model = .grey
        case 2: model = .rgb
        case 3: model = .indexed
        case 4: model = .greyAlpha
        case 6: model = .rgba
        default: return result
        }
        var palette: Int?
        var trns = false
        for _ in 0..<maxChunks {
            guard let top = s.bytes(8) else { break }
            let length = Int(top[0]) << 24 | Int(top[1]) << 16 | Int(top[2]) << 8 | Int(top[3])
            let name = String(bytes: top[4..<8], encoding: .ascii) ?? ""
            if length < 0 { break }
            if name == "PLTE" { palette = length / 3 }
            if name == "tRNS" { trns = true }
            if name == "IDAT" || name == "IEND" { break }
            guard s.skip(length + 4) else { break }
        }
        let alpha = trns || model == .rgba || model == .greyAlpha
        result.colours = ScandaglioColours(model: model, bitsPerChannel: bits > 0 ? bits : nil, palette: palette, transparent: alpha)
        return result
    }

    // MARK: GIF

    /// Always a palette, whose size is in the logical screen descriptor. Frames, delays
    /// (hundredths of a second) and transparency come from walking the blocks.
    private static func gif(_ s: ByteStream, head: [UInt8]) -> ScandaglioHeader {
        guard let rest = s.bytes(1) else { return ScandaglioHeader() }
        let screen = head + rest
        let packed = Int(screen[10])
        let hasTable = packed & 0x80 != 0
        let palette = hasTable ? 1 << ((packed & 0x07) + 1) : nil
        if hasTable { _ = s.skip(3 * palette!) }
        var frames = 0
        var delay = 0
        var transparent = false
        loop: while frames <= maxFrames {
            guard let block = s.byte() else { break }
            switch block {
            case 0x2C:
                guard s.skip(8), let local = s.byte().map(Int.init) else { break loop }
                if local & 0x80 != 0 { _ = s.skip(3 * (1 << ((local & 0x07) + 1))) }
                _ = s.skip(1)
                guard s.subBlocks() else { break loop }
                frames += 1
            case 0x21:
                guard let label = s.byte() else { break loop }
                if label == 0xF9 {
                    guard let size = s.byte().map(Int.init) else { break loop }
                    if size >= 4, let gce = s.bytes(size) {
                        if gce[0] & 0x01 != 0 { transparent = true }
                        delay += (Int(gce[2]) << 8 | Int(gce[1])) * 10
                    } else if size < 4 {
                        _ = s.skip(size)
                    }
                    guard s.subBlocks() else { break loop }
                } else {
                    guard s.subBlocks() else { break loop }
                }
            default:
                break loop
            }
        }
        var result = ScandaglioHeader()
        result.colours = ScandaglioColours(model: .indexed, bitsPerChannel: 8, palette: palette, transparent: transparent)
        if frames > 1 { result.motion = ScandaglioMotion(frames: frames, durationMs: delay) }
        return result
    }

    // MARK: WebP

    /// Alpha is in three places: the VP8X flags, bit 0x10 of byte 4 of VP8L, or an ALPH chunk.
    /// The delay of each ANMF frame is in milliseconds, 24 bits little endian at offset 12.
    private static func webp(_ s: ByteStream) -> ScandaglioHeader {
        var alpha = false
        var found = false
        var frames = 0
        var delay = 0
        for _ in 0..<(maxFrames + maxChunks) {
            guard let top = s.bytes(8) else { break }
            let name = String(bytes: top[0..<4], encoding: .ascii) ?? ""
            let size = Int(top[4]) | Int(top[5]) << 8 | Int(top[6]) << 16 | Int(top[7]) << 24
            let peek = min(size, 32)
            guard let body = s.bytes(peek) else { break }
            switch name {
            case "VP8X":
                if let flags = body.first, flags & 0x10 != 0 { alpha = true }
                found = true
            case "VP8L":
                if body.count > 4 && body[4] & 0x10 != 0 { alpha = true }
                found = true
            case "ALPH":
                alpha = true
                found = true
            case "VP8 ":
                found = true
            case "ANMF":
                if body.count >= 16 {
                    frames += 1
                    delay += Int(body[12]) | Int(body[13]) << 8 | Int(body[14]) << 16
                }
            default:
                break
            }
            guard s.skip(size + (size & 1) - peek) else { break }
        }
        var result = ScandaglioHeader()
        if found || frames > 0 {
            result.colours = ScandaglioColours(model: alpha ? .rgba : .rgb, bitsPerChannel: 8, palette: nil, transparent: alpha)
        }
        if frames > 1 { result.motion = ScandaglioMotion(frames: frames, durationMs: delay) }
        return result
    }
}

/// Forward-only reading of a file: a buffer for what is read, a seek for what is skipped.
private final class ByteStream {
    private let handle: FileHandle
    private var buffer: [UInt8] = []
    private var index = 0
    private var ended = false

    init?(url: URL) {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        self.handle = handle
    }

    deinit { try? handle.close() }

    private func fill(_ count: Int) -> Bool {
        while buffer.count - index < count {
            if ended { return false }
            if index > 0 {
                buffer.removeFirst(index)
                index = 0
            }
            guard let data = try? handle.read(upToCount: 64 * 1024), !data.isEmpty else {
                ended = true
                return false
            }
            buffer.append(contentsOf: data)
        }
        return true
    }

    /// Puts back the bytes of `head` after `offset`, so a reader can start right after a signature.
    func rewind(to offset: Int, from head: [UInt8]) {
        let consumed = head.count - offset
        if index >= consumed { index -= consumed } else { buffer.insert(contentsOf: head[offset...], at: index) }
    }

    func byte() -> UInt8? {
        guard fill(1) else { return nil }
        defer { index += 1 }
        return buffer[index]
    }

    func bytes(_ count: Int) -> [UInt8]? {
        guard count >= 0, fill(count) else { return nil }
        defer { index += count }
        return Array(buffer[index..<index + count])
    }

    func skip(_ count: Int) -> Bool {
        guard count >= 0 else { return false }
        let available = buffer.count - index
        if count <= available {
            index += count
            return true
        }
        buffer.removeAll(keepingCapacity: true)
        index = 0
        guard let offset = try? handle.offset() else { return false }
        return (try? handle.seek(toOffset: offset + UInt64(count - available))) != nil
    }

    /// Skips a chain of GIF sub-blocks, each preceded by its length, up to the empty one.
    func subBlocks() -> Bool {
        while true {
            guard let length = byte() else { return false }
            if length == 0 { return true }
            guard skip(Int(length)) else { return false }
        }
    }
}
