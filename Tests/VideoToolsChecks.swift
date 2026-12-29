//
//  VideoToolsChecks.swift
//
//  The checks of FFmpegKit.swift, compiled by Tests/run_video_tools_checks.py with the functions of
//  the app that use it.
//

let arguments = CommandLine.arguments
let kit = FFmpegKitWrapper.shared
let files = FileManager.default
kit.helper = URL(fileURLWithPath: arguments[2])

// A run that never ends, for the check below that stops this program with kill -9.
if arguments[1] == "hold" {
    let process = Process()
    process.executableURL = kit.helper
    process.arguments = ["ffmpeg", "-nostdin", "-i", "fd:", "-f", "image2pipe", "pipe:1"]
    process.standardInput = Pipe()
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    try process.run()
    print(process.processIdentifier)
    fflush(stdout)
    process.waitUntilExit()
    exit(0)
}

/// Runs `work` on every item, `width` at a time, and says how long it took.
func together<Item>(_ items: [Item], width: Int, _ work: @escaping (Item) -> Void) -> TimeInterval {
    let queue = OperationQueue()
    queue.maxConcurrentOperationCount = width
    let start = Date()
    items.forEach { item in queue.addOperation { autoreleasepool { work(item) } } }
    queue.waitUntilAllOperationsAreFinished()
    return Date().timeIntervalSince(start)
}

if arguments[1] == "time" {
    let folder = URL(fileURLWithPath: arguments[3])
    let videos = try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).sorted { $0.path < $1.path }
    let lock = NSLock()
    var drawn = 0, read = 0
    for width in [8, 1] {
        drawn = 0
        read = 0
        let thumbnails = together(videos, width: width) { url in
            if getVideoThumbnailFFmpeg(for: url) != nil { lock.lock(); drawn += 1; lock.unlock() }
        }
        let sizes = together(videos, width: width) { url in
            if getVideoResolutionFFmpeg(for: url) != nil { lock.lock(); read += 1; lock.unlock() }
        }
        print(String(format: "%d videos, asked %d at a time: %d thumbnails in %.2f s, %d sizes in %.2f s", videos.count, width, drawn, thumbnails, read, sizes))
    }
    exit(0)
}

let videos = URL(fileURLWithPath: arguments[3])
let wanted = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: arguments[4]))) as! [String: [String: Any]]
let work = URL(fileURLWithPath: arguments[5])
var failed = 0

func check(_ good: Bool, _ what: String, _ detail: @autoclosure () -> String = "") {
    if !good { failed += 1 }
    let more = good ? "" : detail()
    print((good ? "ok   " : "FAIL ") + what + (more.isEmpty ? "" : ": " + more))
}

/// The color at the middle of each quarter of a thumbnail, from the top left, as letters.
func quarters(_ image: NSImage?) -> String {
    guard let image, let picture = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return "no image" }
    let bitmap = NSBitmapImageRep(cgImage: picture)
    let (w, h) = (bitmap.pixelsWide, bitmap.pixelsHigh)
    return [(1, 1), (3, 1), (1, 3), (3, 3)].map { x, y -> String in
        guard let color = bitmap.colorAt(x: w * x / 4, y: h * y / 4) else { return "?" }
        let parts = [color.redComponent, color.greenComponent, color.blueComponent].map { $0 > 0.7 ? "1" : $0 < 0.3 ? "0" : "?" }
        return ["100": "R", "010": "G", "001": "B", "111": "W", "000": "K"][parts.joined()] ?? "?"
    }.joined()
}

func width(_ image: NSImage?) -> Int { image?.cgImage(forProposedRect: nil, context: nil, hints: nil)?.width ?? 0 }

/// The children of this program that are still there, zombies included.
func children() -> [String] {
    let process = Process(), pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/bin/ps")
    process.arguments = ["-axo", "ppid=,pid=,stat=,comm="]
    process.standardOutput = pipe
    try? process.run()
    let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    return text.split(separator: "\n").map(String.init).filter {
        $0.split(separator: " ").first.map(String.init) == String(getpid()) && !$0.hasSuffix("/ps") && !$0.contains("(ps)")
    }
}

func script(_ text: String) throws -> URL {
    let url = work.appendingPathComponent("helper-\(UUID().uuidString).sh")
    try "#!/bin/sh\n\(text)\n".write(to: url, atomically: true, encoding: .utf8)
    try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    return url
}

func seconds(_ run: () -> Void) -> TimeInterval {
    let start = Date()
    run()
    return Date().timeIntervalSince(start)
}

