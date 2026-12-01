import AppKit
import ApplicationServices

@MainActor
enum Caret {
    private static let messagingTimeout: Float = 0.2
    private static let manualAccessibilityAttribute = "AXManualAccessibility"
    private static let selectedTextMarkerRangeAttribute = "AXSelectedTextMarkerRange"
    private static let boundsForTextMarkerRangeAttribute = "AXBoundsForTextMarkerRange"
    private static let singleLineFieldMaxHeight: CGFloat = 60
    private static let textFieldRoles: Set<String> = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole]

    /// The caret rectangle of the focused text field in the frontmost app, in AppKit screen coordinates,
    /// asked first by character range and then by text marker range.
    /// Falls back to the frame of a single-line field when the caret is unavailable; nil when neither is.
    static func rect() -> NSRect? {
        guard AXIsProcessTrusted(), let element = focusedElement() else { return nil }
        return selectionBounds(of: element) ?? selectedTextMarkerBounds(of: element) ?? singleLineFieldFrame(of: element)
    }

    private static func focusedElement() -> AXUIElement? {
        if let app = NSWorkspace.shared.frontmostApplication {
            let appElement = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(appElement, messagingTimeout)
            enableAccessibilityForChromium(appElement)
            if let element = copyElement(appElement, kAXFocusedUIElementAttribute) {
                AXUIElementSetMessagingTimeout(element, messagingTimeout)
                return element
            }
        }
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, messagingTimeout)
        guard let element = copyElement(system, kAXFocusedUIElementAttribute) else { return nil }
        AXUIElementSetMessagingTimeout(element, messagingTimeout)
        return element
    }

    // Not AXEnhancedUserInterface: it also works, but it breaks window animations in the target app
    private static func enableAccessibilityForChromium(_ appElement: AXUIElement) {
        AXUIElementSetAttributeValue(appElement, manualAccessibilityAttribute as CFString, kCFBooleanTrue)
    }

    private static func selectionBounds(of element: AXUIElement) -> NSRect? {
        guard let rangeValue = copyValue(element, kAXSelectedTextRangeAttribute) else { return nil }
        var range = CFRange()
        guard AXValueGetValue(rangeValue, .cfRange, &range) else { return nil }
        return caretAfterPreviousCharacter(of: element, range: range) ?? bounds(of: element, range: range)
    }

    private static func caretAfterPreviousCharacter(of element: AXUIElement, range: CFRange) -> NSRect? {
        guard range.length == 0, range.location > 0 else { return nil }
        let previousRange = CFRange(location: range.location - 1, length: 1)
        let previousIsNewline = string(of: element, range: previousRange).map { $0.allSatisfy(\.isNewline) } ?? false
        guard !previousIsNewline,
              let previous = bounds(of: element, range: previousRange)
        else { return nil }
        return NSRect(x: previous.maxX, y: previous.minY, width: 0, height: previous.height)
    }

    private static func selectedTextMarkerBounds(of element: AXUIElement) -> NSRect? {
        guard let markerRange = copyAttribute(element, selectedTextMarkerRangeAttribute) else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
            element, boundsForTextMarkerRangeAttribute as CFString, markerRange, &value
        ) == .success,
            let boundsValue = value.flatMap(asAXValue)
        else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(boundsValue, .cgRect, &rect) else { return nil }
        return onScreen(rect)
    }

    private static func string(of element: AXUIElement, range: CFRange) -> String? {
        guard let value = parameterizedAttribute(element, kAXStringForRangeParameterizedAttribute, range: range) else {
            return nil
        }
        return value as? String
    }

    private static func bounds(of element: AXUIElement, range: CFRange) -> NSRect? {
        guard let boundsValue = parameterizedAttribute(element, kAXBoundsForRangeParameterizedAttribute, range: range)
            .flatMap(asAXValue)
        else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(boundsValue, .cgRect, &rect) else { return nil }
        return onScreen(rect)
    }

    private static func singleLineFieldFrame(of element: AXUIElement) -> NSRect? {
        guard let role = copyAttribute(element, kAXRoleAttribute) as? String, textFieldRoles.contains(role),
              let positionValue = copyValue(element, kAXPositionAttribute),
              let sizeValue = copyValue(element, kAXSizeAttribute)
        else { return nil }
        var position = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(positionValue, .cgPoint, &position),
              AXValueGetValue(sizeValue, .cgSize, &size),
              size.height <= singleLineFieldMaxHeight
        else { return nil }
        return onScreen(CGRect(origin: position, size: size))
    }

    private static func onScreen(_ topLeftOriginRect: CGRect) -> NSRect? {
        guard topLeftOriginRect.height > 0, topLeftOriginRect.origin != .zero else { return nil }
        let primaryScreenHeight = NSScreen.screens.first?.frame.height ?? 0
        let rect = NSRect(
            x: topLeftOriginRect.minX,
            y: primaryScreenHeight - topLeftOriginRect.maxY,
            width: topLeftOriginRect.width,
            height: topLeftOriginRect.height
        )
        guard NSScreen.screens.contains(where: { $0.frame.intersects(rect.insetBy(dx: -1, dy: -1)) }) else {
            return nil
        }
        return rect
    }

    private static func copyElement(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let value = copyAttribute(element, attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else {
            return nil
        }
        return unsafeDowncast(value, to: AXUIElement.self)
    }

    private static func copyValue(_ element: AXUIElement, _ attribute: String) -> AXValue? {
        copyAttribute(element, attribute).flatMap(asAXValue)
    }

    private static func asAXValue(_ value: CFTypeRef) -> AXValue? {
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        return unsafeDowncast(value, to: AXValue.self)
    }

    private static func parameterizedAttribute(_ element: AXUIElement, _ attribute: String, range: CFRange) -> CFTypeRef? {
        var range = range
        guard let rangeValue = AXValueCreate(.cfRange, &range) else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, attribute as CFString, rangeValue, &value) == .success
        else { return nil }
        return value
    }

    private static func copyAttribute(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value
    }
}
