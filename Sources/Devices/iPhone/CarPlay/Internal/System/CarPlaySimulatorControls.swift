import AppKit
import ApplicationServices
import CoreGraphics

/// The controls in CarPlay Simulator's window, through Accessibility: the
/// car's connection button names the CarPlay session (`CarPlaySession`) and
/// connects it when pressed — no pointer, no focus change. Needs
/// Accessibility permission.
enum CarPlaySimulatorControls {
    /// The connection button of the window at `car`'s frame, and the session
    /// it names.
    static func connection(of car: CarPlaySimulatorCar) -> (button: AXUIElement, session: CarPlaySession)? {
        guard let window = window(at: car.frame) else { return nil }
        return find(in: window, depth: 0)
    }

    static func press(_ button: AXUIElement) -> Bool {
        AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
    }

    private static func window(at frame: CGRect) -> AXUIElement? {
        guard let app = NSRunningApplication
            .runningApplications(withBundleIdentifier: HostCarPlaySimulator.bundleID).first
        else { return nil }
        let windows: [AXUIElement] = value(AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute) ?? []
        return windows.first { window in
            guard let position: AXValue = value(window, kAXPositionAttribute),
                let size: AXValue = value(window, kAXSizeAttribute)
            else { return false }
            var origin = CGPoint.zero, extent = CGSize.zero
            AXValueGetValue(position, .cgPoint, &origin)
            AXValueGetValue(size, .cgSize, &extent)
            return CGRect(origin: origin, size: extent) == frame
        }
    }

    private static func find(in element: AXUIElement, depth: Int) -> (AXUIElement, CarPlaySession)? {
        if (value(element, kAXRoleAttribute) as String?) == kAXButtonRole,
            let description: String = value(element, kAXDescriptionAttribute),
            let session = CarPlaySession(buttonDescription: description) {
            return (element, session)
        }
        guard depth < 12 else { return nil }
        let children: [AXUIElement] = value(element, kAXChildrenAttribute) ?? []
        for child in children {
            if let found = find(in: child, depth: depth + 1) { return found }
        }
        return nil
    }

    private static func value<T>(_ element: AXUIElement, _ attribute: String) -> T? {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &raw) == .success else { return nil }
        return raw as? T
    }
}
