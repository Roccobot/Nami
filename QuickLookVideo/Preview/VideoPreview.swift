//
//  VideoPreview.swift
//  NamiVideoPreview
//
//  The preview in the Finder, with the space bar, of the videos macOS cannot open: an MP4 copy that
//  Quick Look plays as any other video, or a picture where that cannot be made.
//

import Cocoa
import Quartz
import UniformTypeIdentifiers

final class VideoPreview: QLPreviewProvider, QLPreviewingController {
    func providePreview(for request: QLFilePreviewRequest) async throws -> QLPreviewReply {
        let url = request.fileURL, name = url.lastPathComponent
        guard let video = VideoFile(url) else { throw CocoaError(.fileReadCorruptFile, userInfo: [NSURLErrorKey: url]) }
        let movie = try Self.place()
        if let seconds = await video.movie(at: movie) {
            let reply = QLPreviewReply(fileURL: movie)
            // Two durations of the same video can differ by a frame or two
            if video.duration > seconds + 1 {
                reply.title = String(format: NSLocalizedString("%1$@ (first %2$@ of %3$@)", comment: "Title of the preview of a long video: file name, length of the preview, length of the video"),
                                     name, VideoFile.time(seconds), VideoFile.time(video.duration))
            } else {
                reply.title = name
            }
            return reply
        }
        try? FileManager.default.removeItem(at: movie)
        guard let picture = VideoFile.picture(of: url, within: CGSize(width: 1600, height: 1600)) else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [NSURLErrorKey: url])
        }
        let size = CGSize(width: picture.width, height: picture.height)
        let reply = QLPreviewReply(contextSize: size, isBitmap: true) { context, _ in
            context.draw(picture, in: CGRect(origin: .zero, size: size))
        }
        reply.title = "\(name) (\(video.summary))"
        return reply
    }

    /// Where the next copy goes. The copies of the previews before the last two are deleted: Quick
    /// Look does not tell when a preview is closed.
    private static func place() throws -> URL {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent("Previews", isDirectory: true)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let made = { (url: URL) in (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast }
        let copies = try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey]).sorted { made($0) > made($1) }
        for copy in copies.dropFirst(2) { try? files.removeItem(at: copy) }
        return folder.appendingPathComponent(UUID().uuidString + ".mp4")
    }
}
