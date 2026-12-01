import AppKit

struct ClipItem: Equatable {
    struct Representation: Equatable {
        let type: NSPasteboard.PasteboardType
        let data: Data
    }

    static let maxBytes = 4 * 1024 * 1024

    let representations: [Representation]
    let text: String?
    let image: NSImage?

    /// Copies every representation of a pasteboard item.
    /// Nil when it is a file copy, exceeds `maxBytes` in total, or has neither non-blank text nor an image.
    init?(_ item: NSPasteboardItem) {
        guard !item.types.contains(.fileURL) else { return nil }
        var representations: [Representation] = []
        var totalBytes = 0
        for type in item.types {
            guard let data = item.data(forType: type) else { continue }
            totalBytes += data.count
            guard totalBytes <= Self.maxBytes else { return nil }
            representations.append(Representation(type: type, data: data))
        }

        let text = item.string(forType: .string).flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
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
