import Foundation
import CoreGraphics
import ImageIO

/// Marks on their way to another place, or to another window, with the images they show.
struct Clip: Codable {
    var marks: [Mark]
    var images: [String: Data]
}

extension Editor {
    public static let clipType = "com.roccobot.nami.annotate.marks"

    /// The marks chosen, for the clipboard.
    public func clip() -> Data? {
        let list = marks.filter { selection.contains($0.id) }
        guard !list.isEmpty else { return nil }
        var images: [String: Data] = [:]
        for id in Set(list.compactMap(\.picture)) { images[id.uuidString] = pictures[id].flatMap { Self.png($0.image) } }
        return try? JSONEncoder().encode(Clip(marks: list, images: images))
    }

    /// The marks of a clipboard. They go where they were, or beside the ones that are already there.
    @discardableResult
    public func paste(_ data: Data) -> Bool {
        guard let clip = try? JSONDecoder().decode(Clip.self, from: data), !clip.marks.isEmpty else { return false }
        for (name, data) in clip.images {
            guard let id = UUID(uuidString: name), pictures[id] == nil, let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { continue }
            _ = pictures.add(image, id: id)
        }
        var new = clip.marks.map { m -> Mark in
            var t = m.twin()
            t.isLocked = false; t.isHidden = false
            return t
        }.filter { $0.kind != .image || pictures[$0.picture] != nil }
        guard !new.isEmpty else { return false }
        let all = new.dropFirst().reduce(new[0].extent) { $0.union($1.extent) }
        if !all.intersects(visible) { new = new.map { $0.moved(by: visible.middle - all.middle) } }
        let d = CGPoint(x: Self.twinOffset, y: Self.twinOffset)
        while new.contains(where: { n in marks.contains { $0.kind == n.kind && $0.extent.middle.distance(to: n.extent.middle) < 1e-6 } }) { new = new.map { $0.moved(by: d) } }
        endTyping()
        step {
            new.forEach { insert($0) }
            choose(new.map(\.id))
        }
        return true
    }

    /// Lays an image over the picture: as large as it is, or as the part of the picture that is seen, in
    /// its middle and above the mark chosen. `pixels` are those of the longest side of the picture.
    public func lay(_ image: CGImage, name: String, pixels: CGFloat) {
        endTyping()
        let seen = visible.intersection(CGRect(origin: .zero, size: frame)), area = seen.isNull || seen.isEmpty ? CGRect(origin: .zero, size: frame) : seen
        let w = CGFloat(image.width) / pixels, h = CGFloat(image.height) / pixels, k = min(1, area.width / w, area.height / h)
        var m = Mark(.image, look: looks[.image]!, center: area.middle, size: CGSize(width: w * k, height: h * k))
        m.picture = pictures.add(image)
        m.pictureName = name
        step {
            insert(m, above: marks.last { selection.contains($0.id) }?.id)
            choose([m.id])
        }
    }

    public static func png(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let d = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(d, image, nil)
        return CGImageDestinationFinalize(d) ? data as Data : nil
    }
}