// Every format: the thumbnail is the first frame that is not black, and what Nami reads is right.
let date = ISO8601DateFormatter().date(from: "2024-05-06T07:08:09Z")
let noDate = ["avi", "divx", "xvid", "mpg", "mjpeg", "hevc", "ts", "rm", "rmvb", "mxf", "wtv", "flv", "ogv"]
for (name, facts) in wanted.sorted(by: { $0.key < $1.key }) {
    let url = videos.appendingPathComponent(name), size = facts["size"] as? String ?? "", ext = url.pathExtension
    var problems: [String] = []
    let image = getVideoThumbnailFFmpeg(for: url)
    if quarters(image) != "RGBW" || width(image) != 1280 { problems.append("thumbnail \(quarters(image)), \(width(image)) px wide") }
    let resolution = getVideoResolutionFFmpeg(for: url).map { "\(Int($0.width))x\(Int($0.height))" } ?? "none"
    if resolution != size { problems.append("size \(resolution)") }
    if let (w, h, made) = getVideoResolutionAndDateFFmpeg(for: url) {
        if "\(w)x\(h)" != size { problems.append("size to sort \(w)x\(h)") }
        if made != date, !(noDate.contains(ext) && made == nil) { problems.append("date \(String(describing: made))") }
    } else {
        problems.append("no size and date")
    }
    let panel = ScandaglioReader.panelFacts(url)
    if panel?.videoCodec != facts["video"] as? String { problems.append("video \(panel?.videoCodec ?? "none")") }
    if panel?.audioCodec != facts["sound"] as? String { problems.append("sound \(panel?.audioCodec ?? "none")") }
    if (getVideoMetadataFormatedFFmpeg(for: url) ?? []).count < 5 { problems.append("few rows of information") }
    let json = getVideoMetadataFFmpeg(for: url).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } as? [String: Any]
    if (json?["format"] as? [String: Any])?["filename"] as? String != url.path { problems.append("metadata without the name of the file") }
    check(problems.isEmpty, name, problems.joined(separator: ", "))
}

// The preview in the Finder: a copy QuickTime plays, long as the video and with its sound; and the
// picture shown where there is no copy, which is also the thumbnail.
func result<Value>(_ job: @escaping () async -> Value) -> Value {
    let done = DispatchSemaphore(value: 0)
    var value: Value?
    Task.detached { value = await job(); done.signal() }
    done.wait()
    return value!
}

/// What QuickTime reads in a file: seconds, video codec, sound, and the colors one second in.
func played(_ url: URL) -> (seconds: Double, video: String, sound: Bool, colors: String) {
    result {
        let asset = AVURLAsset(url: url), maker = AVAssetImageGenerator(asset: asset)
        maker.requestedTimeToleranceBefore = .zero
        maker.requestedTimeToleranceAfter = .zero
        let seconds = (try? await asset.load(.duration).seconds) ?? 0
        let track = try? await asset.loadTracks(withMediaType: .video).first
        let code = (try? await track?.load(.formatDescriptions))?.first.map { CMFormatDescriptionGetMediaSubType($0) } ?? 0
        let sound = (try? await asset.loadTracks(withMediaType: .audio))?.isEmpty == false
        let frame = try? maker.copyCGImage(at: CMTime(seconds: 1, preferredTimescale: 600), actualTime: nil)
        let name = String(decoding: withUnsafeBytes(of: code.bigEndian, Array.init), as: UTF8.self)
        return (seconds, name, sound, quarters(frame.map { NSImage(cgImage: $0, size: .zero) }))
    }
}

// In the Finder it goes through the XPC service: --finder checks that
let tool = kit.helper
VideoFile.program = { FFmpegProgram.run(tool, $0, on: $1, to: $2, enough: $3, limit: $4) }
let copy = work.appendingPathComponent("preview.mp4")
for (name, facts) in wanted.sorted(by: { $0.key < $1.key }) where ["mkv", "webm", "flv", "wmv", "asf"].contains((name as NSString).pathExtension) {
    let url = videos.appendingPathComponent(name)
    guard let video = VideoFile(url), let seconds = result({ await video.movie(at: copy) }) else { check(false, "the preview of \(name)", "no copy"); continue }
    let made = played(copy)
    let codec = ["H.264": "avc1", "H.265": "hvc1"][facts["video"] as? String ?? ""] ?? "avc1"
    let picture = VideoFile.picture(of: url, within: CGSize(width: 100, height: 100))
    check(abs(seconds - 1.2) < 0.25 && made.video == codec && made.sound == (facts["sound"] is String) && made.colors == "RGBW"
          && picture?.width == 100 && quarters(picture.map { NSImage(cgImage: $0, size: .zero) }) == "RGBW",
          "the preview of \(name)", "\(seconds) s, \(made), picture \(picture?.width ?? 0) px wide")
}

