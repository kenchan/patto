import AppKit
import ApplicationServices
import Carbon.HIToolbox

enum Accessibility {
    // Not kAXTrustedCheckOptionPrompt: Swift 6 rejects it as non-concurrency-safe global state, so we hold its value instead
    private static let trustedCheckOptionPrompt = "AXTrustedCheckOptionPrompt"

    static func requestPermission() {
        _ = AXIsProcessTrustedWithOptions([trustedCheckOptionPrompt: true] as CFDictionary)
    }
}

enum Paste {
    static func commandV() {
        guard AXIsProcessTrusted() else { return }
        let source = CGEventSource(stateID: .combinedSessionState)
        let vKey = CGKeyCode(kVK_ANSI_V)
        for keyDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: keyDown)
            event?.flags = .maskCommand
            event?.post(tap: .cgSessionEventTap)
        }
    }
}
