//
//  ScandaglioVideo.swift
//  Nami
//
//  Scandaglio for videos: AVFoundation for the containers macOS opens, FFprobe (FFmpegKit.swift) for
//  the others, such as MKV and WebM. Rows in AIV's order: format, the two codecs, frame,
//  color mode, size, duration, FPS, last modified, folder. Nami adds the coordinates of the videos
//  that have them, in the place they have among those of a photo.
//

import AVFoundation
import CoreMedia
import UniformTypeIdentifiers

struct ScandaglioVideoFacts {
    var videoCodec: String?
    var audioCodec: String?
    var width: Int?
    var height: Int?
    var hasVideo = false
    var bitsPerChannel: Int?
    var hdr = false
    var durationMs: Int64?
    var fps: Double?
    /// The place as the container has it (ImageFacts.place).
    var place: String?
}

extension ScandaglioReader {

    static func videoRows(url: URL, ext: String, common: Common) -> [ScandaglioRow] {
        var facts: ScandaglioVideoFacts?
        if !globalVar.HandledNotNativeSupportedVideoExtensions.contains(ext) {
            facts = avFacts(url: url)
        }
        if facts == nil { facts = ffprobeFacts(url: url) }
        var rows: [ScandaglioRow] = []
        func add(_ label: String, _ value: String?) {
            if let value = value.flatMap(ImageFacts.saying) { rows.append(ScandaglioRow(label: label, value: value)) }
        }
        add(ScandaglioText.format, containerName(ext: ext))
        add(ScandaglioText.videoCodec, facts?.videoCodec)
        add(ScandaglioText.audioCodec, facts?.audioCodec)
        if let w = facts?.width, let h = facts?.height, w > 0, h > 0 {
            add(ScandaglioText.frame, "\(w) x \(h)")
            add(ScandaglioText.ratio, ImageFacts.familiarRatioText(width: Double(w), height: Double(h)))
        }
        if let facts, facts.hasVideo || facts.hdr {
            var lines = ["YUV"]
            if let bits = facts.bitsPerChannel { lines.append(String(format: ScandaglioText.bitsPerChannel, bits)) }
            if facts.hdr { lines.append("HDR") }
            add(ScandaglioText.colorMode, lines.joined(separator: "\n"))
        }
        rows += sizeRow(common.bytes)
        add(ScandaglioText.duration, facts?.durationMs.flatMap(clipDuration))
        add("FPS", facts?.fps.flatMap { $0 > 0 ? fpsText($0) : nil })
        if let place = facts?.place.flatMap(ImageFacts.place(iso6709:)) {
            rows += placeRows(ScandaglioPlace(latitude: place.latitude, longitude: place.longitude), altitude: place.altitude.flatMap(ImageFacts.altitude))
        }
        add(ScandaglioText.lastModified, common.modified.map(moment))
        rows.append(ScandaglioRow(label: ScandaglioText.folder, value: common.folder, isPath: true))
        return rows
    }

    /// The container as people call it; other types fall back to AIV's MIME rule, then to the extension.
    static func containerName(ext: String) -> String? {
        let known = ["mp4": "MP4", "m4v": "M4V", "mkv": "MKV", "webm": "WebM", "mov": "MOV", "qt": "MOV",
                     "3gp": "3GP", "3g2": "3G2", "avi": "AVI", "ts": "MPEG-TS", "mts": "MPEG-TS",
                     "m2ts": "MPEG-TS", "flv": "FLV", "mpg": "MPEG", "mpeg": "MPEG", "mpe": "MPEG"]
        if let name = known[ext] { return name }
        if let mime = UTType(filenameExtension: ext)?.preferredMIMEType, let kind = mimeKind(mime) { return kind }
        return ext.isEmpty ? nil : ext.uppercased()
    }

    // MARK: AVFoundation

