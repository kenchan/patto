import AppKit

@main
@MainActor
enum Clipstack {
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
    private lazy var popup = Popup { [weak self] in self?.paste($0) }
    private var statusItem: NSStatusItem?
    private var hotKey: HotKey?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let shortcut = UserDefaults.standard.string(forKey: "shortcut").flatMap(Shortcut.init) ?? .default
        hotKey = HotKey(shortcut) { [weak self] in self?.showPopup() }
        statusItem = makeStatusItem(shortcut: shortcut, registered: hotKey != nil)
        Accessibility.requestPermission()
        history.start()
    }

    private func showPopup() {
        let caret = Caret.rect() ?? NSRect(origin: NSEvent.mouseLocation, size: .zero)
        history.checkPasteboard()
        popup.show(history.items, near: caret)
    }

    private func paste(_ string: String) {
        history.write(string)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.delayForFocusToReturn) {
            Paste.commandV()
        }
    }

    private func makeStatusItem(shortcut: Shortcut, registered: Bool) -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "Clipstack")
        let menu = NSMenu()
        menu.addItem(disabledItem("Clipstack  \(shortcut.display)"))
        if !registered {
            menu.addItem(disabledItem("Could not register the shortcut"))
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Clipstack", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        return item
    }

    private func disabledItem(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }
}
