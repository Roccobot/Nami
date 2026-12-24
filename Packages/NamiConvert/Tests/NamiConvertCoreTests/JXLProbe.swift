import Foundation
import CJXL

/// Counts the frames of a JPEG XL file with the decoder of libjxl
/// (ImageIO only reads the first one).
enum JXLProbe {
    static func frameCount(_ url: URL) -> Int {
        guard let data = try? Data(contentsOf: url), let dec = JxlDecoderCreate(nil) else { return 0 }
        defer { JxlDecoderDestroy(dec) }
        guard JxlDecoderSubscribeEvents(dec, Int32(JXL_DEC_FRAME.rawValue)) == JXL_DEC_SUCCESS else { return 0 }
        return data.withUnsafeBytes { raw -> Int in
            guard JxlDecoderSetInput(dec, raw.bindMemory(to: UInt8.self).baseAddress, raw.count) == JXL_DEC_SUCCESS else { return 0 }
            JxlDecoderCloseInput(dec)
            var frames = 0
            while true {
                let s = JxlDecoderProcessInput(dec)
                if s == JXL_DEC_FRAME { frames += 1 } else if s == JXL_DEC_SUCCESS { return frames } else { return frames }
            }
        }
    }
}