// A long video: the preview is its beginning, ready in the time it is given.
let long = work.appendingPathComponent("long.mkv")
let writer = try AVAssetWriter(url: long, fileType: .mov)
let writing = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.jpeg, AVVideoWidthKey: 1920, AVVideoHeightKey: 1080])
let frames = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: writing, sourcePixelBufferAttributes: nil)
var frame: CVPixelBuffer?
CVPixelBufferCreate(nil, 1920, 1080, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &frame)
writer.add(writing)
writer.startWriting()
writer.startSession(atSourceTime: .zero)
for index in 0..<3000 {
    while !writing.isReadyForMoreMediaData { usleep(1000) }
    frames.append(frame!, withPresentationTime: CMTime(value: CMTimeValue(index), timescale: 25))
}
writing.markAsFinished()
result { await writer.finishWriting() }
VideoFile.preparation = 0.7
if let video = VideoFile(long) {
    var ready: Double?
    let wait = seconds { ready = result { await video.movie(at: copy) } }
    check(abs(video.duration - 120) < 0.1 && ready ?? 0 > 0.5 && ready ?? 0 < 119 && wait < 2 && abs(played(copy).seconds - (ready ?? 0)) < 0.1,
          "the preview of a long video is its beginning", "\(ready ?? 0) of \(video.duration) s, in \(wait) s")
} else {
    check(false, "the preview of a long video is its beginning", "not read")
}
VideoFile.preparation = 3
try files.removeItem(at: long)

// Names a command line could mistake for something else, in a folder that has one too.
let sample = videos.appendingPathComponent("h264.mkv")
let odd = work.appendingPathComponent("-i 100% %03d: [a],b;c", isDirectory: true)
try files.createDirectory(at: odd, withIntermediateDirectories: true)
for name in ["-i.mkv", "-", "two\nlines.mkv", "it's \"quoted\" `$HOME`.mkv", "100% %d %03d %s.mkv", "http:x.mkv", "pipe:0", "concat:a|b.mkv", " a space .mkv", "perché 波 🎬.mkv", "back\\slash=;,[x].mkv"] {
    let url = odd.appendingPathComponent(name)
    try files.copyItem(at: sample, to: url)
    let json = getVideoMetadataFFmpeg(for: url).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } as? [String: Any]
    let shown = (json?["format"] as? [String: Any])?["filename"] as? String
    check(quarters(getVideoThumbnailFFmpeg(for: url)) == "RGBW" && getVideoResolutionFFmpeg(for: url) == NSSize(width: 160, height: 96) && shown == url.path,
          "a file called \(name.debugDescription)", shown ?? "no metadata")
}

// Files that are not videos: no thumbnail, no size, and no waiting.
let empty = work.appendingPathComponent("empty.mkv"), text = work.appendingPathComponent("text.wmv"), cut = work.appendingPathComponent("cut.mkv")
let queue = work.appendingPathComponent("pipe.flv"), folder = work.appendingPathComponent("folder.webm")
try Data().write(to: empty)
try Data(repeating: 65, count: 300_000).write(to: text)
try Data(contentsOf: sample).prefix(700).write(to: cut)
mkfifo(queue.path, 0o600)
try files.createDirectory(at: folder, withIntermediateDirectories: true)
for url in [empty, text, cut, queue, folder, work.appendingPathComponent("missing.mkv")] {
    var found: Any? = VideoFile.picture(of: url, within: CGSize(width: 100, height: 100))
    let time = seconds { found = getVideoThumbnailFFmpeg(for: url) }
    let more = seconds { if url != cut, getVideoResolutionFFmpeg(for: url) != nil { found = url } }
    check(found == nil && time + more < 2, "\(url.lastPathComponent) is not a video", String(format: "%@ in %.1f s", String(describing: found), time + more))
}

