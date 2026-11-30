import BaguetteDevice
import Foundation
import IOSurface

/// A Mac display's screen, through ScreenCaptureKit — as a simulator's: each
/// complete picture handed on as a BGRA surface, at the display's capture
/// size. An unchanged picture is never handed on; the stream's own refresh
/// repeats the last. When the feed fails (sleep, a display change), the
/// screen is still there: the feed starts again, a second later, for as long
/// as the screen is started. When the person stops sharing from macOS, it
/// stays stopped: that is theirs to decide. Starting wakes a display that has
/// gone to sleep; starting again doesn't, so a watched display still sleeps.
final class MacScreen: Screen, @unchecked Sendable {
    private let display: MacDisplayInfo
    private let feed: any DisplayFeed
    private let madePixels: Size?
    private let pause: @Sendable (TimeInterval) -> Void
    private let wake: @Sendable (UInt32) -> Void
    private let lock = NSLock()
    private var onFrame: (@Sendable (IOSurface) -> Void)?

    /// `madePixels`: a display baguette made itself is captured at the pixels
    /// it made it with — a long-running process can read it stale, as 1×.
    /// `wake`: wakes the display when it is asleep.
    init(display: MacDisplayInfo, feed: any DisplayFeed, madePixels: Size? = nil,
         pause: @escaping @Sendable (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) },
         wake: @escaping @Sendable (UInt32) -> Void = { _ in }) {
        self.display = display
        self.feed = feed
        self.madePixels = madePixels
        self.pause = pause
        self.wake = wake
    }

    func start(onFrame: @escaping @Sendable (IOSurface) -> Void) throws {
        lock.withLock { self.onFrame = onFrame }
        wake(display.id)
        do { try open() } catch { stop(); throw error }
    }

    func stop() {
        lock.withLock { onFrame = nil }
        feed.stop()
    }

    private var started: Bool { lock.withLock { onFrame != nil } }

    private func open() throws {
        let made = madePixels
        try feed.start(display: display.id,
                       sizing: { made ?? DisplayCaptureSize(points: $0, pixelsPerPoint: $1).pixels },
                       onPicture: { [weak self] picture in self?.hand(picture) },
                       onEnd: { [weak self] why in
                           why == .stoppedByUser ? self?.stop() : self?.reopen()
                       })
        // Stopped while ScreenCaptureKit was asked: the feed it just started has no one to show.
        if !started { feed.stop() }
    }

    private func hand(_ picture: FeedPicture) {
        guard picture.complete, let surface = picture.surface,
              let onFrame = lock.withLock({ onFrame }) else { return }
        onFrame(surface)
    }

    /// Again, a second from now, while started; again after that if it fails.
    private func reopen() {
        pause(1)
        guard started else { return }
        do { try open() } catch { reopen() }
    }
}
