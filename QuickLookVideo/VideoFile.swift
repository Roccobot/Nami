//
//  VideoFile.swift
//  NamiVideoPreview, NamiVideoThumbnail
//
//  A video macOS cannot open, read for the Finder with FFmpeg (Vendor/ffmpeg). No Quick Look
//  types, so Tests/run_video_tools_checks.py compiles it too.
//

import AVFoundation
import Cocoa

struct VideoFile {
    /// The most a preview copies of a video: the beginning of a film, a whole short video.
    static var copiedAtMost = 200 << 20
    /// Seconds given to preparing a preview: what is ready by then is what it shows.
    static var preparation: TimeInterval = 3
    /// Seconds before the program is stopped, whatever it is doing.
    static let limit: TimeInterval = 15

    let url: URL
    let duration: Double
    private let video: Stream
    private let sound: Stream?

    private struct Probe: Decodable {
        var streams: [Stream]
        var format: Format
    }
    private struct Format: Decodable {
        var duration: String?
    }
    private struct Stream: Decodable {
        var index: Int
        var type, codec, pixels: String?
        var width, height: Int?
        var disposition: [String: Int]?

        enum CodingKeys: String, CodingKey {
            case index, width, height, disposition
            case type = "codec_type", codec = "codec_name", pixels = "pix_fmt"
        }
    }

    init?(_ url: URL) {
        let run = Self.run(["open", "ffprobe", "-v", "error", "-of", "json", "-show_entries",
            "format=duration:stream=index,codec_type,codec_name,pix_fmt,width,height:stream_disposition=attached_pic", "fd:"],
            on: url, limit: Self.limit)
        guard let probe = try? JSONDecoder().decode(Probe.self, from: run.output),
              // The cover of a film is a video stream too
              let video = probe.streams.first(where: { $0.type == "video" && $0.disposition?["attached_pic"] != 1 }) else { return nil }
        self.url = url
        self.video = video
        sound = probe.streams.first { $0.type == "audio" }
        duration = probe.format.duration.flatMap(Double.init) ?? 0
    }

    /// What the title says when the preview is a picture: 1:32:10, 720 × 576, WMV3.
    var summary: String {
        var facts = duration > 0 ? [Self.time(duration)] : []
        if let width = video.width, let height = video.height { facts.append("\(width) × \(height)") }
        if let codec = video.codec { facts.append(codec.uppercased()) }
        return facts.joined(separator: ", ")
    }

    static func time(_ seconds: Double) -> String {
        let seconds = Int(seconds.rounded())
        let short = String(format: "%d:%02d", seconds / 60 % 60, seconds % 60)
        return seconds < 3600 ? short : String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }

    /// Writes the video as an MP4 file QuickTime plays, and returns the seconds in it. The streams
    /// QuickTime can decode are copied as they are; a video it cannot decode is converted to H.264,
    /// no larger than 1280 pixels, by the hardware encoder.
    func movie(at target: URL) async -> Double? {
        if copiesVideo, let seconds = await write(target, ["-c:v", "copy", "-tag:v", video.codec == "hevc" ? "hvc1" : "avc1"]) { return seconds }
        return await write(target, ["-vf", "scale=w='min(1280,iw*sar)':h='min(1280,ih)':force_original_aspect_ratio=decrease:force_divisible_by=2:reset_sar=1",
                                    "-pix_fmt", "yuv420p", "-c:v", "h264_videotoolbox", "-allow_sw", "1", "-b:v", "5M"])
    }

    private var copiesVideo: Bool {
        switch video.codec {
        case "h264": return ["yuv420p", "yuvj420p"].contains(video.pixels)
        case "hevc": return ["yuv420p", "yuvj420p", "yuv420p10le"].contains(video.pixels)
        default: return false
        }
    }

    private func write(_ target: URL, _ options: [String]) async -> Double? {
        guard FileManager.default.createFile(atPath: target.path, contents: nil),
              let file = try? FileHandle(forWritingTo: target) else { return nil }
        var arguments = ["open", "ffmpeg", "-v", "error", "-nostdin", "-i", "fd:", "-map", "0:\(video.index)"] + options
        if let sound {
            // MP3 too is converted: inside an MP4 file QuickTime may not see it
            let copied = ["aac", "ac3", "eac3", "alac"].contains(sound.codec)
            arguments += ["-map", "0:\(sound.index)"] + (copied ? ["-c:a", "copy"] : ["-c:a", "aac", "-b:a", "160k", "-ac", "2"])
        }
        arguments += ["-fs", String(Self.copiedAtMost), "-f", "mp4", "-y", "fd:"]
        let run = Self.run(arguments, on: url, to: file, enough: Self.preparation, limit: Self.limit)
        try? file.close()
        // A run asked to conclude early ends with 255, a file cut short in the middle with an error:
        // what counts is whether QuickTime opens what was written.
        let asset = AVURLAsset(url: target)
        guard let (playable, length) = try? await asset.load(.isPlayable, .duration), playable, length.seconds > 0,
              let tracks = try? await asset.loadTracks(withMediaType: .video), !tracks.isEmpty else {
            NSLog("%@", "Nami video preview: \(run.errors)")
            return nil
        }
        return length.seconds
    }

    /// Runs FFmpeg on a file, through the service of the extension.
    static func run(_ arguments: [String], on url: URL, to file: FileHandle? = nil, enough: TimeInterval = .infinity, limit: TimeInterval) -> FFmpegProgram.Run {
        switch FFmpegProgram.open(url.path) {
        case .success(let input): return program(arguments, input, file, enough, limit)
        case .failure(let failure): return FFmpegProgram.Run(errors: failure.reason)
        }
    }
    static var program = VideoService.run

    /// The first frame that is not black, no larger than `size` pixels.
    static func picture(of url: URL, within size: CGSize) -> CGImage? {
        let scale = "scale=w='min(\(Int(size.width)),iw*sar)':h='min(\(Int(size.height)),ih)':force_original_aspect_ratio=decrease:reset_sar=1"
        // As in `getVideoThumbnailFFmpeg`
        let filter = scale + ",blackframe=0:18,metadata=select:key=lavfi.blackframe.pblack:value=50:function=less"
        let run = run(["open", "ffmpeg", "-v", "error", "-nostdin", "-threads", "2", "-i", "fd:", "-map", "0:V:0", "-vf", filter,
            "-frames:v", "1", "-q:v", "3", "-f", "image2pipe", "fd:"], on: url, limit: limit)
        guard let source = CGImageSourceCreateWithData(run.output as CFData, nil),
              let picture = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            NSLog("%@", "Nami video picture: \(run.errors)")
            return nil
        }
        return picture
    }
}
