import Carbon.HIToolbox
import Foundation

struct Shortcut {
    static let `default` = Shortcut("cmd+shift+v")!

    var keyCode: UInt32
    var modifiers: UInt32
    var display: String

    private static let commandLikeModifiers = UInt32(cmdKey | controlKey | optionKey)

    private static let modifierTable: [String: UInt32] = [
        "ctrl": UInt32(controlKey), "control": UInt32(controlKey),
        "opt": UInt32(optionKey), "option": UInt32(optionKey), "alt": UInt32(optionKey),
        "shift": UInt32(shiftKey),
        "cmd": UInt32(cmdKey), "command": UInt32(cmdKey),
    ]

    private static let modifierSymbolsInMenuOrder: [(UInt32, String)] = [
        (UInt32(controlKey), "⌃"), (UInt32(optionKey), "⌥"), (UInt32(shiftKey), "⇧"), (UInt32(cmdKey), "⌘"),
    ]

    private static let keyTable: [String: Int] = [
        "a": kVK_ANSI_A, "b": kVK_ANSI_B, "c": kVK_ANSI_C, "d": kVK_ANSI_D, "e": kVK_ANSI_E,
        "f": kVK_ANSI_F, "g": kVK_ANSI_G, "h": kVK_ANSI_H, "i": kVK_ANSI_I, "j": kVK_ANSI_J,
        "k": kVK_ANSI_K, "l": kVK_ANSI_L, "m": kVK_ANSI_M, "n": kVK_ANSI_N, "o": kVK_ANSI_O,
        "p": kVK_ANSI_P, "q": kVK_ANSI_Q, "r": kVK_ANSI_R, "s": kVK_ANSI_S, "t": kVK_ANSI_T,
        "u": kVK_ANSI_U, "v": kVK_ANSI_V, "w": kVK_ANSI_W, "x": kVK_ANSI_X, "y": kVK_ANSI_Y,
        "z": kVK_ANSI_Z,
        "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4,
        "5": kVK_ANSI_5, "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9,
        "space": kVK_Space,
    ]

    /// Parses a spec such as `"cmd+shift+v"`: modifiers and a key joined by `+`.
    /// Modifiers are `cmd`, `shift`, `ctrl` and `opt`; keys are a–z, 0–9 and `space`.
    /// Nil unless at least one of `cmd`, `ctrl` or `opt` is included.
    init?(_ spec: String) {
        let parts = spec.lowercased().split(separator: "+").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let key = parts.last, let code = Self.keyTable[key] else { return nil }
        var modifiers: UInt32 = 0
        for name in parts.dropLast() {
            guard let flag = Self.modifierTable[name] else { return nil }
            modifiers |= flag
        }
        guard modifiers & Self.commandLikeModifiers != 0 else { return nil }
        keyCode = UInt32(code)
        self.modifiers = modifiers
        let symbols = Self.modifierSymbolsInMenuOrder.filter { modifiers & $0.0 != 0 }.map(\.1).joined()
        display = symbols + (key == "space" ? "Space" : key.uppercased())
    }
}

@MainActor
final class HotKey {
    private static let signature = OSType(0x434C_5053)
    private static var handler: (() -> Void)?
    private var ref: EventHotKeyRef?

    /// Nil when the system refuses the registration, for example because the combination is already taken.
    init?(_ shortcut: Shortcut, handler: @escaping () -> Void) {
        Self.handler = handler
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installStatus = InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            MainActor.assumeIsolated { HotKey.handler?() }
            return noErr
        }, 1, &spec, nil, nil)
        guard installStatus == noErr else {
            NSLog("Clipstack: InstallEventHandler failed (%d)", installStatus)
            return nil
        }

        let id = EventHotKeyID(signature: Self.signature, id: 1)
        let options = OptionBits(kEventHotKeyExclusive)
        let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, id, GetApplicationEventTarget(), options, &ref)
        guard status == noErr else {
            NSLog("Clipstack: RegisterEventHotKey failed (%d)", status)
            return nil
        }
    }
}
