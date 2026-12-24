//
//  SVGPreviewPage.swift
//  NamiQuickLook
//
//  The page Quick Look shows for a drawing, and how large it asks to be. No Quick Look types, so
//  Tests/run_svg_rendering_regression.py compiles it alone.
//

import Cocoa

/// The drawing fills the page, whatever size the file declares, and the page has the proportions
/// of its artboard, which is what the root tag of the file describes: anything kept beside it, such
/// as other artboards, stays out. As an `<img>` it is drawn by WebKit, as Safari does, and can
/// neither run scripts nor load anything from the network.
enum SVGPreviewPage {
    /// The name the page calls the drawing by.
    static let drawing = "drawing"

    /// The grays of the checkerboard behind a transparent drawing are halfway, so that a black
    /// drawing and a white one both show.
    static let html = """
        <!doctype html><html><head><meta charset="utf-8"><style>
        html,body{margin:0;width:100%;height:100%;overflow:hidden}
        body{background:repeating-conic-gradient(#949494 0 25%,#a0a0a0 0 50%) 0 0/16px 16px}
        img{display:block;width:100%;height:100%;object-fit:contain}
        </style></head><body><img src="cid:\(drawing)"></body></html>
        """

    /// The shortest a preview can be on its longest side: an icon is shown enlarged.
    private static let longestSideAtLeast = 640.0
    /// The most a preview asks for: beyond this it would not fit a small screen.
    private static let largest = CGSize(width: 1200, height: 800)

    /// A compressed drawing (.svgz has the type of an SVG too) is not unpacked beyond this size.
    private static let unpackedAtMost = 256 * 1024 * 1024

    /// The bytes of the drawing, out of the gzip wrapper of an .svgz file.
    static func unpacked(_ file: Data) -> Data {
        let file = Data(file)
        guard file.starts(with: [0x1F, 0x8B, 8]), file.count > 18 else { return file }
        let flags = file[3]
        var start = 10
        if flags & 4 != 0 { start += 2 + Int(file[10]) + Int(file[11]) << 8 }
        // A name and a comment, each closed by a zero
        for flag: UInt8 in [8, 16] where flags & flag != 0 {
            guard start < file.count, let end = file[start...].firstIndex(of: 0) else { return file }
            start = end + 1
        }
        if flags & 2 != 0 { start += 2 }
        let end = file.count - 8
        let length = file.suffix(4).reversed().reduce(0) { $0 << 8 | Int($1) }
        guard start < end, length <= unpackedAtMost,
              let drawing = try? (file.subdata(in: start..<end) as NSData).decompressed(using: .zlib) else { return file }
        return drawing as Data
    }

    /// The size of the preview in points, with the proportions of the first artboard.
    static func size(for data: Data) -> CGSize {
        let artboard = SVGHeader.artboard(data) ?? NSImage(data: data)?.size ?? .zero
        guard artboard.width.isFinite, artboard.height.isFinite, artboard.width > 0, artboard.height > 0 else {
            return CGSize(width: longestSideAtLeast, height: longestSideAtLeast)
        }
        let enlarged = max(1, longestSideAtLeast / max(artboard.width, artboard.height))
        let scale = min(enlarged, largest.width / artboard.width, largest.height / artboard.height)
        return CGSize(width: max(1, (artboard.width * scale).rounded()), height: max(1, (artboard.height * scale).rounded()))
    }
}
