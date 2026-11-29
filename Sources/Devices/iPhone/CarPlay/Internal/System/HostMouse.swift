import AppKit
import CoreGraphics
import Foundation

/// `Mouse` on this Mac: CGEvents at the HID tap — CarPlay Simulator ignores
/// events posted to its process. A press brings CarPlay Simulator to the
/// front (a click on a background window only activates it); once it lifts,
/// the pointer and the frontmost app are given back. Needs Accessibility.
final class HostMouse: Mouse, @unchecked Sendable {
    private let lock = NSLock()
    private var previous: (app: NSRunningApplication?, cursor: CGPoint)?

    func perform(_ events: [MouseEvent]) -> Bool {
        guard CGPreflightPostEventAccess() else { return false }
        return lock.withLock {
            for event in events {
                if event.kind == .down { grab() }
                let type: CGEventType = switch event.kind {
                case .down: .leftMouseDown
                case .drag: .leftMouseDragged
                case .up: .leftMouseUp
                }
                guard let posted = CGEvent(
                    mouseEventSource: nil, mouseType: type, mouseCursorPosition: event.point, mouseButton: .left)
                else { return false }
                posted.post(tap: .cghidEventTap)
                if event.kind == .up { giveBack() }
            }
            return true
        }
    }

    private func grab() {
        previous = (NSWorkspace.shared.frontmostApplication, CGEvent(source: nil)?.location ?? .zero)
        NSRunningApplication.runningApplications(withBundleIdentifier: HostCarPlaySimulator.bundleID).first?.activate()
        usleep(150_000)
    }

    /// Waits for the queue to drain first, or the warp lands mid-drag.
    private func giveBack() {
        usleep(100_000)
        guard let previous else { return }
        CGWarpMouseCursorPosition(previous.cursor)
        previous.app?.activate()
        self.previous = nil
    }
}