    private static func avFacts(url: URL) -> ScandaglioVideoFacts? {
        let asset = AVURLAsset(url: url)
        guard let track = asset.tracks(withMediaType: .video).first else { return nil }
        var facts = ScandaglioVideoFacts()
        facts.hasVideo = true
        if let desc = formatDescription(track) {
            facts.videoCodec = videoCodecName(fourCC: CMFormatDescriptionGetMediaSubType(desc))
            let extensions = CMFormatDescriptionGetExtensions(desc) as? [String: Any] ?? [:]
            facts.bitsPerChannel = extensions[kCMFormatDescriptionExtension_BitsPerComponent as String] as? Int
                ?? bitsFromAtoms(extensions[kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms as String] as? [String: Any])
            let transfer = extensions[kCMFormatDescriptionExtension_TransferFunction as String] as? String
            facts.hdr = transfer == (kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ as String)
                || transfer == (kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG as String)
                || track.hasMediaCharacteristic(.containsHDRVideo)
        }
        let size = track.naturalSize.applying(track.preferredTransform)
        if let (width, height) = ImageFacts.pixels(width: abs(size.width), height: abs(size.height)) {
            facts.width = width
            facts.height = height
        }
        if track.nominalFrameRate > 0 { facts.fps = Double(track.nominalFrameRate) }
        let seconds = CMTimeGetSeconds(asset.duration)
        if seconds > 0, let ms = ImageFacts.whole(seconds * 1000) { facts.durationMs = Int64(ms) }
        if let audio = asset.tracks(withMediaType: .audio).first, let desc = formatDescription(audio) {
            facts.audioCodec = audioCodecName(fourCC: CMFormatDescriptionGetMediaSubType(desc))
        }
        facts.place = AVMetadataItem.metadataItems(from: asset.commonMetadata, filteredByIdentifier: .commonIdentifierLocation).lazy.compactMap(\.stringValue).first
        return facts
    }

    private static func formatDescription(_ track: AVAssetTrack) -> CMFormatDescription? {
        guard let first = track.formatDescriptions.first else { return nil }
        let object = first as CFTypeRef
        guard CFGetTypeID(object) == CMFormatDescriptionGetTypeID() else { return nil }
        return (object as! CMFormatDescription)
    }

    /// Bit depth from the codec configuration boxes, when the format description does not say it.
    private static func bitsFromAtoms(_ atoms: [String: Any]?) -> Int? {
        func bytes(_ key: String) -> [UInt8]? {
            if let data = atoms?[key] as? Data { return [UInt8](data) }
            if let list = atoms?[key] as? [Data], let data = list.first { return [UInt8](data) }
            return nil
        }
        if let hvcc = bytes("hvcC"), hvcc.count > 17 { return Int(hvcc[17] & 0x07) + 8 }
        if let av1c = bytes("av1C"), av1c.count > 2 {
            let high = av1c[2] & 0x40 != 0, twelve = av1c[2] & 0x20 != 0
            return high ? (twelve ? 12 : 10) : 8
        }
        if let vpcc = bytes("vpcC"), vpcc.count > 6 {
            let bits = Int(vpcc[6] >> 4)
            return bits > 0 ? bits : nil
        }
        if let avcc = bytes("avcC"), avcc.count > 5 { return avcBits(avcc) }
        return nil
    }

    /// H.264: Baseline, Main, Extended and High are 8 bit only; the higher profiles carry the
    /// depth in the avcC extension after the parameter sets.
    private static func avcBits(_ b: [UInt8]) -> Int? {
        let profile = Int(b[1])
        var at = 6
        for _ in 0..<Int(b[5] & 0x1F) {
            guard at + 1 < b.count else { return nil }
            at += 2 + (Int(b[at]) << 8 | Int(b[at + 1]))
        }
        if at < b.count {
            let pps = Int(b[at])
            at += 1
            for _ in 0..<pps {
                guard at + 1 < b.count else { return nil }
                at += 2 + (Int(b[at]) << 8 | Int(b[at + 1]))
            }
            if [100, 110, 122, 144].contains(profile), at + 1 < b.count { return Int(b[at + 1] & 0x07) + 8 }
        }
        return [66, 77, 88, 100].contains(profile) ? 8 : nil
    }

