//
//  VideoThumbnail.swift
//  NamiVideoThumbnail
//
//  The thumbnail in the Finder of the videos macOS cannot open: the first frame that is not black.
//

import QuickLookThumbnailing

final class VideoThumbnail: QLThumbnailProvider {
    override func provideThumbnail(for request: QLFileThumbnailRequest, _ handler: @escaping (QLThumbnailReply?, Error?) -> Void) {
        let most = request.maximumSize, scale = request.scale
        guard let picture = VideoFile.picture(of: request.fileURL, within: CGSize(width: most.width * scale, height: most.height * scale)) else {
            return handler(nil, CocoaError(.fileReadCorruptFile, userInfo: [NSURLErrorKey: request.fileURL]))
        }
        let fit = min(most.width / CGFloat(picture.width), most.height / CGFloat(picture.height))
        let size = CGSize(width: CGFloat(picture.width) * fit, height: CGFloat(picture.height) * fit)
        handler(QLThumbnailReply(contextSize: size) { context -> Bool in
            context.draw(picture, in: CGRect(x: 0, y: 0, width: context.width, height: context.height))
            return true
        }, nil)
    }
}
