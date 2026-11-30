import AppKit
import BaguetteDevice
import CoreGraphics
import IOKit.pwr_mgt

/// The displays attached to this Mac, as CoreGraphics lists them — none of
/// this asks for Screen Recording. Integration-only: the decisions are in
/// `MacDisplays` and `MacDisplayInfo`.
public enum HostDisplayList {
    /// Active displays, and those asleep: a display that has gone to sleep
    /// stays listed, and is woken when it is watched or driven. A display
    /// online but neither (one a hardware mirror set can't draw) is left out.
    public static func all() -> [MacDisplayInfo] {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return [] }
        let locked = isLocked()
        return ids.prefix(Int(count)).filter { CGDisplayIsAsleep($0) != 0 || isListed($0) }.compactMap(info)
            .map { var display = $0; display.isLocked = locked; return display }
    }

    /// Whether the Mac's screen is locked, as the login window says.
    private static func isLocked() -> Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    /// Wake display `id` when it is asleep, as someone at the Mac touching it
    /// would — a posted event doesn't. Waits, up to two seconds, until the Mac
    /// draws it again; returns at once when it is awake.
    @Sendable static func wake(_ id: UInt32) {
        guard CGDisplayIsAsleep(id) != 0 else { return }
        var assertion: IOPMAssertionID = 0
        guard IOPMAssertionDeclareUserActivity("baguette: watching or driving this display" as CFString,
                                               kIOPMUserActiveLocal, &assertion) == kIOReturnSuccess else { return }
        defer { IOPMAssertionRelease(assertion) }
        let deadline = Date().addingTimeInterval(2)
        while !isListed(id), Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
    }

    /// Where display `id` is on the desktop now — cheap enough for every gesture; nil when it's gone.
    @Sendable static func bounds(of id: UInt32) -> Rect? {
        let bounds = CGDisplayBounds(id)
        guard bounds.width > 0 else { return nil }
        return Rect(origin: Point(x: bounds.origin.x, y: bounds.origin.y), size: Size(width: bounds.width, height: bounds.height))
    }

    /// The main display now: where the menu bar, the Dock and new windows are.
    @usableFromInline @Sendable static func main() -> UInt32 { CGMainDisplayID() }

    /// Whether the Mac lists the display `id` now.
    @usableFromInline @Sendable static func isListed(_ id: UInt32) -> Bool {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success else { return false }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return false }
        return ids.prefix(Int(count)).contains(id)
    }

    private static func info(_ id: CGDirectDisplayID) -> MacDisplayInfo? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
              let text = CFUUIDCreateString(nil, uuid) as String?
        else { return nil }
        let bounds = CGDisplayBounds(id)
        return MacDisplayInfo(
            id: id, uuid: text, name: name(of: id), isMain: CGDisplayIsMain(id) != 0,
            bounds: Rect(origin: Point(x: bounds.origin.x, y: bounds.origin.y),
                         size: Size(width: bounds.width, height: bounds.height)),
            isAsleep: CGDisplayIsAsleep(id) != 0)
    }

    /// The name System Settings shows ("Built-in Retina Display").
    private static func name(of id: CGDirectDisplayID) -> String {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        let screen = NSScreen.screens.first { ($0.deviceDescription[key] as? NSNumber)?.uint32Value == id }
        return screen?.localizedName ?? "Display \(id)"
    }
}
