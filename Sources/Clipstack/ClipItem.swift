import AppKit
import ImageIO

struct ClipItem: Equatable {
    struct Representation: Equatable {
        let type: NSPasteboard.PasteboardType
        let data: Data
    }

    static let maxBytes = 4 * 1024 * 1024
    static let keptTypes: [NSPasteboard.PasteboardType] = [.string, .rtf, .html, .URL, .png, .tiff]

    struct Thumbnail {
        let image: NSImage
        let pixelSize: NSSize
    }

    static let maxPreviewLength = 500
    static let thumbnailMaxPixelSize = 144

    let representations: [Representation]
    let textPreview: String?
    let thumbnail: Thumbnail?

    /// Copies the `keptTypes` representations of a pasteboard item, in that order, while they fit in `maxBytes`;
    /// a representation that does not fit is left out.
    /// Nil when it is a file copy or keeps neither non-blank text nor an image.
    init?(_ item: NSPasteboardItem) {
        guard !item.types.contains(.fileURL) else { return nil }
        var representations: [Representation] = []
        var remainingBytes = Self.maxBytes
        for type in Self.keptTypes where item.types.contains(type) {
            guard let data = item.data(forType: type), data.count <= remainingBytes else { continue }
            remainingBytes -= data.count
            representations.append(Representation(type: type, data: data))
        }

        let textPreview = representations.first { $0.type == .string }
            .flatMap { String(data: $0.data, encoding: .utf8) }
            .map { String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxPreviewLength)) }
            .flatMap { $0.isEmpty ? nil : $0 }
        let thumbnail = textPreview == nil ? Self.thumbnail(of: representations) : nil
        guard textPreview != nil || thumbnail != nil else { return nil }

        self.representations = representations
        self.textPreview = textPreview
        self.thumbnail = thumbnail
    }

    var pasteboardItem: NSPasteboardItem {
        let item = NSPasteboardItem()
        for representation in representations {
            item.setData(representation.data, forType: representation.type)
        }
        return item
    }

    static func == (lhs: ClipItem, rhs: ClipItem) -> Bool {
        lhs.representations == rhs.representations
    }

    private static func thumbnail(of representations: [Representation]) -> Thumbnail? {
        let imageTypes: [NSPasteboard.PasteboardType] = [.png, .tiff]
        for type in imageTypes {
            if let representation = representations.first(where: { $0.type == type }),
               let thumbnail = thumbnail(of: representation.data) {
                return thumbnail
            }
        }
        return nil
    }

    private static func thumbnail(of data: Data) -> Thumbnail? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnailMaxPixelSize,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let pointSize = NSSize(width: CGFloat(image.width) / 2, height: CGFloat(image.height) / 2)
        return Thumbnail(image: NSImage(cgImage: image, size: pointSize), pixelSize: NSSize(width: width, height: height))
    }
}
