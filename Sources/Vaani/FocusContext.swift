import AppKit
import ApplicationServices

/// Reads the focused text field through Accessibility: the selected text
/// (for Edit Mode) and the text just before the cursor (for context). Many
/// native apps support this; some web and Electron apps return nothing, and
/// Vaani then carries on without it.
enum FocusContext {
    private static func focusedElement() -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &value) == .success,
              let v = value, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }

    private static func string(_ el: AXUIElement, _ attr: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &value) == .success else { return nil }
        return value as? String
    }

    /// Secure (password) fields are never read.
    private static func isSecure(_ el: AXUIElement) -> Bool {
        string(el, kAXSubroleAttribute) == (kAXSecureTextFieldSubrole as String)
    }

    static func selectedText() -> String? {
        guard let el = focusedElement(), !isSecure(el), let s = string(el, kAXSelectedTextAttribute) else { return nil }
        return s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : s
    }

    /// Up to `limit` characters before the cursor.
    static func textBeforeCursor(limit: Int = 1200) -> String? {
        guard let el = focusedElement(), !isSecure(el), let all = string(el, kAXValueAttribute), !all.isEmpty else { return nil }
        var rangeValue: CFTypeRef?
        var end = all.utf16.count
        if AXUIElementCopyAttributeValue(el, kAXSelectedTextRangeAttribute as CFString, &rangeValue) == .success,
           let rv = rangeValue, CFGetTypeID(rv) == AXValueGetTypeID() {
            var r = CFRange()
            if AXValueGetValue(rv as! AXValue, .cfRange, &r) { end = min(end, max(0, r.location)) }
        }
        let utf16 = Array(all.utf16)
        let start = max(0, end - limit)
        return String(decoding: utf16[start..<end], as: UTF16.self)
    }
}
