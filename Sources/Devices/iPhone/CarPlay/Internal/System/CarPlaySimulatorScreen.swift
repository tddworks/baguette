import BaguetteDevice
import CoreGraphics
import CoreMedia
import Foundation
import IOSurface
import ScreenCaptureKit

/// `Screen` on the car: ScreenCaptureKit captures CarPlay Simulator's window
/// for the phone, cropped to the car's screen, at the display's pixel scale.
/// Needs Screen Recording permission.
final class CarPlaySimulatorScreen: NSObject, Screen, SCStreamOutput, @unchecked Sendable {
    private let car: @Sendable () -> CarPlaySimulatorCar?
    private let lock = NSLock()
    private var stream: SCStream?
    private var onFrame: (@Sendable (IOSurface) -> Void)?
    private let queue = DispatchQueue(label: "baguette.carplay-simulator.capture")

    init(car: @escaping @Sendable () -> CarPlaySimulatorCar?) {
        self.car = car
    }

    func start(onFrame: @escaping @Sendable (IOSurface) -> Void) throws {
        // A command-line process opens its window-server connection first,
        // or ScreenCaptureKit asserts CGS_REQUIRE_INIT.
        _ = CGMainDisplayID()
        guard let car = car() else { throw FramebufferSelectionError.noMatchingFramebuffer(.carPlay) }
        let window = try Self.blocking { try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false) }
            .windows.first { $0.windowID == car.number }
        guard let window else { throw FramebufferSelectionError.noMatchingFramebuffer(.carPlay) }

        let filter = SCContentFilter(desktopIndependentWindow: window)
        let scale = CGFloat(filter.pointPixelScale)
        let crop = car.screenInWindow
        let configuration = SCStreamConfiguration()
        configuration.sourceRect = crop
        configuration.width = Int(crop.width * scale)
        configuration.height = Int(crop.height * scale)
        configuration.captureResolution = .best
        configuration.showsCursor = false
        configuration.queueDepth = 5
        configuration.pixelFormat = kCVPixelFormatType_32BGRA

        let stream = SCStream(filter: filter, configuration: configuration, delegate: nil)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        lock.withLock { self.onFrame = onFrame; self.stream = stream }
        let started = Unchecked(stream)
        try Self.blocking { try await started.value.startCapture() }
    }

    func stop() {
        let stream = lock.withLock { () -> SCStream? in
            defer { self.stream = nil; self.onFrame = nil }
            return self.stream
        }
        if let stream {
            let stopping = Unchecked(stream)
            try? Self.blocking { try await stopping.value.stopCapture() }
        }
    }

    /// Only complete frames: idle and blank ones carry no picture.
    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen,
            let info = (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
            (info[.status] as? Int) == SCFrameStatus.complete.rawValue,
            let pixels = CMSampleBufferGetImageBuffer(sample),
            let surface = CVPixelBufferGetIOSurface(pixels)?.takeUnretainedValue()
        else { return }
        lock.withLock { onFrame }?(surface as IOSurface)
    }

    private static func blocking<T>(_ work: @escaping @Sendable () async throws -> T) throws -> T {
        let done = DispatchSemaphore(value: 0)
        let result = Outcome<T>()
        Task.detached {
            do { result.value = .success(try await work()) } catch { result.value = .failure(error) }
            done.signal()
        }
        done.wait()
        return try result.value!.get()
    }
}

/// ScreenCaptureKit's stream crosses into the async call it is driven by;
/// it is used by one call at a time.
private struct Unchecked<T>: @unchecked Sendable {
    let value: T
    init(_ value: T) { self.value = value }
}

/// Written before the semaphore is signalled, read after it is waited on.
private final class Outcome<T>: @unchecked Sendable {
    var value: Result<T, Error>?
}
