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
    var onEnter: (() -> Void)?
    var onCancel: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        switch Int(event.keyCode) {
        case kVK_Return, kVK_ANSI_KeypadEnter: onEnter?()
        case kVK_Escape: onCancel?()
        default: super.keyDown(with: event)
        }
    }
}

@MainActor
final class Popup: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private static let width: CGFloat = 380
    private static let rowHeight: CGFloat = 24
    private static let visibleRows = 10
    private static let padding: CGFloat = 6
    private static let gapFromCaret: CGFloat = 4
    private static let maxDisplayLength = 200
    private static let emptyMessage = "No history"

    private let onSelect: (String) -> Void
    private let panel = PopupPanel(
        contentRect: .zero,
        styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered,
        defer: true
    )
    private let table = PopupTable()
    private var items: [String] = []

    init(onSelect: @escaping (String) -> Void) {
        self.onSelect = onSelect
        super.init()
        configurePanel()
        configureTable()
        panel.contentView = makeContentView()
    }

    func show(_ items: [String], near caret: NSRect) {
        self.items = items
        table.reloadData()
        table.selectRowIndexes([0], byExtendingSelection: false)
        table.scrollRowToVisible(0)

        let rowCount = max(items.count, 1)
        let height = CGFloat(min(rowCount, Self.visibleRows)) * Self.rowHeight + Self.padding * 2
        panel.setFrame(frame(below: caret, size: NSSize(width: Self.width, height: height)), display: true)
        panel.orderFrontRegardless()
        panel.makeKey()
        panel.makeFirstResponder(table)
    }

    private func configurePanel() {
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    private func configureTable() {
        let column = NSTableColumn(identifier: .init("text"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.style = .plain
        table.backgroundColor = .clear
        table.rowHeight = Self.rowHeight
        table.intercellSpacing = .zero
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(selectClickedRow)
        table.onEnter = { [weak self] in self?.selectCurrentRow() }
        table.onCancel = { [weak self] in self?.panel.orderOut(nil) }
    }

    private func makeContentView() -> NSView {
        let background = NSVisualEffectView()
        background.material = .menu
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 8
        background.layer?.masksToBounds = true

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.translatesAutoresizingMaskIntoConstraints = false

        background.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: Self.padding),
            scroll.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -Self.padding),
            scroll.topAnchor.constraint(equalTo: background.topAnchor, constant: Self.padding),
            scroll.bottomAnchor.constraint(equalTo: background.bottomAnchor, constant: -Self.padding),
        ])
        return background
    }

    private func frame(below caret: NSRect, size: NSSize) -> NSRect {
        let screen = NSScreen.screens.first { $0.frame.intersects(caret.insetBy(dx: -1, dy: -1)) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        var origin = NSPoint(x: caret.minX, y: caret.minY - Self.gapFromCaret - size.height)
        if origin.y < visible.minY {
            origin.y = caret.maxY + Self.gapFromCaret
        }
        origin.x = min(max(origin.x, visible.minX), visible.maxX - size.width)
        origin.y = min(max(origin.y, visible.minY), visible.maxY - size.height)
        return NSRect(origin: origin, size: size)
    }

    @objc private func selectClickedRow() {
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

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = reusableCell(in: tableView)
        if items.indices.contains(row) {
            cell.textField?.stringValue = oneLine(items[row])
            cell.textField?.textColor = .labelColor
        } else {
            cell.textField?.stringValue = Self.emptyMessage
            cell.textField?.textColor = .secondaryLabelColor
        }
        return cell
    }

    private func oneLine(_ text: String) -> String {
        let flattened = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\n", with: " ⏎ ")
        return String(flattened.prefix(Self.maxDisplayLength))
    }

    private func reusableCell(in tableView: NSTableView) -> NSTableCellView {
        let id = NSUserInterfaceItemIdentifier("cell")
        if let cell = tableView.makeView(withIdentifier: id, owner: nil) as? NSTableCellView {
            return cell
        }
        let cell = NSTableCellView()
        cell.identifier = id
        let field = NSTextField(labelWithString: "")
        field.lineBreakMode = .byTruncatingTail
        field.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(field)
        cell.textField = field
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 6),
            field.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
            field.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }
}
