import AppKit
import ApplicationServices

/// Accessibility helpers for finding and moving the window under the cursor.
enum WindowAX {
    /// The top-level window element at a screen point (top-left origin), or nil.
    static func window(atTopLeft point: CGPoint) -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        var element: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &element) == .success,
              var current = element else { return nil }

        // The hit element is usually a control; climb to its window ancestor.
        for _ in 0..<12 {
            if role(of: current) == (kAXWindowRole as String) { return current }
            guard let next = parent(of: current) else { break }
            current = next
        }
        return nil
    }

    /// The frontmost app's focused window, for keyboard-driven snapping.
    static func focusedWindow() -> AXUIElement? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let value else { return nil }
        return (value as! AXUIElement)
    }

    /// Every top-level window of the app with `pid` (front-to-back AX order).
    /// A short messaging timeout keeps one hung app from stalling callers that
    /// sweep every running app (the AX default is a painful 6 s).
    static func windows(ofAppWithPID pid: pid_t) -> [AXUIElement] {
        let axApp = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(axApp, 0.25)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &value) == .success,
              let windows = value as? [AXUIElement] else { return [] }
        return windows
    }

    /// The window of app `pid` that a captured shot stands for.
    static func match(title: String, frame: CGRect, pid: pid_t, allowGuess: Bool) -> AXUIElement? {
        let windows = windows(ofAppWithPID: pid)
        let candidates = windows.map {
            WindowMatcher.Candidate(title: self.title(of: $0), frame: self.frame(of: $0), isMinimized: isMinimized($0))
        }
        return WindowMatcher.index(title: title, frame: frame, in: candidates, allowGuess: allowGuess).map { windows[$0] }
    }

    static func isMinimized(_ window: AXUIElement) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &value) == .success
        else { return false }
        return (value as? Bool) == true
    }

    static func title(of window: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    static func position(of window: AXUIElement) -> CGPoint? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &value) == .success else { return nil }
        var point = CGPoint.zero
        AXValueGetValue(value as! AXValue, .cgPoint, &point)
        return point
    }

    /// The window's frame in AX (top-left origin) coordinates.
    static func frame(of window: AXUIElement) -> CGRect? {
        var sizeValue: CFTypeRef?
        guard let position = position(of: window),
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeValue) == .success
        else { return nil }
        var size = CGSize.zero
        AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)
        return CGRect(origin: position, size: size)
    }

    /// Move and resize a window to a Cocoa (bottom-left) rect. Position is set
    /// twice — some apps clamp a resize against the old position, so a second set
    /// after sizing lands it where we want.
    static func setFrame(_ window: AXUIElement, cocoaRect: CGRect) {
        let ax = ScreenGeometry.axRect(fromCocoa: cocoaRect)
        var origin = ax.origin
        var size = ax.size
        if let value = AXValueCreate(.cgPoint, &origin) {
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
        }
        if let value = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
        }
        if let value = AXValueCreate(.cgPoint, &origin) {
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
        }
    }

    private static func role(of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func parent(of element: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXParentAttribute as CFString, &value) == .success,
              let parent = value else { return nil }
        return (parent as! AXUIElement)
    }
}
