//
//  FFmpegKit.swift
//  FlowVision
//
//  Nami: ffmpeg and ffprobe for the videos macOS cannot open, as a program apart, launched once for
//  each file (FFmpegProgram.swift). The callers write the arguments as on a command line, with the
//  paths.
//

import Foundation

class FFmpegKitWrapper {
    static let shared = FFmpegKitWrapper()

    /// What a run leaves: how it ended (0 is a success) and what it printed. When it fails without
    /// an output, `output` holds the last lines of its errors.
    final class Session {
        let returnCode: Int32
        let output: String

        init(returnCode: Int32, output: String) {
            self.returnCode = returnCode
            self.output = output
        }
    }

    /// The program, inside the service of the Finder preview: from its sandbox that can launch no other.
    var helper = Bundle.main.bundleURL
        .appendingPathComponent("Contents/PlugIns/NamiVideoPreview.appex/Contents/XPCServices/NamiVideoService.xpc/Contents/Helpers/nami-ffmpeg")
    /// Seconds before a run is stopped, whatever it is doing.
    var thumbnailLimit: TimeInterval = 30
    var probeLimit: TimeInterval = 15

    /// More runs than these at once would not end sooner: each uses more than one core.
    private let slots = DispatchSemaphore(value: 4)

    private init() {}

    /// Whether FFmpeg can be used: the user has not turned it off, and the program is there.
    func getIfLoaded() -> Bool {
        !globalVar.doNotUseFFmpeg && FileManager.default.isExecutableFile(atPath: helper.path)
    }

    /// Runs `ffmpeg` with one input, `-i <path>`, and one picture as output, the last argument.
    func executeFFmpegCommand(_ command: [String]) -> Any? {
        guard getIfLoaded() else { return nil }
        guard let flag = command.firstIndex(of: "-i"), command.count > flag + 2, let picture = command.last else { return nil }
        var arguments = command
        arguments[flag + 1] = "fd:"
        arguments.removeLast()
        let run = launch(["ffmpeg", "-v", "error", "-nostdin", "-threads", "2"] + arguments + ["-f", "image2pipe", "pipe:1"], on: command[flag + 1], limit: thumbnailLimit)
        guard run.code == 0, !run.output.isEmpty else {
            return Session(returnCode: run.code == 0 ? 1 : run.code, output: run.errors)
        }
        do {
            try run.output.write(to: URL(fileURLWithPath: picture))
            return Session(returnCode: 0, output: "")
        } catch {
            return Session(returnCode: 1, output: error.localizedDescription)
        }
    }

    /// Runs `ffprobe` on the file that is the last argument.
    func executeFFprobeCommand(_ command: [String]) -> Any? {
        guard getIfLoaded(), let path = command.last else { return nil }
        let run = launch(["ffprobe"] + command.dropLast() + ["-print_filename", path, "fd:"], on: path, limit: probeLimit)
        return Session(returnCode: run.code, output: String(decoding: run.output, as: UTF8.self))
    }

    func getReturnCode(from session: Any) -> Any? {
        (session as? Session)?.returnCode
    }

    func getOutput(from session: Any) -> String? {
        (session as? Session)?.output
    }

    func isSuccess(_ returnCode: Any?) -> Bool {
        returnCode as? Int32 == 0
    }

    private func launch(_ arguments: [String], on path: String, limit: TimeInterval) -> FFmpegProgram.Run {
        slots.wait()
        defer { slots.signal() }
        let run: FFmpegProgram.Run
        switch FFmpegProgram.open(path) {
        case .success(let file): run = FFmpegProgram.run(helper, arguments, on: file, limit: limit)
        case .failure(let failure): run = FFmpegProgram.Run(errors: failure.reason)
        }
        if run.code != 0 { log("FFmpeg: \(run.errors)", level: .warn) }
        return run
    }
}
