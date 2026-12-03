import BaguetteDevice
import Foundation

/// Production digitizer-event dispatch — the path we cracked while
/// debugging the iOS 26.4 / Xcode 26 mouse-event regression. One finger
/// event at a time: the sequences built from them (tap, swipe, dwell) and
/// the screen guard are `IndigoHIDInput`'s.
///
/// Xcode 26 it produces messages iOS
/// either ignores or interprets as the Home gesture. The fix is to
/// build a real `IOHIDEvent` digitizer parent + finger child, run
/// it through `IndigoHIDMessageForTrackpadEventFromHIDEventRef`
/// (the only `*FromHIDEventRef` wrapper that doesn't reject
/// digitizer events), then *patch two byte slots* the wrapper
/// leaves uninitialised:
///
///   • offset 0x6c + 0x10c → `0x32` (`IndigoHIDTouchTarget`),
///     the routing tag iOS reads to send the touch to the
///     digitizer subsystem;
///   • offset 0x3a/0x3b + 0xda/0xdb → edge bitmask
///     (`0x04 0x01` for bottom = home indicator; `0x00 0x00`
///     for interior touches), so iOS's home-indicator gesture
///     recognizer sees touches that started on the safe area.
///
/// All non-edge interior touches use `edge: .none`. Real edge
/// gestures (swipe-to-home, app switcher) use `edge: .bottom` —
/// iOS itself then discriminates Home vs App Switcher from
/// velocity and dwell, exactly as Simulator.app does.
///
/// Empirical recipe verified against booted iPhone 17 Pro Max /
/// iOS 26.4 / Xcode 26: tap → app launches, swipe-to-home →
/// returns to home, slow drag with dwell → app switcher cards.
enum IOHIDDigitizerDispatch {
    /// What a digitizer parent event is, in IOKit's
    /// `IOHIDDigitizerTransducerType`: a finger, or a hand holding several.
    enum Transducer: UInt32 {
        case finger = 2  // kIOHIDDigitizerTransducerTypeFinger
        case hand = 3  // kIOHIDDigitizerTransducerTypeHand

        /// A lone finger stands for itself, as every tap has; several are a
        /// hand's, as IOKit reports a multi-finger touch.
        static func holding(fingers: Int) -> Transducer { fingers > 1 ? .hand : .finger }
    }

    /// Screen-edge bitmask written at byte 0x3b/0xdb of the Indigo
    /// message. Empirically derived by sweeping `edge=0..4` through
    /// `IndigoHIDMessageForMouseNSEvent`'s 7-arg shape and diffing
    /// the produced bytes.
    enum Edge {
        case none, left, top, right, bottom

        /// The wire's `DeviceEdge` in this vocabulary; `nil` is an
        /// interior touch. One translation for every caller, so a
        /// `tap` and a `touch1` at the same point cannot disagree.
        static func from(_ edge: DeviceEdge?) -> Edge {
            switch edge {
            case .left: return .left
            case .top: return .top
            case .right: return .right
            case .bottom: return .bottom
            case nil: return .none
            }
        }

        var bit: UInt8 {
            switch self {
            case .none: return 0x00
            case .left: return 0x02
            case .top: return 0x08
            case .right: return 0x04
            case .bottom: return 0x01
            }
        }
    }

    /// Phase of a touch sequence. `down` is the initial press,
    /// `move` is a sustained-touch position update, `up` is the
    /// finger lift. Each maps to a different `IOHIDDigitizerEventMask`
    /// + range/touch flag combination.
    enum Phase {
        case down, move, up

        /// `IOHIDDigitizerEventMask` bits for this phase. Sustained
        /// touch (down + move) carries Range | Touch | Position;
        /// lift carries Touch | Position so iOS sees the
        /// touch-state change; pure interior position moves keep
        /// Range + Touch on so iOS doesn't treat the move as a
        /// new touch sequence.
        var eventMask: UInt32 {
            switch self {
            case .down: return 0x07  // Range | Touch | Position
            case .move: return 0x07  // sustained
            case .up: return 0x06  // Touch | Position (lift)
            }
        }
        var range: Bool { self != .up }
        var touch: Bool { self != .up }
    }

    // MARK: - core

    /// Build, patch, and dispatch one finger's digitizer event. Returns
    /// `false` if any step fails — symbol resolution, IOHIDEvent
    /// construction, wrapper rejection, or message build.
    static func send(
        point: CGPoint, identifier: UInt32, phase: Phase,
        edge: Edge,
        target: UInt32 = IndigoHIDTouchTarget.phone,
        on client: AnyObject
    ) -> Bool {
        send(DigitizerEvent(point: point, identifier: identifier, phase: phase), edge: edge, target: target, on: client)
    }

    /// Several fingers as one digitizer touch: a hand at their middle with a
    /// finger child each (index and identifier its own). The wrapper writes a
    /// record per event, 0xa0 apart; every record is patched.
    static func send(
        points: [CGPoint], identifiers: [UInt32], phase: Phase,
        target: UInt32 = IndigoHIDTouchTarget.phone,
        on client: AnyObject
    ) -> Bool {
        guard let event = DigitizerEvent(points: points, identifiers: identifiers, phase: phase) else { return false }
        return send(event, edge: .none, target: target, on: client)
    }

    /// The event made and wrapped by the system, its records patched, sent.
    private static func send(_ event: DigitizerEvent, edge: Edge, target: UInt32, on client: AnyObject) -> Bool {
        guard let raw = IOHIDDigitizerEvents.wrapped(event) else { return false }
        patch(message: raw, edge: edge, target: target, records: event.records)
        return IndigoHIDMessage.send(raw, to: client)
    }

    // MARK: - message patch

    /// Patch the byte slots the trackpad wrapper leaves
    /// uninitialised. Both target records must be set for iOS to
    /// consume the touch correctly.
    /// `records`: the events the wrapper wrote — the parent and one per finger
    /// (two for one finger); each record is 0xa0 bytes, its slots at the same
    /// offsets within it.
    static func patch(
        message msg: UnsafeMutableRawPointer, edge: Edge,
        target: UInt32 = IndigoHIDTouchTarget.phone,
        records: Int = 2
    ) {
        let size = malloc_size(msg)
        let edgeBit = edge.bit
        let edgePresent: UInt8 = edgeBit == 0 ? 0 : 0x04
        for record in 0..<max(1, records) {
            let at = 0xa0 * record
            guard 0x6c + at + 4 <= size else { break }
            msg.storeBytes(of: target, toByteOffset: 0x6c + at, as: UInt32.self)
            msg.storeBytes(of: edgePresent, toByteOffset: 0x3a + at, as: UInt8.self)
            msg.storeBytes(of: edgeBit, toByteOffset: 0x3b + at, as: UInt8.self)
        }
    }
}
