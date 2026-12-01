import AppKit
import Carbon.HIToolbox

final class PopupPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    override func resignKey() {
        super.resignKey()
        orderOut(nil)
    }
}

final class PopupTable: NSTableView {
    private static let shortcutModifiers: NSEvent.ModifierFlags = [.command, .control, .option, .shift]

    var onEnter: (() -> Void)?
    var onCancel: (() -> Void)?
    var onDelete: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        switch Int(event.keyCode) {
        case kVK_Return, kVK_ANSI_KeypadEnter: onEnter?()
        case kVK_Escape: onCancel?()
        case kVK_ANSI_D where event.modifierFlags.isDisjoint(with: Self.shortcutModifiers): onDelete?()
        case kVK_Delete, kVK_ForwardDelete: onDelete?()
        case kVK_ANSI_J where event.modifierFlags.isDisjoint(with: Self.shortcutModifiers): moveSelection(by: 1)
        case kVK_ANSI_K where event.modifierFlags.isDisjoint(with: Self.shortcutModifiers): moveSelection(by: -1)
        default: super.keyDown(with: event)
        }
    }

    private func moveSelection(by offset: Int) {
        guard selectedRow >= 0 else { return }
        let row = min(max(selectedRow + offset, 0), numberOfRows - 1)
        selectRowIndexes([row], byExtendingSelection: false)
        scrollRowToVisible(row)
    }
}

final class CardRowView: NSTableRowView {
    static let gap: CGFloat = 6
    static let cornerRadius: CGFloat = 10

    private var cardPath: NSBezierPath {
        let rect = bounds.insetBy(dx: 0, dy: Self.gap / 2)
        return NSBezierPath(roundedRect: rect, xRadius: Self.cornerRadius, yRadius: Self.cornerRadius)
    }

    override func drawBackground(in dirtyRect: NSRect) {
        NSColor.labelColor.withAlphaComponent(0.06).setFill()
        cardPath.fill()
    }

    override func drawSelection(in dirtyRect: NSRect) {
        NSColor.controlAccentColor.setFill()
        cardPath.fill()
    }
}