    // MARK: FFprobe

    private static func ffprobeFacts(url: URL) -> ScandaglioVideoFacts? {
        let args = ["-v", "error", "-print_format", "json", "-show_format", "-show_streams", url.path]
        guard FFmpegKitWrapper.shared.getIfLoaded(),
              let session = FFmpegKitWrapper.shared.executeFFprobeCommand(args),
              let output = FFmpegKitWrapper.shared.getOutput(from: session) else { return nil }
        return parseFFprobe(output)
    }

    static func parseFFprobe(_ output: String) -> ScandaglioVideoFacts? {
        guard let start = output.firstIndex(of: "{"),
              let data = String(output[start...]).data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let streams = root["streams"] as? [[String: Any]] ?? []
        // A cover picture is a video stream too: it is skipped.
        let video = streams.first {
            $0["codec_type"] as? String == "video" && (($0["disposition"] as? [String: Any])?["attached_pic"] as? Int ?? 0) == 0
        }
        let audio = streams.first { $0["codec_type"] as? String == "audio" }
        var facts = ScandaglioVideoFacts()
        if let video {
            facts.hasVideo = true
            let tag = (video["codec_tag_string"] as? String)?.lowercased() ?? ""
            facts.videoCodec = ["dvh1", "dvhe", "dvav", "dva1", "dav1"].contains(tag)
                ? "Dolby Vision" : videoCodecName(ffmpeg: video["codec_name"] as? String)
            var w = video["width"] as? Int, h = video["height"] as? Int
            if Int(abs(rotation(video))) % 180 == 90 { swap(&w, &h) }
            facts.width = w
            facts.height = h
            facts.bitsPerChannel = bits(pixelFormat: video["pix_fmt"] as? String, raw: video["bits_per_raw_sample"] as? String)
            let transfer = video["color_transfer"] as? String
            facts.hdr = transfer == "smpte2084" || transfer == "arib-std-b67" || facts.videoCodec == "Dolby Vision"
            facts.fps = rate(video["r_frame_rate"] as? String) ?? rate(video["avg_frame_rate"] as? String)
        }
        facts.audioCodec = audio.flatMap { audioCodecName(ffmpeg: $0["codec_name"] as? String) }
        let format = root["format"] as? [String: Any]
        if let text = format?["duration"] as? String, let seconds = Double(text), seconds > 0,
           let ms = ImageFacts.whole(seconds * 1000) {
            facts.durationMs = Int64(ms)
        }
        let tags = format?["tags"] as? [String: Any]
        facts.place = tags?["com.apple.quicktime.location.ISO6709"] as? String ?? tags?["location"] as? String
        return video == nil && audio == nil ? nil : facts
    }

    private static func rotation(_ stream: [String: Any]) -> Double {
        for side in stream["side_data_list"] as? [[String: Any]] ?? [] {
            if let value = side["rotation"] as? Double { return value }
        }
        if let text = (stream["tags"] as? [String: Any])?["rotate"] as? String, let value = Double(text) { return value }
        return 0
    }

    /// A rate such as 30000/1001; a missing or absurd one gives nil.
    private static func rate(_ text: String?) -> Double? {
        let parts = text?.split(separator: "/").compactMap { Double($0) } ?? []
        guard parts.count == 2, parts[1] > 0 else { return nil }
        let value = parts[0] / parts[1]
        return value > 0 && value < 1000 ? value : nil
    }

