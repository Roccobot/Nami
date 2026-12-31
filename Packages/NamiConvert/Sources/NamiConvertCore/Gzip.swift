import Compression
import Foundation

/// Reads gzip data (RFC 1952): an `.svgz` file is an SVG kept this way.
/// It uses nothing else of the module, so the checks of the app compile it with its own files.
public enum Gzip {
    /// The most a file may become: past it the file is taken for a broken or a hostile one.
    static let longestResult = 512 * 1024 * 1024

    public static func isGzip(_ data: Data) -> Bool { data.count > 18 && data.prefix(3).elementsEqual([0x1F, 0x8B, 0x08]) }

    /// The data as it was before the compression; nil when it is not gzip data or is damaged.
    public static func inflate(_ data: Data) -> Data? {
        guard isGzip(data), let start = bodyStart([UInt8](data.prefix(66_000))) else { return nil }
        // The last eight bytes are a checksum and the length of the original
        let body = data.subdata(in: data.startIndex + start ..< data.endIndex - 8)
        guard !body.isEmpty else { return nil }
        var result = Data()
        var isDamaged = false
        do {
            let filter = try OutputFilter(.decompress, using: .zlib) { part in
                guard let part, !isDamaged else { return }
                result.append(part)
                if result.count > longestResult { isDamaged = true }
            }
            var at = body.startIndex
            while at < body.endIndex, !isDamaged {
                let end = min(at + 65_536, body.endIndex)
                try filter.write(body[at..<end])
                at = end
            }
            try filter.finalize()
        } catch { return nil }
        guard !isDamaged, !result.isEmpty else { return nil }
        let length = data.suffix(4).reversed().reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        return UInt32(truncatingIfNeeded: result.count) == length ? result : nil
    }

    /// Where the compressed data start, after the header and its optional parts.
    private static func bodyStart(_ bytes: [UInt8]) -> Int? {
        let flags = bytes[3]
        var at = 10
        if flags & 4 != 0 {
            guard at + 2 <= bytes.count else { return nil }
            at += 2 + Int(bytes[at]) + Int(bytes[at + 1]) << 8
        }
        // The name of the original and a comment, each closed by a zero
        for flag: UInt8 in [8, 16] where flags & flag != 0 {
            guard at < bytes.count, let end = bytes[at...].firstIndex(of: 0) else { return nil }
            at = end + 1
        }
        if flags & 2 != 0 { at += 2 }
        return at < bytes.count ? at : nil
    }
}
