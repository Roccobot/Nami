//
//  main.swift
//  NamiVideoService
//
//  The XPC service that runs FFmpeg for the Quick Look extension it is in (VideoService.swift).
//

import Foundation

final class Service: NSObject, NSXPCListenerDelegate, VideoServiceProtocol {
    private let helper = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/nami-ffmpeg")
    /// As in `FFmpegKitWrapper`
    private let slots = DispatchSemaphore(value: 4)
    private let queue = DispatchQueue(label: "runs", attributes: .concurrent)

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: VideoServiceProtocol.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }

    func run(_ arguments: [String], input: FileHandle, file: FileHandle?, enough: TimeInterval, limit: TimeInterval,
             reply: @escaping (Int32, Data, String, Bool) -> Void) {
        queue.async { [self] in
            slots.wait()
            defer { slots.signal() }
            let run = FFmpegProgram.run(helper, arguments, on: input, to: file, enough: enough, limit: limit)
            reply(run.code, run.output, run.errors, run.cutShort)
        }
    }
}

let service = Service()
let listener = NSXPCListener.service()
listener.delegate = service
listener.resume()
