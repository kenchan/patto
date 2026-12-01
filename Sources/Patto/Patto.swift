import AppKit

@main
@MainActor
enum Patto {
    static let app = AppDelegate()

    static func main() {
        let nsApp = NSApplication.shared
        nsApp.setActivationPolicy(.accessory)
        nsApp.delegate = app
        nsApp.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let delayForFocusToReturn: TimeInterval = 0.05

    private let history = History()
    private lazy var popup = Popup(
        onSelect: { [weak self] in self?.paste($0) },
        onDelete: { [weak self] in self?.history.remove($0) }
    )
    private var statusItem: NSStatusItem?
    private var hotKey: HotKey?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let setting = UserDefaults.standard.string(forKey: "shortcut")
        let configured = setting.flatMap(Shortcut.init)
        let shortcut = configured ?? .default
        hotKey = HotKey(shortcut) { [weak self] in self?.showPopup() }
        let rejectedSetting = configured == nil ? setting : nil
        statusItem = makeStatusItem(shortcut: shortcut, registered: hotKey != nil, rejectedSetting: rejectedSetting)
        Accessibility.requestPermission()
        history.start()
    }

    private func showPopup() {
        let caret = Caret.rect() ?? NSRect(origin: NSEvent.mouseLocation, size: .zero)
        history.checkPasteboard()
        popup.show(history.items, near: caret)
    }

    private func paste(_ item: ClipItem) {
        history.write(item)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.delayForFocusToReturn) {
            Paste.commandV()
        }
    }

    private func makeStatusItem(shortcut: Shortcut, registered: Bool, rejectedSetting: String?) -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "Patto")
        let menu = NSMenu()
        menu.addItem(disabledItem("Patto  \(shortcut.display)"))
        if let rejectedSetting {
            menu.addItem(disabledItem("Invalid shortcut setting: \(rejectedSetting)"))
        }
        if !registered {
            menu.addItem(disabledItem("Could not register the shortcut"))
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Patto", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        return item
    }

    private func disabledItem(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }
}
