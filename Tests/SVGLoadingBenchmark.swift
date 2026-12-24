
// Run with: python3 Tests/run_svg_rendering_regression.py --benchmark
// What a folder of vector files costs the grid: their sizes, then their thumbnails. Every pass
// reads files of its own, so the app's caches never help. Median of three passes; the times are
// a measure, not a check, and are not the frame rate of the grid.
let benchmarkRoot = FileManager.default.temporaryDirectory.appendingPathComponent("nami-svg-benchmark-\(UUID())")
try FileManager.default.createDirectory(at: benchmarkRoot, withIntermediateDirectories: true)
let simple = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"512\" height=\"512\"><circle cx=\"256\" cy=\"256\" r=\"200\" fill=\"red\"/></svg>"
let shapes = (0..<1500).map { "<rect x=\"\($0 % 500)\" y=\"\(($0 * 7) % 500)\" width=\"10\" height=\"10\"/>" }.joined()
let complex = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"512\" height=\"512\">\(shapes)</svg>"
let loaders: [(name: String, size: (URL) -> NSSize?, thumbnail: (URL) -> Bool)] = [
    ("AppKit", { NSImage(contentsOf: $0)?.size }, {
        var rect = NSRect(x: 0, y: 0, width: 256, height: 256)
        return NSImage(contentsOf: $0)?.cgImage(forProposedRect: &rect, context: nil, hints: nil) != nil
    }),
    ("Nami", { SVGDocument.size(of: $0) }, { SVGRenderer.thumbnail(of: $0, size: NSSize(width: 128, height: 128)) != nil })
]
print("Benchmark: median of 3 passes, warm local files")
for (name, svg, count) in [("simple", simple, 500), ("complex", complex, 100), ("illustrator", fixture, 500)] {
    var serial = 0
    func measure(_ work: (URL) -> Bool) throws -> Double {
        serial += 1
        let urls = try (0..<count).map { index -> URL in
            let url = benchmarkRoot.appendingPathComponent("\(name)-\(serial)-\(index).svg")
            try Data(svg.utf8).write(to: url)
            return url
        }
        let start = ProcessInfo.processInfo.systemUptime
        for url in urls { autoreleasepool { precondition(work(url), "Cannot read \(url)") } }
        return (ProcessInfo.processInfo.systemUptime - start) * 1000
    }
    for loader in loaders {
        let sizes = try (0..<3).map { _ in try measure { loader.size($0)?.width == 512 } }.sorted()
        let thumbnails = try (0..<3).map { _ in try measure(loader.thumbnail) }.sorted()
        print("\(name), \(count) files, \(loader.name): sizes \(String(format: "%.1f", sizes[1])) ms, thumbnails \(String(format: "%.1f", thumbnails[1])) ms")
    }
}
try? FileManager.default.removeItem(at: benchmarkRoot)
