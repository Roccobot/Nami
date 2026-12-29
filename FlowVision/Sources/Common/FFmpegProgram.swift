//
//  FFmpegProgram.swift
//  FlowVision
//
//  Nami: one run of the nami-ffmpeg program (Vendor/ffmpeg), for the app and for the service of its
//  Quick Look extensions. The program gets the file already open and gives back its output, because it
//  runs where no other file can be reached.
//

import Foundation

enum FFmpegProgram {
    struct Run {
        /// How it ended: 0 is a success.
        var code: Int32 = 1
        /// What it wrote to its standard output, unless that was a file.
        var output = Data()
        /// The last lines of its errors.
        var errors = ""
        /// Whether it was asked to conclude before the end of the video.
        var cutShort = false
    }

    /// The file at `path`, open for reading. A pipe or a device with the name of a video would block:
    /// only files are read.
    static func open(_ path: String) -> Result<FileHandle, Failure> {
        let descriptor = Foundation.open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else { return .failure(Failure(reason: "\(path): \(String(cString: strerror(errno)))")) }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return .failure(Failure(reason: "\(path): not a file")) }
        return .success(file)
    }

    struct Failure: Error {
        var reason: String
    }

    /// Runs `helper` with `input` as its standard input and waits for it.
    /// - Parameters:
    ///   - file: where the standard output goes, for a format that cannot be written in one pass.
    ///   - enough: seconds after which it is asked to conclude with what it has done so far.
    ///   - limit: seconds before it is stopped, whatever it is doing.
    static func run(_ helper: URL, _ arguments: [String], on input: FileHandle, to file: FileHandle? = nil,
                    enough: TimeInterval = .infinity, limit: TimeInterval) -> Run {
        let process = Process(), output = Pipe(), errors = Pipe(), ended = DispatchSemaphore(value: 0)
        process.executableURL = helper
        process.arguments = arguments
        process.environment = [:]
        process.standardInput = input
        process.standardOutput = file ?? output
        process.standardError = errors
        process.terminationHandler = { _ in ended.signal() }
        do { try process.run() } catch { return Run(errors: error.localizedDescription) }
        try? input.close()
        // Without a run to close it, this end would keep the pipe open for ever.
        if file != nil { try? output.fileHandleForWriting.close() }

        // Both pipes are read together, so that neither fills up and stops the program.
        let start = DispatchTime.now().uptimeNanoseconds
        var passed: TimeInterval { TimeInterval(DispatchTime.now().uptimeNanoseconds - start) / 1e9 }
        var result = Run()
        var failures = Data()
        var pipes = [output, errors].map { pollfd(fd: $0.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0) }
        var buffer = [UInt8](repeating: 0, count: 65536)
        var inTime = true
        while inTime, pipes.contains(where: { $0.fd >= 0 }) {
            if !result.cutShort, passed >= enough {
                result.cutShort = true
                process.interrupt()
            }
            let left = (result.cutShort ? limit : min(enough, limit)) - passed
            inTime = passed < limit
            guard inTime, poll(&pipes, nfds_t(pipes.count), Int32(max(0, left) * 1000) + 1) > 0 else { continue }
            for index in pipes.indices where pipes[index].fd >= 0 && pipes[index].revents != 0 {
                let count = read(pipes[index].fd, &buffer, buffer.count)
                if count > 0 {
                    if index == 0 {
                        result.output.append(buffer, count: count)
                    } else {
                        failures.append(buffer, count: count)
                        if failures.count > 1 << 20 { failures = Data(failures.suffix(4096)) }
                    }
                } else if count == 0 || errno != EINTR {
                    pipes[index].fd = -1
                }
            }
        }
        // Not `waitUntilExit`, which lets the main thread do something else meanwhile.
        if !inTime || ended.wait(timeout: .now() + max(0, limit - passed)) == .timedOut {
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            _ = ended.wait(timeout: .now() + 2)
            return Run(errors: "stopped after \(limit) s")
        }
        result.code = process.terminationReason == .exit ? process.terminationStatus : 1
        result.errors = String(decoding: failures.suffix(4096), as: UTF8.self)
        return result
    }
}