// Runs that go wrong, with scripts in the place of the program.
let program = kit.helper
kit.probeLimit = 1
kit.helper = try script("exec sleep 30")
var output: String?
var time = seconds { output = getVideoMetadataFFmpeg(for: sample) }
check(output == "" && time > 0.9 && time < 2, "a run that hangs is stopped", String(format: "%@ after %.1f s", String(describing: output), time))
kit.helper = try script("trap '' TERM INT; yes | head -c 3000000 >&2 & yes no | head -c 3000000; wait")
kit.probeLimit = 15
time = seconds { output = getVideoMetadataFFmpeg(for: sample) }
check(output?.count == 3_000_000 && time < 10, "a run that prints a lot on both channels ends", "\(output?.count ?? -1) characters in \(time) s")
let marks = work.appendingPathComponent("marks", isDirectory: true)
try files.createDirectory(at: marks, withIntermediateDirectories: true)
kit.helper = try script("/usr/bin/touch '\(marks.path)'/$$; sleep 0.2; /bin/ls '\(marks.path)' | /usr/bin/wc -l; /bin/rm '\(marks.path)'/$$")
let lock = NSLock()
var most = 0
_ = together(Array(0..<24), width: 24) { _ in
    let running = getVideoMetadataFFmpeg(for: sample).flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? 0
    lock.lock()
    most = max(most, running)
    lock.unlock()
}
check(most > 1 && most <= 4, "four runs at once at most", "\(most)")
kit.helper = try script("kill -SEGV $$")
check(getVideoThumbnailFFmpeg(for: sample) == nil, "a program that crashes gives no thumbnail")
kit.helper = work.appendingPathComponent("nothing")
check(!kit.getIfLoaded() && getVideoThumbnailFFmpeg(for: sample) == nil && getVideoMetadataFFmpeg(for: sample) == nil && kit.executeFFprobeCommand([sample.path]) == nil,
      "without the program there is nothing, as with FFmpeg off")
kit.helper = program
globalVar.doNotUseFFmpeg = true
check(!kit.getIfLoaded() && getVideoThumbnailFFmpeg(for: sample) == nil && getVideoResolutionFFmpeg(for: sample) == nil && kit.executeFFmpegCommand(["-i", sample.path, "x.jpg"]) == nil,
      "with FFmpeg off in the settings it is not used")
globalVar.doNotUseFFmpeg = false

// Many at once, on the real program.
let many = (0..<120).map { _ in sample }
var good = 0
time = together(many, width: 16) { url in
    if getVideoThumbnailFFmpeg(for: url) != nil { lock.lock(); good += 1; lock.unlock() }
}
check(good == many.count, "120 thumbnails asked 16 at a time", "\(good)")
Thread.sleep(forTimeInterval: 0.3)
check(children().isEmpty, "no process is left behind", children().joined(separator: "; "))
let leftovers = try files.contentsOfDirectory(atPath: files.temporaryDirectory.path).filter { $0.hasSuffix(".jpg") && $0.count == 40 }
check(leftovers.isEmpty, "no temporary picture is left behind", "\(leftovers.count)")

// The walls around the program: FFmpeg opens nothing by name, and where its code does (the file of
// `-vstats_file`) macOS refuses it.
func bare(_ arguments: [String]) -> String {
    let process = Process(), pipe = Pipe()
    process.executableURL = program
    process.arguments = arguments
    process.standardInput = FileHandle(forReadingAtPath: sample.path)
    process.standardOutput = pipe
    process.standardError = pipe
    try? process.run()
    return String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
}
let opened = bare(["ffprobe", "-v", "error", sample.path])
check(opened.contains("Protocol not found"), "the program cannot open a file by its path", opened)
let target = work.appendingPathComponent("written")
let onDisk = ["ffmpeg", "-v", "error", "-nostdin", "-vstats_file", target.path, "-i", "fd:", "-frames:v", "1", "-f", "image2pipe", "fd:"]
let refused = bare(onDisk)
check(!files.fileExists(atPath: target.path), "the program cannot write a file", refused)
_ = bare(["open"] + onDisk)
check(files.fileExists(atPath: target.path), "it is macOS that refuses it, and the check sees it")
let formats = bare(["ffprobe", "-v", "error", "-demuxers"]) + bare(["ffprobe", "-v", "error", "-protocols"])
check(!["hls", "concat", "http", "tcp", "dash", "tdsc"].contains { formats.contains(" \($0)") }, "the program has no lists of files and no network", formats)

// The app that launched it is killed: the program must not go on alone.
let holder = Process(), said = Pipe()
holder.executableURL = URL(fileURLWithPath: arguments[0])
holder.arguments = ["hold", program.path]
holder.standardOutput = said
try holder.run()
let orphan = pid_t(String(decoding: said.fileHandleForReading.availableData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
Thread.sleep(forTimeInterval: 0.3)
let alive = orphan > 0 && kill(orphan, 0) == 0
kill(holder.processIdentifier, SIGKILL)
Thread.sleep(forTimeInterval: 0.5)
check(alive && kill(orphan, 0) != 0, "the program ends with the app that launched it", alive ? "still there" : "it had not started")

exit(failed == 0 ? 0 : 1)
