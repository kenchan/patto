import AppKit

struct ClipItem: Equatable {
    struct Representation: Equatable {
        let type: NSPasteboard.PasteboardType
        let data: Data
    }

    static let maxBytes = 4 * 1024 * 1024
    static let keptTypes: [NSPasteboard.PasteboardType] = [.string, .rtf, .html, .URL, .png, .tiff]

    let representations: [Representation]
    let text: String?
    let image: NSImage?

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

        let text = representations.first { $0.type == .string }
            .flatMap { String(data: $0.data, encoding: .utf8) }
            .flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        let image = text == nil ? Self.image(in: representations) : nil
        guard text != nil || image != nil else { return nil }

        self.representations = representations
        self.text = text
        self.image = image
    }

    var pasteboardItem: NSPasteboardItem {
        let item = NSPasteboardItem()
        for representation in representations {
            item.setData(representation.data, forType: representation.type)
        }
        return item
    }

    var imagePixelSize: NSSize? {
        guard let rep = image?.representations.first else { return nil }
        return NSSize(width: rep.pixelsWide, height: rep.pixelsHigh)
    }

    static func == (lhs: ClipItem, rhs: ClipItem) -> Bool {
        lhs.representations == rhs.representations
    }

    private static func image(in representations: [Representation]) -> NSImage? {
        let imageTypes: [NSPasteboard.PasteboardType] = [.png, .tiff]
        for type in imageTypes {
            if let representation = representations.first(where: { $0.type == type }),
               let image = NSImage(data: representation.data) {
                return image
            }
        }
        return nil
    }
}