@MainActor
final class Popup: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private static let width: CGFloat = 360
    private static let maxListHeight: CGFloat = 420
    private static let outerPadding: CGFloat = 10
    private static let cardPadding: CGFloat = 10
    private static let headerHeight: CGFloat = 22
    private static let footerHeight: CGFloat = 20
    private static let cornerRadius: CGFloat = 18
    private static let gapFromCaret: CGFloat = 4
    private static let maxTextLines = 3
    private static let thumbnailHeight: CGFloat = 72
    private static let textFont = NSFont.systemFont(ofSize: 13)
    private static let emptyMessage = "Copy something to see it here"

    private static var cardContentWidth: CGFloat {
        width - outerPadding * 2 - cardPadding * 2
    }

    private let onSelect: (ClipItem) -> Void
    private let onDelete: (ClipItem) -> Void
    private let panel = PopupPanel(
        contentRect: .zero,
        styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered,
        defer: true
    )
    private let table = PopupTable()
    private var items: [ClipItem] = []
    private var caret = NSRect.zero

    init(onSelect: @escaping (ClipItem) -> Void, onDelete: @escaping (ClipItem) -> Void) {
        self.onSelect = onSelect
        self.onDelete = onDelete
        super.init()
        configurePanel()
        configureTable()
        panel.contentView = makeContentView()
    }

    func show(_ items: [ClipItem], near caret: NSRect) {
        self.items = items
        self.caret = caret
        reload(selecting: 0)
        panel.orderFrontRegardless()
        panel.makeKey()
        panel.makeFirstResponder(table)
    }

    private func reload(selecting row: Int) {
        table.reloadData()
        let selectedRow = min(row, items.count - 1)
        table.selectRowIndexes(items.isEmpty ? [] : [selectedRow], byExtendingSelection: false)

        let listHeight = min((0..<numberOfRows(in: table)).reduce(0) { $0 + rowHeight($1) }, Self.maxListHeight)
        let height = Self.headerHeight + listHeight + Self.footerHeight + Self.outerPadding * 2
        panel.setFrame(frame(near: caret, size: NSSize(width: Self.width, height: height)), display: true)
        table.scrollRowToVisible(max(selectedRow, 0))
    }

    private func deleteCurrentRow() {
        let row = table.selectedRow
        guard items.indices.contains(row) else { return }
        onDelete(items.remove(at: row))
        reload(selecting: row)
    }

    private func configurePanel() {
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    private func configureTable() {
        let column = NSTableColumn(identifier: .init("item"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.style = .plain
        table.backgroundColor = .clear
        table.intercellSpacing = .zero
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(selectClickedRow)
        table.onEnter = { [weak self] in self?.selectCurrentRow() }
        table.onCancel = { [weak self] in self?.panel.orderOut(nil) }
        table.onDelete = { [weak self] in self?.deleteCurrentRow() }
    }

    private func makeContentView() -> NSView {
        let glass = NSGlassEffectView()
        glass.cornerRadius = Self.cornerRadius

        let content = NSView()
        let header = label("Patto", font: .systemFont(ofSize: 13, weight: .semibold), color: .secondaryLabelColor)
        let footer = label("⏎ Paste    ⌫ or d Delete    esc Close", font: .systemFont(ofSize: 11), color: .tertiaryLabelColor)
        footer.alignment = .center

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true

        for view in [header, scroll, footer] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        let padding = Self.outerPadding
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: content.topAnchor, constant: padding),
            header.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: padding + 4),
            header.heightAnchor.constraint(equalToConstant: Self.headerHeight),

            scroll.topAnchor.constraint(equalTo: header.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: padding),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -padding),
            scroll.bottomAnchor.constraint(equalTo: footer.topAnchor),

            footer.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: padding),
            footer.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -padding),
            footer.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -padding),
            footer.heightAnchor.constraint(equalToConstant: Self.footerHeight),
        ])
        glass.contentView = content
        return glass
    }

    private func label(_ text: String, font: NSFont, color: NSColor) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = font
        field.textColor = color
        return field
    }

    private func frame(near caret: NSRect, size: NSSize) -> NSRect {
        let screen = NSScreen.screens.first { $0.frame.intersects(caret.insetBy(dx: -1, dy: -1)) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        let spaceBelow = caret.minY - Self.gapFromCaret - visible.minY
        let spaceAbove = visible.maxY - caret.maxY - Self.gapFromCaret
        let opensBelow = size.height <= spaceBelow || spaceBelow >= spaceAbove
        let height = min(size.height, max(opensBelow ? spaceBelow : spaceAbove, 0))
        let y = opensBelow ? caret.minY - Self.gapFromCaret - height : caret.maxY + Self.gapFromCaret
        let x = min(max(caret.minX, visible.minX), visible.maxX - size.width)
        return NSRect(x: x, y: y, width: size.width, height: height)
    }

    @objc private func selectClickedRow() {
        guard table.clickedRow >= 0 else { return }
        selectCurrentRow()
    }

    private func selectCurrentRow() {
        let row = table.selectedRow
        panel.orderOut(nil)
        guard items.indices.contains(row) else { return }
        onSelect(items[row])
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        max(items.count, 1)
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        rowHeight(row)
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        items.indices.contains(row)
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        CardRowView()
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard items.indices.contains(row) else {
            return textCell(in: tableView, text: Self.emptyMessage, color: .secondaryLabelColor)
        }
        let item = items[row]
        if let text = item.textPreview {
            return textCell(in: tableView, text: text, color: .labelColor)
        }
        return imageCell(in: tableView, item: item)
    }

    private func rowHeight(_ row: Int) -> CGFloat {
        let contentHeight: CGFloat
        if items.indices.contains(row), items[row].textPreview == nil {
            contentHeight = Self.thumbnailHeight
        } else {
            let text = items.indices.contains(row) ? items[row].textPreview ?? "" : Self.emptyMessage
            contentHeight = textHeight(text)
        }
        return contentHeight + Self.cardPadding * 2 + CardRowView.gap
    }

    private func textHeight(_ text: String) -> CGFloat {
        let lineHeight = ceil(Self.textFont.ascender - Self.textFont.descender + Self.textFont.leading)
        let measured = (text as NSString).boundingRect(
            with: NSSize(width: Self.cardContentWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: Self.textFont]
        ).height
        let lines = min(max(Int(ceil(measured / lineHeight)), 1), Self.maxTextLines)
        return CGFloat(lines) * lineHeight
    }

    private func textCell(in tableView: NSTableView, text: String, color: NSColor) -> NSTableCellView {
        let id = NSUserInterfaceItemIdentifier("text")
        let cell = tableView.makeView(withIdentifier: id, owner: nil) as? NSTableCellView ?? {
            let cell = NSTableCellView()
            cell.identifier = id
            let field = NSTextField(wrappingLabelWithString: "")
            field.font = Self.textFont
            field.maximumNumberOfLines = Self.maxTextLines
            field.lineBreakMode = .byTruncatingTail
            field.cell?.truncatesLastVisibleLine = true
            field.preferredMaxLayoutWidth = Self.cardContentWidth
            cell.textField = field
            pin(field, in: cell)
            return cell
        }()
        cell.textField?.stringValue = text
        cell.textField?.textColor = color
        return cell
    }

    private func imageCell(in tableView: NSTableView, item: ClipItem) -> NSTableCellView {
        let id = NSUserInterfaceItemIdentifier("image")
        let cell = tableView.makeView(withIdentifier: id, owner: nil) as? NSTableCellView ?? {
            let cell = NSTableCellView()
            cell.identifier = id
            let thumbnail = NSImageView()
            thumbnail.imageScaling = .scaleProportionallyUpOrDown
            thumbnail.imageAlignment = .alignLeft
            thumbnail.wantsLayer = true
            thumbnail.layer?.cornerRadius = 6
            thumbnail.layer?.masksToBounds = true
            let caption = NSTextField(labelWithString: "")
            caption.font = .systemFont(ofSize: 11)
            caption.textColor = .secondaryLabelColor
            caption.lineBreakMode = .byTruncatingMiddle
            caption.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

            let stack = NSStackView(views: [thumbnail, caption])
            stack.orientation = .horizontal
            stack.alignment = .bottom
            stack.spacing = 8
            cell.imageView = thumbnail
            cell.textField = caption
            NSLayoutConstraint.activate([
                thumbnail.heightAnchor.constraint(equalToConstant: Self.thumbnailHeight),
                thumbnail.widthAnchor.constraint(lessThanOrEqualToConstant: Self.cardContentWidth * 0.6),
            ])
            pin(stack, in: cell)
            return cell
        }()
        cell.imageView?.image = item.thumbnail?.image
        cell.textField?.stringValue = item.thumbnail?.caption ?? ""
        return cell
    }

    private func pin(_ view: NSView, in cell: NSView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(view)
        let inset = Self.cardPadding
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: inset),
            view.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor, constant: -inset),
            view.topAnchor.constraint(equalTo: cell.topAnchor, constant: inset + CardRowView.gap / 2),
        ])
    }
}
