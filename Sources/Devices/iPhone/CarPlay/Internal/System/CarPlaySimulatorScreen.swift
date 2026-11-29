import BaguetteDevice
import CoreGraphics
import CoreMedia
import Foundation
@preconcurrency import ScreenCaptureKit

/// `Screen` on the car: ScreenCaptureKit captures CarPlay Simulator's window
/// for the phone, whole, at its display's pixel scale. Needs Screen Recording.
/// Same shape as the Mac family's `ScreenCaptureKitFeed`.
final class CarPlaySimulatorScreen: NSObject, Screen, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let car: @Sendable () -> CarPlaySimulatorCar?
    private let queue = DispatchQueue(label: "baguette.carplay-simulator.capture", qos: .userInteractive)
    private let lock = NSLock()
    private var stream: SCStream?
    private var onFrame: (@Sendable (IOSurface) -> Void)?

    init(car: @escaping @Sendable () -> CarPlaySimulatorCar?) {
        self.car = car
    }

    func start(onFrame: @escaping @Sendable (IOSurface) -> Void) throws {
        _ = CGMainDisplayID()  // a command-line process's window-server connection
        guard let car = car() else { throw FramebufferSelectionError.noMatchingFramebuffer(.carPlay) }
        let content: SCShareableContent = try wait { done in
            SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: false) { done($0, $1) }
        }
        guard let window = content.windows.first(where: { $0.windowID == car.number }) else {
            throw FramebufferSelectionError.noMatchingFramebuffer(.carPlay)
        }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let scale = Double(filter.pointPixelScale)
        let config = SCStreamConfiguration()
        config.width = Int(car.frame.width * scale)
        config.height = Int(car.frame.height * scale)
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        config.queueDepth = 6
        config.showsCursor = false
        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        lock.withLock { self.stream = stream; self.onFrame = onFrame }
        let _: Bool = try wait { done in stream.startCapture { done($0 == nil ? true : nil, $0) } }
    }

    func stop() {
        let stream = lock.withLock {
            defer { self.stream = nil; onFrame = nil }
            return self.stream
        }
        stream?.stopCapture { _ in }
    }

    /// Only complete frames: idle and blank ones carry no picture.
    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, let onFrame = lock.withLock({ onFrame }),
            let info = (CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
            (info[.status] as? Int) == SCFrameStatus.complete.rawValue,
            let surface = CMSampleBufferGetImageBuffer(buffer).flatMap({ CVPixelBufferGetIOSurface($0)?.takeUnretainedValue() })
        else { return }
        onFrame(unsafeDowncast(surface, to: IOSurface.self))
    }

    func stream(_ stream: SCStream, didStopWithError error: any Error) {
        log("[carplay] CarPlay Simulator capture ended: \(error.localizedDescription)")
    }

    /// ScreenCaptureKit answers on a queue of its own; `Screen.start` waits. Five seconds at most.
    private func wait<T>(_ ask: (@escaping @Sendable (T?, (any Error)?) -> Void) -> Void) throws -> T {
        let done = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var answer: (T?, (any Error)?) = (nil, nil)
        ask { value, error in answer = (value, error); done.signal() }
        guard done.wait(timeout: .now() + 5) == .success else {
            throw CocoaError(.executableLoad, userInfo: [NSLocalizedDescriptionKey: "ScreenCaptureKit didn't answer in 5 s"])
        }
        if let value = answer.0 { return value }
        throw answer.1 ?? CocoaError(.userCancelled)
    }
}