    /// Bits per channel of a YUV pixel format: yuv420p is 8, yuv420p10le is 10, p010le is 10.
    private static func bits(pixelFormat: String?, raw: String?) -> Int? {
        if let value = raw.flatMap({ Int($0) }), value > 0 { return value }
        guard let format = pixelFormat, ["yuv", "nv", "p0", "p2", "p4"].contains(where: format.hasPrefix) else { return nil }
        let pattern = try? NSRegularExpression(pattern: "(\\d+)(le|be)$")
        let range = NSRange(format.startIndex..., in: format)
        if let match = pattern?.firstMatch(in: format, range: range), let digits = Range(match.range(at: 1), in: format) {
            return Int(format[digits])
        }
        return format.hasPrefix("yuv") || format.hasPrefix("nv") ? 8 : nil
    }

    // MARK: Codec names

    private static func fourCCString(_ code: FourCharCode) -> String {
        let bytes = [24, 16, 8, 0].map { UInt8((code >> $0) & 0xFF) }
        return String(bytes: bytes, encoding: .macOSRoman)?.trimmingCharacters(in: .whitespaces) ?? ""
    }

    static func videoCodecName(fourCC: FourCharCode) -> String? {
        let code = fourCCString(fourCC)
        switch code {
        case "avc1", "avc2", "avc3", "avc4": return "H.264"
        case "hvc1", "hev1": return "H.265"
        case "dvh1", "dvhe", "dvav", "dva1", "dav1": return "Dolby Vision"
        case "vp08": return "VP8"
        case "vp09": return "VP9"
        case "av01": return "AV1"
        case "mp4v": return "MPEG-4"
        case "s263", "h263": return "H.263"
        case "mp2v": return "MPEG-2"
        case "mp1v": return "MPEG-1"
        case "ap4h", "ap4x", "apch", "apcn", "apcs", "apco", "aprn", "aprh": return "ProRes"
        default: return code.isEmpty ? nil : code.uppercased()
        }
    }

    static func audioCodecName(fourCC: FourCharCode) -> String? {
        let code = fourCCString(fourCC)
        switch code {
        case "aac", "aach", "aacp", "aacl", "aace", "aacf", "aacg": return "AAC"
        case ".mp3": return "MP3"
        case ".mp2": return "MP2"
        case "opus": return "Opus"
        case "ac-3": return "AC-3"
        case "ec-3": return "E-AC-3"
        case "ac-4": return "AC-4"
        case "flac": return "FLAC"
        case "alac": return "ALAC"
        case "lpcm": return "PCM"
        case "samr": return "AMR-NB"
        case "sawb": return "AMR-WB"
        case "alaw": return "G.711 A-law"
        case "ulaw": return "G.711 µ-law"
        default: return code.isEmpty ? nil : code.uppercased()
        }
    }

    static func videoCodecName(ffmpeg name: String?) -> String? {
        guard let name, !name.isEmpty else { return nil }
        let known = ["h264": "H.264", "hevc": "H.265", "vp8": "VP8", "vp9": "VP9", "av1": "AV1", "mpeg4": "MPEG-4",
                     "h263": "H.263", "mpeg2video": "MPEG-2", "mpeg1video": "MPEG-1", "prores": "ProRes"]
        return known[name] ?? name.uppercased()
    }

    static func audioCodecName(ffmpeg name: String?) -> String? {
        guard let name, !name.isEmpty else { return nil }
        let known = ["aac": "AAC", "mp3": "MP3", "mp2": "MP2", "opus": "Opus", "vorbis": "Vorbis", "flac": "FLAC",
                     "ac3": "AC-3", "eac3": "E-AC-3", "ac4": "AC-4", "amr_nb": "AMR-NB", "amr_wb": "AMR-WB",
                     "alac": "ALAC", "pcm_alaw": "G.711 A-law", "pcm_mulaw": "G.711 µ-law", "dts": "DTS", "truehd": "TrueHD"]
        if let value = known[name] { return value }
        return name.hasPrefix("pcm_") ? "PCM" : name.uppercased()
    }
}
