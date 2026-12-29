//
//  FinderVideoChecks.swift
//
//  Asks macOS, as the Finder does, for the thumbnails and the previews of the videos of a folder,
//  and says whether the Quick Look extensions of an app gave them. Compiled and run by
//  Tests/run_video_tools_checks.py --finder. The previews go to a window that is never shown.
//
//    FinderVideoChecks <app> <folder>
//

import AppKit
import Quartz
import QuickLookThumbnailing

let bundle = CommandLine.arguments[1], folder = URL(fileURLWithPath: CommandLine.arguments[2])
var failed = 0
/// com.apple.quicklook.ThumbnailsAgent looks for the extension of a type of file only once.
let hint = "; if these files were asked for while the app was not registered, macOS remembers it until its agent closes by itself, within an hour"

func check(_ good: Bool, _ what: String, _ detail: String = "") {
    if !good { failed += 1 }
    print((good ? "ok   " : "FAIL ") + what + (good || detail.isEmpty ? "" : ": " + detail))
}

/// The processes of an extension of the app.
func processes(_ name: String) -> [pid_t] {
    let process = Process(), pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
    process.arguments = ["-f", "^\(bundle)/Contents/PlugIns/\(name).appex/Contents/MacOS/"]
    process.standardOutput = pipe
    try? process.run()
    return String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).split(separator: "\n").compactMap { pid_t($0) }
}

func stop(_ name: String) {
    processes(name).forEach { kill($0, SIGTERM) }
    let end = Date().addingTimeInterval(3)
    while !processes(name).isEmpty, Date() < end { usleep(50_000) }
}

/// The colors of the four quarters, from the top left.
func quarters(_ picture: CGImage?) -> String {
    guard let picture else { return "none" }
    let bitmap = NSBitmapImageRep(cgImage: picture)
    return [(1, 1), (3, 1), (1, 3), (3, 3)].map { x, y -> String in
        guard let color = bitmap.colorAt(x: bitmap.pixelsWide * x / 4, y: bitmap.pixelsHigh * y / 4)?.usingColorSpace(.sRGB) else { return "?" }
        let parts = [color.redComponent, color.greenComponent, color.blueComponent].map { $0 > 0.6 ? "1" : $0 < 0.4 ? "0" : "?" }
        return ["100": "R", "010": "G", "001": "B", "111": "W", "000": "K"][parts.joined()] ?? "?"
    }.joined()
}

final class Item: NSObject, QLPreviewItem {
    let previewItemURL: URL?
    init(_ url: URL) { previewItemURL = url }
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 400), styleMask: .borderless, backing: .buffered, defer: true)
let view = QLPreviewView(frame: NSRect(x: 0, y: 0, width: 640, height: 400), style: .normal)!
view.autostarts = false
window.contentView = view

Task { @MainActor in
    let found = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    let videos = found.sorted { $0.path < $1.path }
    check(!videos.isEmpty, "there are videos to ask for")
    // MP4 and MOV first, before anything has started the extensions
    for url in videos.filter({ ["mp4", "mov"].contains($0.pathExtension) }) + videos.filter({ !["mp4", "mov"].contains($0.pathExtension) }) {
        let system = ["mp4", "mov"].contains(url.pathExtension), name = url.pathExtension.uppercased() + " (" + url.lastPathComponent + ")"
        stop("NamiVideoThumbnail")
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 128, height: 128), scale: 2, representationTypes: .thumbnail)
        let picture = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage
        let asked = !processes("NamiVideoThumbnail").isEmpty
        // macOS takes the first frame, which is black in the samples
        check(asked != system && picture != nil && (system || quarters(picture) == "RGBW"),
              "\(name): the thumbnail is by \(system ? "macOS" : "Nami")", "\(quarters(picture)), extension \(asked ? "used" : "not used")" + (asked || system ? "" : hint))
        stop("NamiVideoPreview")
        view.previewItem = Item(url)
        let end = Date().addingTimeInterval(system ? 2 : 6)
        while Date() < end, processes("NamiVideoPreview").isEmpty { try? await Task.sleep(nanoseconds: 100_000_000) }
        check(processes("NamiVideoPreview").isEmpty == system, "\(name): the preview is by \(system ? "macOS" : "Nami")")
        view.previewItem = nil
    }
    check(!window.isVisible, "nothing was shown on screen")
    exit(failed == 0 ? 0 : 1)
}
app.run()
