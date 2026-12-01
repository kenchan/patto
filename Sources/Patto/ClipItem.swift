import AppKit
import ImageIO

struct ClipItem: Equatable {
    struct Representation: Equatable {
        let type: NSPasteboard.PasteboardType
        let data: Data
    }

    struct Thumbnail {
        let image: NSImage
        let caption: String
    }

    static let maxBytes = 4 * 1024 * 1024
    static let keptTypes: [NSPasteboard.PasteboardType] = [.string, .rtf, .html, .URL, .png, .tiff]
    static let fileTypes: [NSPasteboard.PasteboardType] = [.fileURL, .string]
    static let maxPreviewLength = 500
    static let thumbnailMaxPixelSize = 144

    let pasteboardItemRepresentations: [[Representation]]
    let textPreview: String?
    let thumbnail: Thumbnail?

    /// Copies the `keptTypes` representations of the first pasteboard item, in that order, while they fit in
    /// `maxBytes`; a representation that does not fit is left out. A file copy keeps the `fileTypes` of every item
    /// instead, so all copied files paste back as files.
    /// Nil when nothing is left that can be shown: non-blank text, an image, or a file.
    init?(_ items: [NSPasteboardItem]) {
        guard let first = items.first else { return nil }
        let isFileCopy = first.types.contains(.fileURL)
        let sources = isFileCopy ? items : [first]
        let types = isFileCopy ? Self.fileTypes : Self.keptTypes

        var remainingBytes = Self.maxBytes
        let itemRepresentations = sources.map { item in
            types.filter(item.types.contains).compactMap { type -> Representation? in
                guard let data = item.data(forType: type), data.count <= remainingBytes else { return nil }
                remainingBytes -= data.count
                return Representation(type: type, data: data)
            }
        }

        let textPreview: String?
        let thumbnail: Thumbnail?
        if isFileCopy {
            textPreview = nil
            thumbnail = Self.fileThumbnail(of: itemRepresentations)
        } else {
            textPreview = Self.textPreview(of: itemRepresentations[0])
            thumbnail = textPreview == nil ? Self.imageThumbnail(of: itemRepresentations[0]) : nil
        }
        guard textPreview != nil || thumbnail != nil else { return nil }

        pasteboardItemRepresentations = itemRepresentations
        self.textPreview = textPreview
        self.thumbnail = thumbnail
    }

    var pasteboardItems: [NSPasteboardItem] {
        pasteboardItemRepresentations.map { representations in
            let item = NSPasteboardItem()
            for representation in representations {
                item.setData(representation.data, forType: representation.type)
            }
            return item
        }
    }

    static func == (lhs: ClipItem, rhs: ClipItem) -> Bool {
        lhs.pasteboardItemRepresentations == rhs.pasteboardItemRepresentations
    }

    private static func textPreview(of representations: [Representation]) -> String? {
        representations.first { $0.type == .string }
            .flatMap { String(data: $0.data, encoding: .utf8) }
            .map { String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxPreviewLength)) }
            .flatMap { $0.isEmpty ? nil : $0 }
    }

    private static func fileThumbnail(of itemRepresentations: [[Representation]]) -> Thumbnail? {
        let urls = itemRepresentations.compactMap { representations in
            representations.first { $0.type == .fileURL }.flatMap { URL(dataRepresentation: $0.data, relativeTo: nil) }
        }
        guard let firstURL = urls.first else { return nil }
        let others = urls.count - 1
        let caption = others == 0 ? firstURL.lastPathComponent : "\(firstURL.lastPathComponent) and \(others) more"
        return Thumbnail(image: NSWorkspace.shared.icon(forFile: firstURL.path), caption: caption)
    }

    private static func imageThumbnail(of representations: [Representation]) -> Thumbnail? {
        let imageTypes: [NSPasteboard.PasteboardType] = [.png, .tiff]
        for type in imageTypes {
            if let representation = representations.first(where: { $0.type == type }),
               let thumbnail = imageThumbnail(of: representation.data) {
                return thumbnail
            }
        }
        return nil
    }

    private static func imageThumbnail(of data: Data) -> Thumbnail? {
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
        return Thumbnail(image: NSImage(cgImage: image, size: pointSize), caption: "\(width)×\(height)")
    }
}
