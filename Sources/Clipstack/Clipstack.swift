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
    private let history = History()
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = makeStatusItem()
        history.start()
    }

    private func makeStatusItem() -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "Clipstack")
        let menu = NSMenu()
        menu.addItem(disabledItem("Clipstack"))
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
