//
//  ScandaglioExtras.swift
//  Nami
//
//  Scandaglio's extended information, behind 'Show more fields': the data Nami showed before the
//  AIV fields (aperture, camera, lens, flash, profile, dates, rating, HDR mode, place on a map,
//  container and streams of a video, and the full EXIF, XMP/IPTC and video metadata). It reuses
//  Nami's own readers (convertExifData, formatExifData, the FFprobe functions) and leaves out
//  what the AIV rows already say.
//

import Cocoa
import ImageIO

enum ScandaglioExtra {
    case row(ScandaglioRow)
    case heading(String)
    /// GPS coordinates, with a button that opens them in Maps.
    case location(latitude: Double, longitude: Double)
    /// A collapsible block of raw metadata.
    case block(title: String, text: String)
}

extension ScandaglioReader {

    /// Reads the extended information of `url`. Slow on videos (FFprobe): call it off the main thread.
    static func extras(url: URL) -> [ScandaglioExtra] {
        let ext = url.pathExtension.lowercased()
        let isVideo = globalVar.HandledVideoExtensions.contains(ext)
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .creationDateKey, .contentModificationDateKey, .addedToDirectoryDateKey])
        let file = FileModel(path: url.absoluteString, ver: 0)
        file.fileSize = values?.fileSize
        file.createDate = values?.creationDate
        file.modDate = values?.contentModificationDate
        file.addDate = values?.addedToDirectoryDate
        file.imageInfo = getImageInfo(url: url, needMetadata: true)
        let properties = file.imageInfo?.properties ?? [:]

        var props = convertExifData(file: file) ?? [:]
        // The AIV rows already show these; 'Color mode' says what the color model does, and more.
        for key in ["Filename", "FileSize", "Resolution", "FileModifiedTime", kCGImagePropertyColorModel as String] { props[key] = nil }
        // Dates without seconds, as in the AIV rows. formatExifData keeps a text that is not in
        // the EXIF form only for the keys at the top, so the dates of the file and of the
        // metadata go there.
        for (key, date) in [("FileCreatedTime", file.createDate), ("FileAddedTime", file.addDate)] {
            if let date { props[key] = moment(date) }
        }
        let exifKey = kCGImagePropertyExifDictionary as String
        let tiffKey = kCGImagePropertyTIFFDictionary as String
        if var exif = props[exifKey] as? [String: Any] {
            let hasOriginal = exif[kCGImagePropertyExifDateTimeOriginal as String] != nil
            for key in [kCGImagePropertyExifExposureTime, kCGImagePropertyExifISOSpeedRatings,
                        kCGImagePropertyExifFocalLength, kCGImagePropertyExifDateTimeOriginal] {
                exif[key as String] = nil
            }
            // A lens that does not talk to the camera leaves zeros here, which mean 'unknown'. The
            // zero of ApertureValue is also f/1.0, which FNumber says.
            func isKnown(_ key: CFString) -> Bool { (exif[key as String] as? Double).map { $0.isFinite && $0 > 0 } ?? false }
            let hasAperture = isKnown(kCGImagePropertyExifFNumber)
            for key in [kCGImagePropertyExifFNumber, kCGImagePropertyExifFocalLenIn35mmFilm] where !isKnown(key) { exif[key as String] = nil }
            if let value = exif[kCGImagePropertyExifApertureValue as String] as? Double, !value.isFinite || (value == 0 && !hasAperture) {
                exif[kCGImagePropertyExifApertureValue as String] = nil
            }
            props[exifKey] = exif
            // Without DateTimeOriginal, 'Date taken' already shows the TIFF date.
            if !hasOriginal, var tiff = props[tiffKey] as? [String: Any] {
                tiff[kCGImagePropertyTIFFDateTime as String] = nil
                props[tiffKey] = tiff
            }
        } else if var tiff = props[tiffKey] as? [String: Any] {
            tiff[kCGImagePropertyTIFFDateTime as String] = nil
            props[tiffKey] = tiff
        }
        for (dictionary, key) in [(exifKey, kCGImagePropertyExifDateTimeDigitized), (tiffKey, kCGImagePropertyTIFFDateTime)] {
            guard let text = (props[dictionary] as? [String: Any])?[key as String] as? String, let date = exifDate(text) else { continue }
            props[key as String] = moment(date)
        }
        // Without a rating, and without a depth, some programs write a zero
        for key in ["Rating", kCGImagePropertyDepth as String] where props[key] as? Int == 0 { props[key] = nil }
        let gps = props[kCGImagePropertyGPSDictionary as String] as? [String: Any] ?? [:]
        props[kCGImagePropertyGPSDictionary as String] = nil

        var extras: [ScandaglioExtra] = formatExifData(props, isVideo: isVideo, needWarp: false).compactMap { key, value in
            if key == "-" { return nil }
            return ImageFacts.saying((value as? String) ?? String(describing: value)).map { .row(ScandaglioRow(label: key, value: $0)) }
        }

        if !isVideo {
            if let place = coordinates(gps) {
                extras.append(.location(latitude: place.0, longitude: place.1))
            } else if let high = altitude(gps) {
                extras.append(.row(ScandaglioRow(label: NSLocalizedString("Exif-GPSAltitude", comment: "GPS海拔"),
                                                 value: String(format: ScandaglioText.altitudeValue, high))))
            }
            if let exif = told(properties) as? [String: Any] {
                extras.append(.block(title: NSLocalizedString("EXIF Metadata", comment: "EXIF元数据"), text: jsonDump(exif)))
            }
            if let xmp = xmpTags(file.imageInfo?.metadata).flatMap(told) as? [String: Any] {
                extras.append(.block(title: NSLocalizedString("XMP / IPTC Metadata", comment: "XMP/IPTC元数据"), text: jsonDump(xmp)))
            }
        } else {
            if let formatted = getVideoMetadataFormatedFFmpeg(for: url), !formatted.isEmpty {
                extras += streamExtras(formatted)
            }
            if let raw = getVideoMetadataFFmpeg(for: url), !raw.isEmpty {
                extras.append(.block(title: NSLocalizedString("Video Metadata", comment: "视频元数据"), text: raw))
            }
        }
        return extras
    }

    /// A value of the metadata without the texts that say nothing, the numbers that are not numbers
    /// and what they leave empty. Nil when nothing is left.
    private static func told(_ value: Any) -> Any? {
        switch value {
        case let text as String:
            return ImageFacts.saying(text) == nil ? nil : text
        case let list as [Any]:
            let kept = list.compactMap(told)
            return kept.isEmpty ? nil : kept
        case let dictionary as [String: Any]:
            let kept = dictionary.compactMapValues(told)
            return kept.isEmpty ? nil : kept
        case let number as NSNumber:
            return number.doubleValue.isFinite ? number : nil
        default:
            return value
        }
    }

    /// The XMP and IPTC tags, without the EXIF and TIFF ones that the EXIF block already has.
    private static func xmpTags(_ metadata: CGImageMetadata?) -> [String: Any]? {
        guard let metadata, let tags = CGImageMetadataCopyTags(metadata) as? [CGImageMetadataTag] else { return nil }
        var result: [String: Any] = [:]
        for tag in tags {
            guard let name = CGImageMetadataTagCopyName(tag) as String?,
                  let prefix = CGImageMetadataTagCopyPrefix(tag) as String?,
                  !["exif", "aux", "exifEX", "tiff"].contains(prefix) else { continue }
            result[prefix + "::" + name] = CGImageMetadataTagCopyValue(tag)
        }
        return result
    }

    /// The FFprobe rows split by stream, as Nami's info window did: container, then each video
    /// and audio stream under its heading. A stream starts at its index key.
    private static func streamExtras(_ pairs: [(String, String)]) -> [ScandaglioExtra] {
        let videoIndex = NSLocalizedString("VideoMetadata-Index", comment: "索引")
        let audioIndex = NSLocalizedString("AudioMetadata-Index", comment: "索引")
        let video = NSLocalizedString("Video Stream", comment: "视频流")
        let audio = NSLocalizedString("Audio Stream", comment: "音频流")
        let created = NSLocalizedString("VideoMetadata-CreationTime", comment: "创建时间")
        var result: [ScandaglioExtra] = [.heading(NSLocalizedString("Container", comment: "容器"))]
        var videos = 0, audios = 0
        for (key, value) in pairs where key != "-" {
            if key == videoIndex {
                videos += 1
                result.append(.heading(videos > 1 ? "\(video) \(videos)" : video))
            } else if key == audioIndex {
                audios += 1
                result.append(.heading(audios > 1 ? "\(audio) \(audios)" : audio))
            }
            // FFprobe writes 'unknown' for what a stream does not declare
            guard let text = ImageFacts.saying(value) else { continue }
            result.append(.row(ScandaglioRow(label: key, value: key == created ? withoutSeconds(text) : text)))
        }
        return result
    }

    /// The creation date as formatVideoMetadata writes it (medium date and time), without seconds.
    /// Anything else is kept as it is.
    private static func withoutSeconds(_ text: String) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        return formatter.date(from: text).map(moment) ?? text
    }

    /// Same output as the info window's JSON dump: sorted keys, pretty printed.
    private static func jsonDump(_ dictionary: [String: Any]) -> String {
        let serializable = dictionary.filter { JSONSerialization.isValidJSONObject([$0.value]) }
        guard let data = try? JSONSerialization.data(withJSONObject: serializable, options: [.prettyPrinted, .sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text.replacingOccurrences(of: "\\/", with: "/")
    }
}
