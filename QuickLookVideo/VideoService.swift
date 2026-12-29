//
//  VideoService.swift
//  NamiVideoPreview, NamiVideoThumbnail, NamiVideoService
//
//  FFmpeg for the Quick Look extensions. Their sandbox does not let them launch a program, so each
//  has an XPC service inside, NamiVideoService, which can: it is in a sandbox too, where it reaches
//  only the files the extension hands to it already open.
//

import Foundation

@objc protocol VideoServiceProtocol {
    /// As `FFmpegProgram.run`, whose results it replies with: `code`, `output`, `errors`, `cutShort`.
    func run(_ arguments: [String], input: FileHandle, file: FileHandle?, enough: TimeInterval, limit: TimeInterval,
             reply: @escaping (Int32, Data, String, Bool) -> Void)
}

enum VideoService {
    private static let connection: NSXPCConnection = {
        // com.roccobot.nami.preview has com.roccobot.nami.videoservice, and so on
        let app = ((Bundle.main.bundleIdentifier ?? "") as NSString).deletingPathExtension
        let connection = NSXPCConnection(serviceName: app + ".videoservice")
        connection.remoteObjectInterface = NSXPCInterface(with: VideoServiceProtocol.self)
        connection.resume()
        return connection
    }()

    static func run(_ arguments: [String], _ input: FileHandle, _ file: FileHandle?, _ enough: TimeInterval, _ limit: TimeInterval) -> FFmpegProgram.Run {
        var run = FFmpegProgram.Run()
        let service = connection.synchronousRemoteObjectProxyWithErrorHandler { run.errors = $0.localizedDescription }
        (service as? VideoServiceProtocol)?.run(arguments, input: input, file: file, enough: enough, limit: limit) {
            run = FFmpegProgram.Run(code: $0, output: $1, errors: $2, cutShort: $3)
        }
        return run
    }
}
