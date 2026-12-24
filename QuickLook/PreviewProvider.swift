//
//  PreviewProvider.swift
//  NamiQuickLook
//
//  The preview of an SVG file in the Finder, with the space bar.
//

import Cocoa
import Quartz
import UniformTypeIdentifiers

final class PreviewProvider: QLPreviewProvider, QLPreviewingController {
    func providePreview(for request: QLFilePreviewRequest) async throws -> QLPreviewReply {
        let data = try Data(contentsOf: request.fileURL, options: .mappedIfSafe)
        let reply = QLPreviewReply(dataOfContentType: .html, contentSize: SVGPreviewPage.size(for: data)) { reply in
            reply.attachments = [SVGPreviewPage.drawing: QLPreviewReplyAttachment(data: data, contentType: .svg)]
            return Data(SVGPreviewPage.html.utf8)
        }
        return reply
    }
}
