import BaguetteDevice
import Foundation

/// A `DigitizerEvent` made real: the IOKit digitizer events it describes, run
/// through SimulatorKit's `IndigoHIDMessageForTrackpadEventFromHIDEventRef` — the
/// one `*FromHIDEventRef` wrapper that takes digitizer events. The message
/// still needs its byte slots patched (`IOHIDDigitizerDispatch.patch`).
/// Pressure and twist stay 0: non-zero pressure crashed early probes.
enum IOHIDDigitizerEvents {
    /// The wrapped Indigo message, or nil when a symbol or an event can't be made.
    static func wrapped(_ event: DigitizerEvent) -> UnsafeMutableRawPointer? {
        guard let symbols = Symbols.resolved, let parent = make(event, with: symbols) else { return nil }
        return withExtendedLifetime(parent) {
            let raw = Unmanaged.passUnretained(parent as AnyObject).toOpaque()
            return onMainThread { symbols.wrap(raw) }
        }
    }

    private static func make(_ event: DigitizerEvent, with symbols: Symbols) -> CFTypeRef? {
        let now = mach_absolute_time(), phase = event.phase
        guard let parent = symbols.createParent(
            nil, now, event.transducer.rawValue, 0, event.identifier, phase.eventMask, 0,
            event.at.x, event.at.y, 0, 0, 0, phase.range, phase.touch, 0
        )?.takeRetainedValue() else { return nil }
        for finger in event.fingers {
            guard let child = symbols.createFinger(
                nil, now, finger.index, finger.identifier, phase.eventMask,
                finger.at.x, finger.at.y, 0, 0, 0, phase.range, phase.touch, 0
            )?.takeRetainedValue() else { return nil }
            symbols.append(parent, child, 0)
        }
        return parent
    }

    /// `IOHIDEventCreateDigitizerEvent(allocator, ts, transducer, index, identifier,
    /// eventMask, buttonMask, x, y, z, tipPressure, barrelPressure, range, touch, options)`.
    typealias CreateParent = @convention(c) (
        CFAllocator?, UInt64, UInt32, UInt32, UInt32, UInt32, UInt32,
        Double, Double, Double, Double, Double, Bool, Bool, UInt32
    ) -> Unmanaged<CFTypeRef>?
    /// `IOHIDEventCreateDigitizerFingerEvent(allocator, ts, index, identifier,
    /// eventMask, x, y, z, tipPressure, twist, range, touch, options)`.
    typealias CreateFinger = @convention(c) (
        CFAllocator?, UInt64, UInt32, UInt32, UInt32,
        Double, Double, Double, Double, Double, Bool, Bool, UInt32
    ) -> Unmanaged<CFTypeRef>?
    typealias Append = @convention(c) (CFTypeRef, CFTypeRef, UInt32) -> Void
    typealias Wrap = @convention(c) (UnsafeRawPointer) -> UnsafeMutableRawPointer?

    /// The four C symbols, resolved once. IOKit's live in the dyld shared
    /// cache (`RTLD_DEFAULT`); the wrapper needs SimulatorKit `dlopen`ed.
    private struct Symbols {
        let createParent: CreateParent, createFinger: CreateFinger, append: Append, wrap: Wrap

        static let resolved: Symbols? = {
            guard let kitPath = SimulatorKitFramework.path(developerDir: CoreSimulators.developerDir()),
                let kit = dlopen(kitPath, RTLD_NOW)
            else { return nil }
            let dyld = UnsafeMutableRawPointer(bitPattern: -2)
            guard let parent = dlsym(dyld, "IOHIDEventCreateDigitizerEvent"),
                let finger = dlsym(dyld, "IOHIDEventCreateDigitizerFingerEvent"),
                let append = dlsym(dyld, "IOHIDEventAppendEvent"),
                let wrap = dlsym(kit, "IndigoHIDMessageForTrackpadEventFromHIDEventRef")
            else { return nil }
            return Symbols(
                createParent: unsafeBitCast(parent, to: CreateParent.self),
                createFinger: unsafeBitCast(finger, to: CreateFinger.self),
                append: unsafeBitCast(append, to: Append.self),
                wrap: unsafeBitCast(wrap, to: Wrap.self))
        }()
    }
}
